


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE OR REPLACE FUNCTION "public"."complete_deferred_job"("p_job_id" "uuid", "p_user_id" "uuid", "p_cost" integer, "p_description" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_balance INTEGER;
  v_new_balance INTEGER;
BEGIN
  -- 1. Lock & Check Balance
  SELECT balance INTO v_balance
  FROM user_credits
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND OR v_balance IS NULL THEN
     -- Should not happen if start checked, but safety fallback
     INSERT INTO user_credits (user_id, balance) VALUES (p_user_id, 0) RETURNING balance INTO v_balance;
  END IF;

  -- 2. Deduct
  v_new_balance := v_balance - p_cost;

  -- 3. Update Balance
  UPDATE user_credits
  SET balance = v_new_balance
  WHERE user_id = p_user_id;

  -- 4. Transaction Log
  INSERT INTO credit_transactions (user_id, job_id, amount, reason)
  VALUES (p_user_id, p_job_id, -p_cost, p_description);

  -- 5. Update Job Status
  UPDATE jobs
  SET status = 'completed'
  WHERE id = p_job_id;

  RETURN jsonb_build_object(
    'success', true,
    'new_balance', v_new_balance
  );
EXCEPTION WHEN OTHERS THEN
  -- Log error strictly to jobs table if possible, and return false
  UPDATE jobs SET error_message = SQLERRM WHERE id = p_job_id;
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;


ALTER FUNCTION "public"."complete_deferred_job"("p_job_id" "uuid", "p_user_id" "uuid", "p_cost" integer, "p_description" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_direct_job_with_credits"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_balance INTEGER;
  v_new_balance INTEGER;
  v_job_id UUID;
  v_active_jobs INTEGER;
  v_max_concurrent INTEGER := 10; -- Increased limit for direct generation
  v_key TEXT;
  v_value TEXT;
BEGIN
  -- 1. Check Rate Limit
  SELECT count(*) INTO v_active_jobs
  FROM jobs
  WHERE user_id = p_user_id AND status IN ('queued', 'running');

  IF v_active_jobs >= v_max_concurrent THEN
    RETURN jsonb_build_object('success', false, 'error', 'Rate limit exceeded: Too many active jobs.');
  END IF;

  -- 2. Lock & Check Balance
  SELECT balance INTO v_balance
  FROM user_credits
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'User credits not found.');
  END IF;

  IF v_balance < p_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Insufficient credits.');
  END IF;

  -- 3. Deduct
  v_new_balance := v_balance - p_cost;
  
  UPDATE user_credits
  SET balance = v_new_balance
  WHERE user_id = p_user_id;

  INSERT INTO credit_transactions (user_id, amount, description)
  VALUES (p_user_id, -p_cost, p_description);

  -- 4. Create Job (template_id is NULL)
  INSERT INTO jobs (user_id, template_id, status, cost_tokens)
  VALUES (p_user_id, NULL, 'queued', p_cost)
  RETURNING id INTO v_job_id;

  -- 5. Insert Job Inputs
  FOR v_key, v_value IN 
    SELECT * FROM jsonb_each_text(p_inputs)
  LOOP
    INSERT INTO job_inputs (job_id, key, value)
    VALUES (v_job_id, v_key, v_value);
  END LOOP;

  RETURN jsonb_build_object(
    'success', true,
    'job_id', v_job_id,
    'new_balance', v_new_balance
  );
EXCEPTION WHEN OTHERS THEN
  RAISE; 
END;
$$;


ALTER FUNCTION "public"."create_direct_job_with_credits"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_job_with_credits"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_balance INTEGER;
  v_new_balance INTEGER;
  v_job_id UUID;
  v_active_jobs INTEGER;
  v_max_concurrent INTEGER := 5; -- Hardcoded limit as per plan
BEGIN
  -- 1. Check Rate Limit (Concurrent Running Jobs)
  SELECT count(*) INTO v_active_jobs
  FROM jobs
  WHERE user_id = p_user_id AND status IN ('queued', 'running');

  IF v_active_jobs >= v_max_concurrent THEN
    RETURN jsonb_build_object('success', false, 'error', 'Rate limit exceeded: Too many active jobs (limit 5).');
  END IF;

  -- 2. Lock User Credits for Update
  SELECT balance INTO v_balance
  FROM user_credits
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'User credits record not found.');
  END IF;

  IF v_balance < p_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Insufficient credits.');
  END IF;

  -- 3. Deduct Credits
  v_new_balance := v_balance - p_cost;
  
  UPDATE user_credits
  SET balance = v_new_balance
  WHERE user_id = p_user_id;

  -- 4. Log Transaction
  INSERT INTO credit_transactions (user_id, amount, description)
  VALUES (p_user_id, -p_cost, p_description);

  -- 5. Create Job
  INSERT INTO jobs (user_id, template_id, status, cost_tokens)
  VALUES (p_user_id, p_template_id, 'queued', p_cost)
  RETURNING id INTO v_job_id;

  -- 6. Return Success
  RETURN jsonb_build_object(
    'success', true,
    'job_id', v_job_id,
    'new_balance', v_new_balance
  );
