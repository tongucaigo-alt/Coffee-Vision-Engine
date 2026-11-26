create table atlas_private.mobile_testers (
  owner_id uuid primary key references auth.users(id), remaining int not null check (remaining>=0)
);
create table atlas_private.mobile_jobs (
  job_id uuid primary key references public.coffee_requests(job_id),
  device_token text, sent_at timestamptz, dispatch_at timestamptz
);
alter table atlas_private.mobile_testers enable row level security;
alter table atlas_private.mobile_jobs enable row level security;
revoke all on atlas_private.mobile_testers,atlas_private.mobile_jobs from public,anon,authenticated;
-- Only the authenticated Edge worker can reserve an upstream attempt.
create function atlas_private.mobile_claim(who uuid, requested uuid, fingerprint text, spend boolean, device text)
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
  update atlas_private.mobile_testers set remaining=remaining-1 where owner_id=who and remaining>0;
  if not found then raise exception 'test_budget_exhausted'; end if;
  insert into public.coffee_requests(owner_id,request_id,job_id,request_hash,kind)
    values(who,requested,j,fingerprint,'coffee');
  insert into atlas_private.mobile_jobs(job_id,device_token) values(j,device);
  return jsonb_build_object('job',j,'new',true);
end $$;

create function atlas_private.mobile_finish(job uuid,outcome text,payload jsonb) returns boolean
language plpgsql security definer set search_path='' as $$
begin
  if outcome not in ('completed','cancelled','failed') or
     (outcome='completed' and (coalesce(length(payload->>'text'),0)=0 or
      payload->>'model' is distinct from 'kimi-k3.1-pro' or payload->>'promptVersion' is distinct from 'atlas-fortune-prompt-v24'))
     or (outcome<>'completed' and payload is not null) then raise exception 'invalid_outcome'; end if;
  update public.coffee_requests r set state=outcome,answer=payload
    where r.job_id=job and r.state='queued' and exists(select from atlas_private.mobile_jobs m where m.job_id=job);
  return found;
end $$;
create function public.atlas_mobile_claim(who uuid,requested uuid,fingerprint text,spend boolean,device text) returns jsonb
language sql set search_path='' as $$ select atlas_private.mobile_claim(who,requested,fingerprint,spend,device) $$;
create function public.atlas_mobile_finish(job uuid,outcome text,payload jsonb) returns boolean
language sql set search_path='' as $$ select atlas_private.mobile_finish(job,outcome,payload) $$;
create function public.atlas_mobile_remaining(who uuid) returns int language sql set search_path='' as $$
 select remaining from atlas_private.mobile_testers where owner_id=who $$;
create function atlas_private.mobile_setting(setting text) returns text language sql security definer set search_path='' as $$
 select decrypted_secret from vault.decrypted_secrets where name=setting and name in ('atlas_mobile_kimi','atlas_mobile_fcm','atlas_mobile_android') $$;
revoke all on function atlas_private.mobile_setting(text) from public,anon,authenticated;
grant execute on function atlas_private.mobile_setting(text) to service_role;
create function public.atlas_mobile_setting(setting text) returns text language sql set search_path='' as $$
 select atlas_private.mobile_setting(setting) $$;
create function public.atlas_mobile_notify(job uuid,delivered boolean default false) returns text language plpgsql set search_path='' as $$
declare device text;
begin
 if delivered then
  update atlas_private.mobile_jobs set sent_at=now(),device_token=null where job_id=job;
 else
  update atlas_private.mobile_jobs m set dispatch_at=now() where m.job_id=job and m.sent_at is null
   and (m.dispatch_at is null or m.dispatch_at<now()-interval '30 seconds')
   and exists(select from public.coffee_requests r where r.job_id=job and state='completed')
   returning m.device_token into device;
 end if;
 return device;
end $$;
revoke all on function atlas_private.mobile_claim(uuid,uuid,text,boolean,text),atlas_private.mobile_finish(uuid,text,jsonb),
 public.atlas_mobile_claim(uuid,uuid,text,boolean,text),public.atlas_mobile_finish(uuid,text,jsonb),
 public.atlas_mobile_remaining(uuid),public.atlas_mobile_setting(text),public.atlas_mobile_notify(uuid,boolean) from public,anon,authenticated;
grant execute on function atlas_private.mobile_claim(uuid,uuid,text,boolean,text),atlas_private.mobile_finish(uuid,text,jsonb),
 public.atlas_mobile_claim(uuid,uuid,text,boolean,text),public.atlas_mobile_finish(uuid,text,jsonb),
 public.atlas_mobile_remaining(uuid),public.atlas_mobile_setting(text),public.atlas_mobile_notify(uuid,boolean) to service_role;
grant select on atlas_private.mobile_testers,atlas_private.mobile_jobs to service_role;
grant update(dispatch_at,sent_at,device_token) on atlas_private.mobile_jobs to service_role;
