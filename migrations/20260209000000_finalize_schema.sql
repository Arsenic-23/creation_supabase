
-- 1. Add 'meta' column to jobs for flexible input storage (used by deferredJobLifecycle)
ALTER TABLE public.jobs ADD COLUMN IF NOT EXISTS meta jsonb;

-- 2. Add 'external_id' to provider_runs to match code usage (likely intended as alias for external_job_id)
ALTER TABLE public.provider_runs ADD COLUMN IF NOT EXISTS external_id text;
-- Also ensure status has a default
ALTER TABLE public.provider_runs ALTER COLUMN status SET DEFAULT 'pending';

-- 3. Create 'start_deferred_job' RPC
-- Drop first to avoid signature conflicts
DROP FUNCTION IF EXISTS public.start_deferred_job(uuid, integer, jsonb, text);

CREATE OR REPLACE FUNCTION public.start_deferred_job(p_user_id uuid, p_cost integer, p_inputs jsonb, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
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
$function$;

-- 4. Create 'complete_deferred_job' RPC
DROP FUNCTION IF EXISTS public.complete_deferred_job(uuid, uuid, integer, text);

CREATE OR REPLACE FUNCTION public.complete_deferred_job(p_job_id uuid, p_user_id uuid, p_cost integer, p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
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
$function$;

-- 5. Permissions (Using strict signature matching)
GRANT EXECUTE ON FUNCTION public.start_deferred_job(uuid, integer, jsonb, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.complete_deferred_job(uuid, uuid, integer, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.start_deferred_job(uuid, integer, jsonb, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_deferred_job(uuid, uuid, integer, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_deferred_job(uuid, integer, jsonb, text) TO anon;
GRANT EXECUTE ON FUNCTION public.complete_deferred_job(uuid, uuid, integer, text) TO anon;