END;
$$;


ALTER FUNCTION "public"."create_job_with_credits"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."create_job_with_credits_v2"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_balance INTEGER;
  v_new_balance INTEGER;
  v_job_id UUID;
  v_active_jobs INTEGER;
  v_max_concurrent INTEGER := 5;
  v_key TEXT;
  v_value TEXT;
BEGIN
  -- 1. Check Rate Limit
  SELECT count(*) INTO v_active_jobs
  FROM jobs
  WHERE user_id = p_user_id AND status IN ('queued', 'running');

  IF v_active_jobs >= v_max_concurrent THEN
    RETURN jsonb_build_object('success', false, 'error', 'Rate limit exceeded: Too many active jobs (limit 5).');
  END IF;

  -- 2. Lock & Check Balance
  SELECT balance INTO v_balance
  FROM user_credits
  WHERE user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'User credits not found.');
  END IF;

  IF v_balance < p_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Insufficient credits.');
  END IF;

  -- 3. Deduct
  v_new_balance := v_balance - p_cost;
  
  UPDATE user_credits
  SET balance = v_new_balance
  WHERE user_id = p_user_id;

  INSERT INTO credit_transactions (user_id, amount, description)
  VALUES (p_user_id, -p_cost, p_description);

  -- 4. Create Job
  INSERT INTO jobs (user_id, template_id, status, cost_tokens)
  VALUES (p_user_id, p_template_id, 'queued', p_cost)
  RETURNING id INTO v_job_id;

  -- 5. Insert Job Inputs
  -- Iterate nicely over keys
  FOR v_key, v_value IN 
    SELECT * FROM jsonb_each_text(p_inputs)
  LOOP
    INSERT INTO job_inputs (job_id, key, value)
    VALUES (v_job_id, v_key, v_value);
  END LOOP;

  RETURN jsonb_build_object(
    'success', true,
    'job_id', v_job_id,
    'new_balance', v_new_balance
  );
EXCEPTION WHEN OTHERS THEN
  -- Catch-all for other DB errors to rollback everything safely? 
  -- In PG, raising exception triggers rollback of the tx.
  -- But we want to return a JSON error safely if possible, OR just let it throw and App handles 500.
  -- Letting it throw is safer for consistency, but we return JSON for custom errors above.
  RAISE; 
END;
$$;


ALTER FUNCTION "public"."create_job_with_credits_v2"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_username text;
BEGIN
  -- 1. Generate a generic username from metadata or ID
  v_username := COALESCE(
    -- Try full name
    new.raw_user_meta_data->>'full_name',
    -- Try name
    new.raw_user_meta_data->>'name',
    -- Fallback to user_ + distinct characters
    'user_' || substr(new.id::text, 1, 8)
  );
  
  -- Extra safety fallback
  IF v_username IS NULL THEN
     v_username := 'user_' || substr(new.id::text, 1, 8);
  END IF;

  -- 2. Create Profile (with duplicate handling)
  BEGIN
    INSERT INTO public.profiles (id, username, avatar_url, role, credits)
    VALUES (
      new.id,
      v_username,
      new.raw_user_meta_data->>'avatar_url',
      'user',
      100 
    )
    ON CONFLICT (id) DO NOTHING; -- If profile exists, do nothing
    
  EXCEPTION 
    WHEN unique_violation THEN
        -- If username is taken, try appending a random suffix
        BEGIN
            INSERT INTO public.profiles (id, username, avatar_url, role, credits)
            VALUES (
                new.id,
                v_username || '_' || floor(random() * 1000)::text,
                new.raw_user_meta_data->>'avatar_url',
                'user',
                100
            );
        EXCEPTION WHEN OTHERS THEN
            -- Log warning but DO NOT fail the transaction
            RAISE WARNING 'Retry failed for user %: %', new.id, SQLERRM;
        END;
    WHEN OTHERS THEN
        RAISE WARNING 'Profile creation failed: %', SQLERRM;
  END;

  -- 3. Create Credits
  BEGIN
    INSERT INTO public.user_credits (user_id, balance)
    VALUES (new.id, 100)
    ON CONFLICT (user_id) DO NOTHING;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Credit creation failed: %', SQLERRM;
  END;

  RETURN new;
