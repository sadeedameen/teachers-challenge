create function public.clear_quiz_results() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_event_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  delete from public.attempts where true;
end;
$$;
revoke all on function public.clear_quiz_results() from public, anon;
grant execute on function public.clear_quiz_results() to authenticated;
