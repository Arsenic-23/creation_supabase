-- Migration to add atomic job creation and credit deduction

CREATE OR REPLACE FUNCTION create_job_with_credits(
  p_user_id UUID,
  p_template_id UUID,
  p_cost INTEGER,
  p_inputs JSONB, -- Requires a type or we can use JSONB. Let's use JSONB for flexibility if custom type not defined.
  p_description TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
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

-- Note: We need to handle 'p_inputs' which was passed as atomic arg in the plan but SQL might be tricky if we don't have types.
-- Actually, inserting inputs in the same transaction is BEST.
-- Let's refine the function signature to accept JSONB for inputs and loop insert them.

CREATE OR REPLACE FUNCTION create_job_with_credits_v2(
  p_user_id UUID,
  p_template_id UUID,
  p_cost INTEGER,
  p_inputs JSONB, -- Expected object { "key": "value" }
  p_description TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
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