END;
$$;


ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_deferred_job"("p_cost" numeric, "p_description" "text", "p_inputs" "jsonb", "p_user_id" "uuid") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
declare
  job_id uuid := gen_random_uuid();
begin
  insert into public.deferred_jobs (
    id,
    cost,
    description,
    inputs,
    user_id
  )
  values (
    job_id,
    p_cost,
    p_description,
    p_inputs,
    p_user_id
  );

  return job_id;
end;
$$;


ALTER FUNCTION "public"."start_deferred_job"("p_cost" numeric, "p_description" "text", "p_inputs" "jsonb", "p_user_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."start_deferred_job"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    AS $$
DECLARE
  v_balance INTEGER;
  v_job_id UUID;
  v_active_jobs INTEGER;
  v_max_concurrent INTEGER := 20; -- Higher limit for deferred
BEGIN
  -- 1. Check Rate Limit
  SELECT count(*) INTO v_active_jobs
  FROM jobs
  WHERE user_id = p_user_id AND status IN ('queued', 'running');

  IF v_active_jobs >= v_max_concurrent THEN
    RETURN jsonb_build_object('success', false, 'error', 'Rate limit exceeded.');
  END IF;

  -- 2. Check Balance (No lock/deduct yet for deferred, just validation)
  SELECT balance INTO v_balance
  FROM user_credits
  WHERE user_id = p_user_id;

  -- 2.5 SAFETY: If user has no credit record, create one with 0 (or 100 for dev MVP)
  IF NOT FOUND OR v_balance IS NULL THEN
     INSERT INTO user_credits (user_id, balance) VALUES (p_user_id, 100) RETURNING balance INTO v_balance;
  END IF;

  IF v_balance < p_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Insufficient credits.');
  END IF;

  -- 3. Create Job (running immediately as we hand off to Edge Function)
  INSERT INTO jobs (user_id, status, cost_tokens, meta, created_at)
  VALUES (p_user_id, 'running', p_cost, p_inputs, now())
  RETURNING id INTO v_job_id;

  RETURN jsonb_build_object(
    'success', true,
    'job_id', v_job_id
  );
END;
$$;


ALTER FUNCTION "public"."start_deferred_job"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."credit_transactions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "job_id" "uuid" NOT NULL,
    "amount" integer NOT NULL,
    "reason" "text" NOT NULL
);


ALTER TABLE "public"."credit_transactions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."deferred_jobs" (
    "id" "uuid" NOT NULL,
    "cost" numeric NOT NULL,
    "description" "text",
    "inputs" "jsonb",
    "user_id" "uuid",
    "status" "text" DEFAULT 'pending'::"text",
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."deferred_jobs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."job_inputs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "job_id" "uuid",
    "key" "text" NOT NULL,
    "value" "jsonb" NOT NULL
);


ALTER TABLE "public"."job_inputs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."job_outputs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "job_id" "uuid",
    "output_type" "text",
    "url" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."job_outputs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."jobs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "user_id" "uuid",
    "job_type" "text",
    "status" "text" DEFAULT 'queued'::"text",
    "template_id" "uuid",
    "cost_tokens" integer,
    "error_message" "text",
    "cost" numeric,
    "meta" "jsonb"
);


ALTER TABLE "public"."jobs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "username" "text" NOT NULL,
    "credits" bigint DEFAULT 0 NOT NULL,
    "role" "text" DEFAULT 'user'::"text" NOT NULL,
    "avatar_url" "text"
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."provider_runs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "job_id" "uuid",
    "provider" "text" NOT NULL,
    "external_job_id" "text",
    "status" "text" DEFAULT 'pending'::"text",
    "raw_response" "jsonb",
    "created_at" timestamp with time zone DEFAULT "now"(),
    "external_id" "text"
);


