create schema if not exists atlas_private;
revoke all on schema atlas_private from public, anon, authenticated;
create table atlas_private.coffee_writer (fingerprint text primary key);
revoke all on atlas_private.coffee_writer from public, anon, authenticated;

create table public.coffee_requests (
  owner_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  job_id uuid not null unique,
  request_hash text not null,
  state text not null default 'queued' check (state in ('queued','completed','failed','cancelled')),
  answer jsonb,
  created_at timestamptz not null default now(),
  primary key (owner_id, request_id),
  check ((state = 'completed') = (answer is not null))
);
alter table public.coffee_requests enable row level security;
revoke all on public.coffee_requests from public, anon, authenticated;
grant select on public.coffee_requests to authenticated;
create policy own_coffee on public.coffee_requests for select to authenticated
  using (owner_id = (select auth.uid()));

create function atlas_private.check_writer(proof text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select from atlas_private.coffee_writer
    where fingerprint = encode(sha256(convert_to(proof,'utf8')),'hex')) then
    raise insufficient_privilege;
  end if;
end $$;

create function atlas_private.reserve_coffee(proof text, requested uuid, job uuid, fingerprint text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  owner uuid := auth.uid();
  existing public.coffee_requests;
begin
  perform atlas_private.check_writer(proof);
  if owner is null or fingerprint !~ '^[a-f0-9]{64}$' then raise insufficient_privilege; end if;
  insert into public.coffee_requests(owner_id,request_id,job_id,request_hash)
    values(owner,requested,job,fingerprint) on conflict(owner_id,request_id) do nothing;
  select * into strict existing from public.coffee_requests where owner_id=owner and request_id=requested;
  if existing.request_hash <> fingerprint then raise exception 'request conflict'; end if;
  return existing.job_id;
end $$;

create function atlas_private.finish_coffee(proof text, job uuid, outcome text, payload jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform atlas_private.check_writer(proof);
  if outcome not in ('completed','failed','cancelled') or
     (outcome = 'completed' and (coalesce(length(payload->>'text'),0)=0 or
       payload->>'model' is distinct from 'kimi-k3.1-pro' or
       payload->>'promptVersion' is distinct from 'atlas-fortune-prompt-v24')) then
    raise exception 'invalid result';
  end if;
  update public.coffee_requests set state=outcome, answer=payload
    where job_id=job and state='queued';
  if not found and not exists(select from public.coffee_requests
    where job_id=job and state=outcome and answer is not distinct from payload) then
    raise exception 'job conflict';
  end if;
end $$;

create function public.reserve_coffee(proof text, requested uuid, job uuid, fingerprint text)
returns uuid language sql security invoker set search_path = '' as $$
  select atlas_private.reserve_coffee(proof,requested,job,fingerprint)
$$;
create function public.finish_coffee(proof text, job uuid, outcome text, payload jsonb)
returns void language sql security invoker set search_path = '' as $$
  select atlas_private.finish_coffee(proof,job,outcome,payload)
$$;

revoke all on function atlas_private.check_writer(text), atlas_private.reserve_coffee(text,uuid,uuid,text),
 atlas_private.finish_coffee(text,uuid,text,jsonb), public.reserve_coffee(text,uuid,uuid,text),
 public.finish_coffee(text,uuid,text,jsonb) from public,anon,authenticated;
grant usage on schema atlas_private to anon,authenticated;
grant execute on function atlas_private.reserve_coffee(text,uuid,uuid,text),public.reserve_coffee(text,uuid,uuid,text) to authenticated;
grant execute on function atlas_private.finish_coffee(text,uuid,text,jsonb),public.finish_coffee(text,uuid,text,jsonb) to anon;
