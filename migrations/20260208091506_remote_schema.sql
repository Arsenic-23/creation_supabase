
  create table "public"."credit_transactions" (
    "id" uuid not null default gen_random_uuid(),
    "created_at" timestamp with time zone not null default now(),
    "user_id" uuid not null,
    "job_id" uuid not null,
    "amount" integer not null,
    "reason" text not null
      );


alter table "public"."credit_transactions" enable row level security;


  create table "public"."job_inputs" (
    "id" uuid not null default gen_random_uuid(),
    "job_id" uuid,
    "key" text not null,
    "value" jsonb not null
      );



  create table "public"."job_outputs" (
    "id" uuid not null default gen_random_uuid(),
    "job_id" uuid,
    "output_type" text,
    "url" text not null,
    "created_at" timestamp with time zone default now()
      );



  create table "public"."jobs" (
    "id" uuid not null default gen_random_uuid(),
    "created_at" timestamp with time zone not null default now(),
    "user_id" uuid not null,
    "job_type" text,
    "status" text default 'queued'::text,
    "template_id" uuid,
    "cost_tokens" integer,
    "error_message" text
      );


alter table "public"."jobs" enable row level security;


  create table "public"."profiles" (
    "id" uuid not null,
    "created_at" timestamp with time zone not null default now(),
    "username" text not null,
    "credits" bigint not null default 0,
    "role" text not null default 'user'::text,
    "avatar_url" text
      );


alter table "public"."profiles" enable row level security;


  create table "public"."provider_runs" (
    "id" uuid not null default gen_random_uuid(),
    "job_id" uuid,
    "provider" text not null,
    "external_job_id" text,
    "status" text,
    "raw_response" jsonb,
    "created_at" timestamp with time zone default now()
      );



  create table "public"."template_inputs" (
    "id" uuid not null default gen_random_uuid(),
    "template_id" uuid,
    "key" text not null,
    "input_type" text not null,
    "required" boolean default true,
    "label" text not null,
    "hint" text,
    "order_index" integer default 0
      );



  create table "public"."template_workflows" (
    "id" uuid not null default gen_random_uuid(),
    "template_id" uuid,
    "workflow_path" text not null,
    "version" integer default 1,
    "created_at" timestamp with time zone default now()
      );



  create table "public"."templates" (
    "id" uuid not null default gen_random_uuid(),
    "slug" text not null,
    "title" text not null,
    "description" text,
    "category" text not null,
    "provider" text not null,
    "cost_tokens" integer not null,
    "is_active" boolean default true,
    "created_at" timestamp with time zone default now()
      );



  create table "public"."user_credits" (
    "id" uuid not null default gen_random_uuid(),
    "created_at" timestamp with time zone not null default now(),
    "user_id" uuid not null,
    "balance" integer not null default 0,
    "updated_at" timestamp without time zone not null default now()
      );


alter table "public"."user_credits" enable row level security;

CREATE UNIQUE INDEX credit_transactions_pkey ON public.credit_transactions USING btree (id);

CREATE UNIQUE INDEX job_inputs_pkey ON public.job_inputs USING btree (id);

CREATE UNIQUE INDEX job_outputs_pkey ON public.job_outputs USING btree (id);

CREATE UNIQUE INDEX jobs_pkey ON public.jobs USING btree (id);

CREATE UNIQUE INDEX profiles_pkey ON public.profiles USING btree (id);

CREATE UNIQUE INDEX profiles_username_key ON public.profiles USING btree (username);

CREATE UNIQUE INDEX provider_runs_pkey ON public.provider_runs USING btree (id);

CREATE UNIQUE INDEX template_inputs_pkey ON public.template_inputs USING btree (id);

CREATE UNIQUE INDEX template_workflows_pkey ON public.template_workflows USING btree (id);

CREATE UNIQUE INDEX templates_pkey ON public.templates USING btree (id);

CREATE UNIQUE INDEX templates_slug_key ON public.templates USING btree (slug);

CREATE UNIQUE INDEX user_credits_pkey ON public.user_credits USING btree (id);

CREATE UNIQUE INDEX user_credits_unique_user ON public.user_credits USING btree (user_id);

alter table "public"."credit_transactions" add constraint "credit_transactions_pkey" PRIMARY KEY using index "credit_transactions_pkey";

