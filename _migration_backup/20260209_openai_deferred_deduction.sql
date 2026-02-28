-- Migration for OpenAI Deferred Deduction (Created 2026-02-08)

-- 1. Function to start job (Check balance, Create Job, NO Deduction yet)
CREATE OR REPLACE FUNCTION start_deferred_job(
  p_user_id UUID,
  p_cost INTEGER,
  p_inputs JSONB,
  p_description TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_balance INTEGER;
  v_job_id UUID;
  v_key TEXT;
  v_value TEXT;
BEGIN
  -- Check Balance
  SELECT balance INTO v_balance FROM user_credits WHERE user_id = p_user_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'User credits not found.');
  END IF;

  IF v_balance < p_cost THEN
    RETURN jsonb_build_object('success', false, 'error', 'Insufficient credits. Need ' || p_cost || ', have ' || v_balance);
  END IF;

  -- Create Job (Status: 'running')
  INSERT INTO jobs (user_id, template_id, status, cost_tokens)
  VALUES (p_user_id, NULL, 'running', p_cost)
  RETURNING id INTO v_job_id;

  -- Insert Job Inputs
  IF p_inputs IS NOT NULL THEN
    FOR v_key, v_value IN
      SELECT * FROM jsonb_each_text(p_inputs)
    LOOP
      INSERT INTO job_inputs (job_id, key, value)
      VALUES (v_job_id, v_key, v_value);
    END LOOP;
  END IF;

  RETURN jsonb_build_object('success', true, 'job_id', v_job_id);
END;
$$;

-- 2. Function to complete job (Deduct, Log, Complete Job)
CREATE OR REPLACE FUNCTION complete_deferred_job(
  p_job_id UUID,
  p_user_id UUID,
  p_cost INTEGER,
  p_description TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_balance INTEGER;
  v_new_balance INTEGER;
BEGIN
  -- Lock user credits to prevent race conditions during updates
  SELECT balance INTO v_balance FROM user_credits WHERE user_id = p_user_id FOR UPDATE;

  -- Deduct Credits
  -- We allow users to go negative here if they started a job with sufficient funds but consumed parallel credits.
  -- This ensures the platform gets paid for the work done (or at least accounted for).
  
  IF v_balance IS NULL THEN
     RETURN jsonb_build_object('success', false, 'error', 'User credits not found');
  END IF;

  v_new_balance := v_balance - p_cost;

  UPDATE user_credits
  SET balance = v_new_balance
  WHERE user_id = p_user_id;

  -- Log Transaction
  INSERT INTO credit_transactions (user_id, amount, description)
  VALUES (p_user_id, -p_cost, p_description);

  -- Update Job Status
  UPDATE jobs
  SET status = 'completed'
  WHERE id = p_job_id;

  RETURN jsonb_build_object('success', true, 'new_balance', v_new_balance);
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;
