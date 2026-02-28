create or replace function deduct_credits_atomic(
  p_user_id uuid,
  p_cost integer,
  p_description text
) returns jsonb
language plpgsql
security definer
as $$
declare
  v_balance integer;
  v_new_balance integer;
begin
  -- Lock the row for this user
  select balance into v_balance
  from user_credits
  where user_id = p_user_id
  for update;

  if not found then
    return jsonb_build_object('success', false, 'error', 'User not found');
  end if;

  if v_balance < p_cost then
    return jsonb_build_object('success', false, 'error', 'Insufficient credits');
  end if;

  v_new_balance := v_balance - p_cost;

  -- Deduct
  update user_credits
  set balance = v_new_balance
  where user_id = p_user_id;

  -- Log transaction
  insert into credit_transactions (user_id, amount, description)
  values (p_user_id, -p_cost, p_description);

  return jsonb_build_object('success', true, 'new_balance', v_new_balance);
end;
$$;