ALTER TABLE "public"."provider_runs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."template_inputs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "template_id" "uuid",
    "key" "text" NOT NULL,
    "input_type" "text" NOT NULL,
    "required" boolean DEFAULT true,
    "label" "text" NOT NULL,
    "hint" "text",
    "order_index" integer DEFAULT 0
);


ALTER TABLE "public"."template_inputs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."template_workflows" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "template_id" "uuid",
    "workflow_path" "text" NOT NULL,
    "version" integer DEFAULT 1,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."template_workflows" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."templates" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "slug" "text" NOT NULL,
    "title" "text" NOT NULL,
    "description" "text",
    "category" "text" NOT NULL,
    "provider" "text" NOT NULL,
    "cost_tokens" integer NOT NULL,
    "is_active" boolean DEFAULT true,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."templates" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_credits" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "balance" integer DEFAULT 0 NOT NULL,
    "updated_at" timestamp without time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_credits" OWNER TO "postgres";


ALTER TABLE ONLY "public"."credit_transactions"
    ADD CONSTRAINT "credit_transactions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."deferred_jobs"
    ADD CONSTRAINT "deferred_jobs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."job_inputs"
    ADD CONSTRAINT "job_inputs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."job_outputs"
    ADD CONSTRAINT "job_outputs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."jobs"
    ADD CONSTRAINT "jobs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_username_key" UNIQUE ("username");



ALTER TABLE ONLY "public"."provider_runs"
    ADD CONSTRAINT "provider_runs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."template_inputs"
    ADD CONSTRAINT "template_inputs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."template_workflows"
    ADD CONSTRAINT "template_workflows_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."templates"
    ADD CONSTRAINT "templates_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."templates"
    ADD CONSTRAINT "templates_slug_key" UNIQUE ("slug");



ALTER TABLE ONLY "public"."user_credits"
    ADD CONSTRAINT "user_credits_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_credits"
    ADD CONSTRAINT "user_credits_user_id_key" UNIQUE ("user_id");



CREATE UNIQUE INDEX "user_credits_unique_user" ON "public"."user_credits" USING "btree" ("user_id");



ALTER TABLE ONLY "public"."credit_transactions"
    ADD CONSTRAINT "credit_transactions_job_id_fkey" FOREIGN KEY ("job_id") REFERENCES "public"."jobs"("id");



ALTER TABLE ONLY "public"."credit_transactions"
    ADD CONSTRAINT "credit_transactions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."job_inputs"
    ADD CONSTRAINT "job_inputs_job_id_fkey" FOREIGN KEY ("job_id") REFERENCES "public"."jobs"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."job_outputs"
    ADD CONSTRAINT "job_outputs_job_id_fkey" FOREIGN KEY ("job_id") REFERENCES "public"."jobs"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."jobs"
    ADD CONSTRAINT "jobs_template_id_fkey" FOREIGN KEY ("template_id") REFERENCES "public"."templates"("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id");



ALTER TABLE ONLY "public"."provider_runs"
    ADD CONSTRAINT "provider_runs_job_id_fkey" FOREIGN KEY ("job_id") REFERENCES "public"."jobs"("id");



ALTER TABLE ONLY "public"."template_inputs"
    ADD CONSTRAINT "template_inputs_template_id_fkey" FOREIGN KEY ("template_id") REFERENCES "public"."templates"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."template_workflows"
    ADD CONSTRAINT "template_workflows_template_id_fkey" FOREIGN KEY ("template_id") REFERENCES "public"."templates"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_credits"
    ADD CONSTRAINT "user_credits_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."profiles"("id");



CREATE POLICY " Backend can insert transactions" ON "public"."credit_transactions" FOR INSERT TO "service_role" WITH CHECK (true);



CREATE POLICY "Service can create credits row" ON "public"."user_credits" FOR INSERT TO "service_role" WITH CHECK (true);



CREATE POLICY "Service can update credits" ON "public"."user_credits" FOR UPDATE TO "service_role" USING (true) WITH CHECK (true);



CREATE POLICY "Users can create jobs" ON "public"."jobs" FOR INSERT TO "authenticated" WITH CHECK (("auth"."uid"() = "user_id"));



CREATE POLICY "Users can read own profile" ON "public"."profiles" FOR SELECT USING (("id" = "auth"."uid"()));



CREATE POLICY "Users can read their own credits" ON "public"."user_credits" FOR SELECT TO "authenticated" USING (("user_id" = "auth"."uid"()));



CREATE POLICY "Users can update own profile" ON "public"."profiles" FOR UPDATE USING (("id" = "auth"."uid"()));