alter table "public"."job_inputs" add constraint "job_inputs_pkey" PRIMARY KEY using index "job_inputs_pkey";

alter table "public"."job_outputs" add constraint "job_outputs_pkey" PRIMARY KEY using index "job_outputs_pkey";

alter table "public"."jobs" add constraint "jobs_pkey" PRIMARY KEY using index "jobs_pkey";

alter table "public"."profiles" add constraint "profiles_pkey" PRIMARY KEY using index "profiles_pkey";

alter table "public"."provider_runs" add constraint "provider_runs_pkey" PRIMARY KEY using index "provider_runs_pkey";

alter table "public"."template_inputs" add constraint "template_inputs_pkey" PRIMARY KEY using index "template_inputs_pkey";

alter table "public"."template_workflows" add constraint "template_workflows_pkey" PRIMARY KEY using index "template_workflows_pkey";

alter table "public"."templates" add constraint "templates_pkey" PRIMARY KEY using index "templates_pkey";

alter table "public"."user_credits" add constraint "user_credits_pkey" PRIMARY KEY using index "user_credits_pkey";

alter table "public"."credit_transactions" add constraint "credit_transactions_job_id_fkey" FOREIGN KEY (job_id) REFERENCES public.jobs(id) not valid;

alter table "public"."credit_transactions" validate constraint "credit_transactions_job_id_fkey";

alter table "public"."credit_transactions" add constraint "credit_transactions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) not valid;

alter table "public"."credit_transactions" validate constraint "credit_transactions_user_id_fkey";

alter table "public"."job_inputs" add constraint "job_inputs_job_id_fkey" FOREIGN KEY (job_id) REFERENCES public.jobs(id) ON DELETE CASCADE not valid;

alter table "public"."job_inputs" validate constraint "job_inputs_job_id_fkey";

alter table "public"."job_outputs" add constraint "job_outputs_job_id_fkey" FOREIGN KEY (job_id) REFERENCES public.jobs(id) ON DELETE CASCADE not valid;

alter table "public"."job_outputs" validate constraint "job_outputs_job_id_fkey";

alter table "public"."jobs" add constraint "jobs_template_id_fkey" FOREIGN KEY (template_id) REFERENCES public.templates(id) not valid;

alter table "public"."jobs" validate constraint "jobs_template_id_fkey";

alter table "public"."jobs" add constraint "jobs_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) not valid;

alter table "public"."jobs" validate constraint "jobs_user_id_fkey";

alter table "public"."profiles" add constraint "profiles_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) not valid;

alter table "public"."profiles" validate constraint "profiles_id_fkey";

alter table "public"."profiles" add constraint "profiles_username_key" UNIQUE using index "profiles_username_key";

alter table "public"."provider_runs" add constraint "provider_runs_job_id_fkey" FOREIGN KEY (job_id) REFERENCES public.jobs(id) not valid;

alter table "public"."provider_runs" validate constraint "provider_runs_job_id_fkey";

alter table "public"."template_inputs" add constraint "template_inputs_template_id_fkey" FOREIGN KEY (template_id) REFERENCES public.templates(id) ON DELETE CASCADE not valid;

alter table "public"."template_inputs" validate constraint "template_inputs_template_id_fkey";

alter table "public"."template_workflows" add constraint "template_workflows_template_id_fkey" FOREIGN KEY (template_id) REFERENCES public.templates(id) ON DELETE CASCADE not valid;

alter table "public"."template_workflows" validate constraint "template_workflows_template_id_fkey";

alter table "public"."templates" add constraint "templates_slug_key" UNIQUE using index "templates_slug_key";

alter table "public"."user_credits" add constraint "user_credits_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) not valid;

alter table "public"."user_credits" validate constraint "user_credits_user_id_fkey";

