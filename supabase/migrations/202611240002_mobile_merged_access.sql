-- A verified account merge transfers access to the existing allowance without minting another call.
create function atlas_private.mobile_remaining(who uuid) returns int
language sql stable security definer set search_path='' as $$
  select sum(t.remaining)::int from atlas_private.mobile_testers t
    left join atlas_private.wallets s on s.id=t.owner_id
    where coalesce(s.merged_into,t.owner_id)=who
$$;
revoke all on function atlas_private.mobile_remaining(uuid) from public,anon,authenticated;
grant execute on function atlas_private.mobile_remaining(uuid) to service_role;
create or replace function public.atlas_mobile_remaining(who uuid) returns int language sql set search_path='' as $$
 select atlas_private.mobile_remaining(who) $$;
create or replace function atlas_private.mobile_claim(who uuid, requested uuid, fingerprint text, spend boolean, device text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets; r public.coffee_requests; j uuid:=gen_random_uuid();
begin
  w:=atlas_private.lock_wallet(who);
  select * into r from public.coffee_requests where owner_id=who and request_id=requested;
  if found then
    if r.request_hash<>fingerprint or r.kind<>'coffee' then raise exception 'request_conflict'; end if;
    return jsonb_build_object('job',r.job_id,'new',false);
  end if;
  if w.coffee and not coalesce(spend,false) then raise exception 'stone_confirmation_required'; end if;
  update atlas_private.mobile_testers set remaining=remaining-1 where owner_id=(
    select t.owner_id from atlas_private.mobile_testers t
      left join atlas_private.wallets source on source.id=t.owner_id
      where t.remaining>0 and coalesce(source.merged_into,t.owner_id)=who
      order by t.owner_id limit 1 for update of t
  );
  if not found then raise exception 'test_budget_exhausted'; end if;
  insert into public.coffee_requests(owner_id,request_id,job_id,request_hash,kind)
    values(who,requested,j,fingerprint,'coffee');
  insert into atlas_private.mobile_jobs(job_id,device_token) values(j,device);
  return jsonb_build_object('job',j,'new',true);
end $$;