CREATE POLICY "Users can update their jobs" ON "public"."jobs" FOR UPDATE TO "authenticated" USING (("auth"."uid"() = "user_id")) WITH CHECK (("auth"."uid"() = "user_id"));



CREATE POLICY "Users can view their jobs" ON "public"."jobs" FOR SELECT TO "authenticated" USING (("auth"."uid"() = "user_id"));



CREATE POLICY "Users can view their own transactions" ON "public"."credit_transactions" FOR SELECT TO "authenticated" USING (("auth"."uid"() = "user_id"));



ALTER TABLE "public"."credit_transactions" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."jobs" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_credits" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



GRANT ALL ON FUNCTION "public"."complete_deferred_job"("p_job_id" "uuid", "p_user_id" "uuid", "p_cost" integer, "p_description" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."complete_deferred_job"("p_job_id" "uuid", "p_user_id" "uuid", "p_cost" integer, "p_description" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."complete_deferred_job"("p_job_id" "uuid", "p_user_id" "uuid", "p_cost" integer, "p_description" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."create_direct_job_with_credits"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."create_direct_job_with_credits"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_direct_job_with_credits"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."create_job_with_credits"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."create_job_with_credits"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_job_with_credits"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."create_job_with_credits_v2"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."create_job_with_credits_v2"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_job_with_credits_v2"("p_user_id" "uuid", "p_template_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "anon";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "service_role";



GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_cost" numeric, "p_description" "text", "p_inputs" "jsonb", "p_user_id" "uuid") TO "anon";
GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_cost" numeric, "p_description" "text", "p_inputs" "jsonb", "p_user_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_cost" numeric, "p_description" "text", "p_inputs" "jsonb", "p_user_id" "uuid") TO "service_role";



GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."start_deferred_job"("p_user_id" "uuid", "p_cost" integer, "p_inputs" "jsonb", "p_description" "text") TO "service_role";



GRANT ALL ON TABLE "public"."credit_transactions" TO "anon";
GRANT ALL ON TABLE "public"."credit_transactions" TO "authenticated";
GRANT ALL ON TABLE "public"."credit_transactions" TO "service_role";



GRANT ALL ON TABLE "public"."deferred_jobs" TO "anon";
GRANT ALL ON TABLE "public"."deferred_jobs" TO "authenticated";
GRANT ALL ON TABLE "public"."deferred_jobs" TO "service_role";



GRANT ALL ON TABLE "public"."job_inputs" TO "anon";
GRANT ALL ON TABLE "public"."job_inputs" TO "authenticated";
GRANT ALL ON TABLE "public"."job_inputs" TO "service_role";



GRANT ALL ON TABLE "public"."job_outputs" TO "anon";
GRANT ALL ON TABLE "public"."job_outputs" TO "authenticated";
GRANT ALL ON TABLE "public"."job_outputs" TO "service_role";



GRANT ALL ON TABLE "public"."jobs" TO "anon";
GRANT ALL ON TABLE "public"."jobs" TO "authenticated";
GRANT ALL ON TABLE "public"."jobs" TO "service_role";



GRANT ALL ON TABLE "public"."profiles" TO "anon";
GRANT ALL ON TABLE "public"."profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."profiles" TO "service_role";



GRANT ALL ON TABLE "public"."provider_runs" TO "anon";
GRANT ALL ON TABLE "public"."provider_runs" TO "authenticated";
GRANT ALL ON TABLE "public"."provider_runs" TO "service_role";



GRANT ALL ON TABLE "public"."template_inputs" TO "anon";
GRANT ALL ON TABLE "public"."template_inputs" TO "authenticated";
GRANT ALL ON TABLE "public"."template_inputs" TO "service_role";



GRANT ALL ON TABLE "public"."template_workflows" TO "anon";
GRANT ALL ON TABLE "public"."template_workflows" TO "authenticated";
GRANT ALL ON TABLE "public"."template_workflows" TO "service_role";



GRANT ALL ON TABLE "public"."templates" TO "anon";
GRANT ALL ON TABLE "public"."templates" TO "authenticated";
GRANT ALL ON TABLE "public"."templates" TO "service_role";



GRANT ALL ON TABLE "public"."user_credits" TO "anon";
GRANT ALL ON TABLE "public"."user_credits" TO "authenticated";
GRANT ALL ON TABLE "public"."user_credits" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";