set check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.create_direct_job_with_credits(p_user_id uuid, p_cost integer, p_inputs jsonb, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.create_job_with_credits(p_user_id uuid, p_template_id uuid, p_cost integer, p_inputs jsonb, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.create_job_with_credits_v2(p_user_id uuid, p_template_id uuid, p_cost integer, p_inputs jsonb, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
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
$function$
;

grant delete on table "public"."credit_transactions" to "anon";

grant insert on table "public"."credit_transactions" to "anon";

grant references on table "public"."credit_transactions" to "anon";

grant select on table "public"."credit_transactions" to "anon";

grant trigger on table "public"."credit_transactions" to "anon";

grant truncate on table "public"."credit_transactions" to "anon";

grant update on table "public"."credit_transactions" to "anon";

grant delete on table "public"."credit_transactions" to "authenticated";

grant insert on table "public"."credit_transactions" to "authenticated";

grant references on table "public"."credit_transactions" to "authenticated";

grant select on table "public"."credit_transactions" to "authenticated";

grant trigger on table "public"."credit_transactions" to "authenticated";

grant truncate on table "public"."credit_transactions" to "authenticated";

grant update on table "public"."credit_transactions" to "authenticated";

grant delete on table "public"."credit_transactions" to "service_role";

grant insert on table "public"."credit_transactions" to "service_role";

grant references on table "public"."credit_transactions" to "service_role";

grant select on table "public"."credit_transactions" to "service_role";

grant trigger on table "public"."credit_transactions" to "service_role";

grant truncate on table "public"."credit_transactions" to "service_role";

grant update on table "public"."credit_transactions" to "service_role";

grant delete on table "public"."job_inputs" to "anon";

grant insert on table "public"."job_inputs" to "anon";

grant references on table "public"."job_inputs" to "anon";

grant select on table "public"."job_inputs" to "anon";

grant trigger on table "public"."job_inputs" to "anon";

grant truncate on table "public"."job_inputs" to "anon";

grant update on table "public"."job_inputs" to "anon";

grant delete on table "public"."job_inputs" to "authenticated";

grant insert on table "public"."job_inputs" to "authenticated";

grant references on table "public"."job_inputs" to "authenticated";

grant select on table "public"."job_inputs" to "authenticated";

grant trigger on table "public"."job_inputs" to "authenticated";

grant truncate on table "public"."job_inputs" to "authenticated";

grant update on table "public"."job_inputs" to "authenticated";

grant delete on table "public"."job_inputs" to "service_role";

grant insert on table "public"."job_inputs" to "service_role";

grant references on table "public"."job_inputs" to "service_role";

grant select on table "public"."job_inputs" to "service_role";

grant trigger on table "public"."job_inputs" to "service_role";

grant truncate on table "public"."job_inputs" to "service_role";

grant update on table "public"."job_inputs" to "service_role";

grant delete on table "public"."job_outputs" to "anon";

grant insert on table "public"."job_outputs" to "anon";

grant references on table "public"."job_outputs" to "anon";

grant select on table "public"."job_outputs" to "anon";

grant trigger on table "public"."job_outputs" to "anon";

grant truncate on table "public"."job_outputs" to "anon";

grant update on table "public"."job_outputs" to "anon";

grant delete on table "public"."job_outputs" to "authenticated";

grant insert on table "public"."job_outputs" to "authenticated";

grant references on table "public"."job_outputs" to "authenticated";

grant select on table "public"."job_outputs" to "authenticated";

grant trigger on table "public"."job_outputs" to "authenticated";

grant truncate on table "public"."job_outputs" to "authenticated";

grant update on table "public"."job_outputs" to "authenticated";

grant delete on table "public"."job_outputs" to "service_role";

grant insert on table "public"."job_outputs" to "service_role";

grant references on table "public"."job_outputs" to "service_role";

grant select on table "public"."job_outputs" to "service_role";

grant trigger on table "public"."job_outputs" to "service_role";

grant truncate on table "public"."job_outputs" to "service_role";

grant update on table "public"."job_outputs" to "service_role";

grant delete on table "public"."jobs" to "anon";

grant insert on table "public"."jobs" to "anon";

grant references on table "public"."jobs" to "anon";

grant select on table "public"."jobs" to "anon";

grant trigger on table "public"."jobs" to "anon";

grant truncate on table "public"."jobs" to "anon";

grant update on table "public"."jobs" to "anon";

grant delete on table "public"."jobs" to "authenticated";

grant insert on table "public"."jobs" to "authenticated";

grant references on table "public"."jobs" to "authenticated";

grant select on table "public"."jobs" to "authenticated";

grant trigger on table "public"."jobs" to "authenticated";

grant truncate on table "public"."jobs" to "authenticated";

grant update on table "public"."jobs" to "authenticated";

grant delete on table "public"."jobs" to "service_role";

grant insert on table "public"."jobs" to "service_role";

grant references on table "public"."jobs" to "service_role";

grant select on table "public"."jobs" to "service_role";

grant trigger on table "public"."jobs" to "service_role";

grant truncate on table "public"."jobs" to "service_role";

grant update on table "public"."jobs" to "service_role";

grant delete on table "public"."profiles" to "anon";

grant insert on table "public"."profiles" to "anon";

grant references on table "public"."profiles" to "anon";

grant select on table "public"."profiles" to "anon";

grant trigger on table "public"."profiles" to "anon";

grant truncate on table "public"."profiles" to "anon";

grant update on table "public"."profiles" to "anon";

grant delete on table "public"."profiles" to "authenticated";

grant insert on table "public"."profiles" to "authenticated";

grant references on table "public"."profiles" to "authenticated";

grant select on table "public"."profiles" to "authenticated";

grant trigger on table "public"."profiles" to "authenticated";

grant truncate on table "public"."profiles" to "authenticated";

grant update on table "public"."profiles" to "authenticated";

grant delete on table "public"."profiles" to "service_role";

grant insert on table "public"."profiles" to "service_role";

grant references on table "public"."profiles" to "service_role";

grant select on table "public"."profiles" to "service_role";

grant trigger on table "public"."profiles" to "service_role";

grant truncate on table "public"."profiles" to "service_role";

grant update on table "public"."profiles" to "service_role";

grant delete on table "public"."provider_runs" to "anon";

grant insert on table "public"."provider_runs" to "anon";

grant references on table "public"."provider_runs" to "anon";

grant select on table "public"."provider_runs" to "anon";

grant trigger on table "public"."provider_runs" to "anon";

grant truncate on table "public"."provider_runs" to "anon";

grant update on table "public"."provider_runs" to "anon";

grant delete on table "public"."provider_runs" to "authenticated";

grant insert on table "public"."provider_runs" to "authenticated";

grant references on table "public"."provider_runs" to "authenticated";

grant select on table "public"."provider_runs" to "authenticated";

grant trigger on table "public"."provider_runs" to "authenticated";

grant truncate on table "public"."provider_runs" to "authenticated";

grant update on table "public"."provider_runs" to "authenticated";

grant delete on table "public"."provider_runs" to "service_role";

grant insert on table "public"."provider_runs" to "service_role";

grant references on table "public"."provider_runs" to "service_role";

grant select on table "public"."provider_runs" to "service_role";

grant trigger on table "public"."provider_runs" to "service_role";

grant truncate on table "public"."provider_runs" to "service_role";

grant update on table "public"."provider_runs" to "service_role";

grant delete on table "public"."template_inputs" to "anon";

grant insert on table "public"."template_inputs" to "anon";

grant references on table "public"."template_inputs" to "anon";

grant select on table "public"."template_inputs" to "anon";

grant trigger on table "public"."template_inputs" to "anon";

grant truncate on table "public"."template_inputs" to "anon";

grant update on table "public"."template_inputs" to "anon";

grant delete on table "public"."template_inputs" to "authenticated";

grant insert on table "public"."template_inputs" to "authenticated";

grant references on table "public"."template_inputs" to "authenticated";

grant select on table "public"."template_inputs" to "authenticated";

grant trigger on table "public"."template_inputs" to "authenticated";

grant truncate on table "public"."template_inputs" to "authenticated";

grant update on table "public"."template_inputs" to "authenticated";

grant delete on table "public"."template_inputs" to "service_role";

grant insert on table "public"."template_inputs" to "service_role";

grant references on table "public"."template_inputs" to "service_role";

grant select on table "public"."template_inputs" to "service_role";

grant trigger on table "public"."template_inputs" to "service_role";

grant truncate on table "public"."template_inputs" to "service_role";

grant update on table "public"."template_inputs" to "service_role";

grant delete on table "public"."template_workflows" to "anon";

grant insert on table "public"."template_workflows" to "anon";

grant references on table "public"."template_workflows" to "anon";

grant select on table "public"."template_workflows" to "anon";

grant trigger on table "public"."template_workflows" to "anon";

grant truncate on table "public"."template_workflows" to "anon";

grant update on table "public"."template_workflows" to "anon";

grant delete on table "public"."template_workflows" to "authenticated";

grant insert on table "public"."template_workflows" to "authenticated";

grant references on table "public"."template_workflows" to "authenticated";

grant select on table "public"."template_workflows" to "authenticated";

grant trigger on table "public"."template_workflows" to "authenticated";

grant truncate on table "public"."template_workflows" to "authenticated";

grant update on table "public"."template_workflows" to "authenticated";

grant delete on table "public"."template_workflows" to "service_role";

grant insert on table "public"."template_workflows" to "service_role";

grant references on table "public"."template_workflows" to "service_role";

grant select on table "public"."template_workflows" to "service_role";

grant trigger on table "public"."template_workflows" to "service_role";

grant truncate on table "public"."template_workflows" to "service_role";

grant update on table "public"."template_workflows" to "service_role";

grant delete on table "public"."templates" to "anon";

grant insert on table "public"."templates" to "anon";

grant references on table "public"."templates" to "anon";

grant select on table "public"."templates" to "anon";

grant trigger on table "public"."templates" to "anon";

grant truncate on table "public"."templates" to "anon";

grant update on table "public"."templates" to "anon";

grant delete on table "public"."templates" to "authenticated";

grant insert on table "public"."templates" to "authenticated";

grant references on table "public"."templates" to "authenticated";

grant select on table "public"."templates" to "authenticated";

grant trigger on table "public"."templates" to "authenticated";

grant truncate on table "public"."templates" to "authenticated";

grant update on table "public"."templates" to "authenticated";

grant delete on table "public"."templates" to "service_role";

grant insert on table "public"."templates" to "service_role";

grant references on table "public"."templates" to "service_role";

grant select on table "public"."templates" to "service_role";

grant trigger on table "public"."templates" to "service_role";

grant truncate on table "public"."templates" to "service_role";

grant update on table "public"."templates" to "service_role";

grant delete on table "public"."user_credits" to "anon";

grant insert on table "public"."user_credits" to "anon";

grant references on table "public"."user_credits" to "anon";

grant select on table "public"."user_credits" to "anon";

grant trigger on table "public"."user_credits" to "anon";

grant truncate on table "public"."user_credits" to "anon";

grant update on table "public"."user_credits" to "anon";

grant delete on table "public"."user_credits" to "authenticated";

grant insert on table "public"."user_credits" to "authenticated";

grant references on table "public"."user_credits" to "authenticated";

grant select on table "public"."user_credits" to "authenticated";

grant trigger on table "public"."user_credits" to "authenticated";

grant truncate on table "public"."user_credits" to "authenticated";

grant update on table "public"."user_credits" to "authenticated";

grant delete on table "public"."user_credits" to "service_role";

grant insert on table "public"."user_credits" to "service_role";

grant references on table "public"."user_credits" to "service_role";

grant select on table "public"."user_credits" to "service_role";

grant trigger on table "public"."user_credits" to "service_role";

grant truncate on table "public"."user_credits" to "service_role";

grant update on table "public"."user_credits" to "service_role";


  create policy " Backend can insert transactions"
  on "public"."credit_transactions"
  as permissive
  for insert
  to service_role
with check (true);



  create policy "Users can view their own transactions"
  on "public"."credit_transactions"
  as permissive
  for select
  to authenticated
using ((auth.uid() = user_id));



  create policy "Users can create jobs"
  on "public"."jobs"
  as permissive
  for insert
  to authenticated
with check ((auth.uid() = user_id));



  create policy "Users can update their jobs"
  on "public"."jobs"
  as permissive
  for update
  to authenticated
using ((auth.uid() = user_id))
with check ((auth.uid() = user_id));



  create policy "Users can view their jobs"
  on "public"."jobs"
  as permissive
  for select
  to authenticated
using ((auth.uid() = user_id));



  create policy "Users can read own profile"
  on "public"."profiles"
  as permissive
  for select
  to public
using ((id = auth.uid()));



  create policy "Users can update own profile"
  on "public"."profiles"
  as permissive
  for update
  to public
using ((id = auth.uid()));



  create policy "Service can create credits row"
  on "public"."user_credits"
  as permissive
  for insert
  to service_role
with check (true);



  create policy "Service can update credits"
  on "public"."user_credits"
  as permissive
  for update
  to service_role
using (true)
with check (true);



  create policy "Users can read their own credits"
  on "public"."user_credits"
  as permissive
  for select
  to authenticated
using ((user_id = auth.uid()));



