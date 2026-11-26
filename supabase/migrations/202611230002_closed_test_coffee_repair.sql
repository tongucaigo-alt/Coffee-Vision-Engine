create function atlas_private.reopen_coffee(proof text, job uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform atlas_private.check_writer(proof);
  update public.coffee_requests set state='queued', answer=null
    where job_id=job and state='completed' and answer->>'attempts'='1';
  if not found then raise exception 'job unavailable for repair'; end if;
end $$;

create function public.reopen_coffee(proof text, job uuid)
returns void language sql security invoker set search_path = '' as $$
  select atlas_private.reopen_coffee(proof,job)
$$;
revoke all on function atlas_private.reopen_coffee(text,uuid),public.reopen_coffee(text,uuid)
  from public,anon,authenticated;
grant execute on function atlas_private.reopen_coffee(text,uuid),public.reopen_coffee(text,uuid) to anon;
