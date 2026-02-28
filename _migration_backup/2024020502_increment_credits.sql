create or replace function increment_credits_atomic(
  p_user_id uuid,
  p_amount integer
) returns void
language plpgsql
security definer
as $$
begin
  update user_credits
  set balance = balance + p_amount
  where user_id = p_user_id;
end;
$$;
