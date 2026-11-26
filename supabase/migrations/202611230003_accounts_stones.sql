create table atlas_private.wallets (
 id uuid primary key references auth.users(id), paid int not null default 0 check(paid>=0),
 promo int not null default 0 check(promo between 0 and 5), gifted boolean not null default false,
 moon boolean not null default false, coffee boolean not null default false, tarot boolean not null default false,
 merged_into uuid references auth.users(id), check (id <> merged_into)
);
create index wallet_merge_idx on atlas_private.wallets(merged_into) where merged_into is not null;
create table atlas_private.movements (
 event text primary key, owner_id uuid not null references auth.users(id),
 reason text not null, delta int not null, created_at timestamptz not null default now()
);
create table atlas_private.merge_permits (
 fingerprint text primary key, source_id uuid not null references auth.users(id),
 target_id uuid not null references auth.users(id), expires_at timestamptz not null,
 done boolean not null default false, check(source_id<>target_id)
);
alter table public.coffee_requests add column kind text not null default 'coffee' check(kind in ('coffee','tarot','daily'));
alter table public.coffee_requests add column charge text check(charge in ('free','stone','settled'));
insert into atlas_private.wallets(id,coffee)
 select owner_id,bool_or(state='completed') from public.coffee_requests group by owner_id;
update public.coffee_requests set charge='settled' where state='completed';
create index reading_hold_idx on public.coffee_requests(owner_id,kind) where state='queued';

create function atlas_private.lock_wallet(who uuid) returns atlas_private.wallets
language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets;
begin
 if who is null then raise insufficient_privilege; end if;
 insert into atlas_private.wallets(id) values(who) on conflict do nothing;
 select * into strict w from atlas_private.wallets where id=who for update;
 if w.merged_into is not null then raise exception 'guest_retired'; end if;
 return w;
end $$;
create function atlas_private.can_read_reading(original uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select from atlas_private.wallets w where w.id=original and
 ((w.id=(select auth.uid()) and w.merged_into is null) or w.merged_into=(select auth.uid())))
$$;
alter policy own_coffee on public.coffee_requests using (atlas_private.can_read_reading(owner_id));
create function atlas_private.wallet_action(action text, feature text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets; held int; used boolean;
begin
 w:=atlas_private.lock_wallet(auth.uid());
 select count(*) into held from public.coffee_requests where owner_id=w.id and state='queued' and charge='stone';
 used:=case feature when 'coffee' then w.coffee when 'tarot' then w.tarot when 'moon' then not w.moon else false end;
 if action='gift' and used and not w.gifted then
   update atlas_private.wallets set gifted=true,promo=5 where id=w.id returning * into w;
   insert into atlas_private.movements values('gift:'||w.id,w.id,'gift',5,now());
 elsif action='unlock' and not w.moon then
   if w.promo+w.paid-held<5 then raise exception 'insufficient_stones'; end if;
   update atlas_private.wallets set moon=true,paid=paid-greatest(0,5-promo),promo=greatest(0,promo-5)
    where id=w.id returning * into w;
   insert into atlas_private.movements values('moon:'||w.id,w.id,'moon',-5,now());
 elsif action not in ('view','gift','unlock') then raise exception 'invalid action'; end if;
 return jsonb_build_object('balance',w.paid+w.promo,'available',w.paid+w.promo-held,'gifted',w.gifted,
 'coffee',w.coffee,'tarot',w.tarot,'moon',w.moon,'google',exists(select from auth.identities where user_id=w.id and provider='google'));
end $$;
create function public.atlas_wallet(action text default 'view',feature text default null) returns jsonb
language sql security invoker set search_path='' as $$ select atlas_private.wallet_action(action,feature) $$;

create function atlas_private.charge_reading() returns trigger language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets; held int; used boolean; amount int;
begin
 if tg_op='INSERT' then
   -- An AFTER INSERT trigger below runs only for a genuinely new request.
   w:=atlas_private.lock_wallet(new.owner_id);
   if new.kind='daily' then return new; end if;
   if exists(select from public.coffee_requests where owner_id=w.id and kind=new.kind and state='queued'
       and job_id<>new.job_id and charge is distinct from 'settled') then raise exception 'reading_in_progress'; end if;
   used:=case new.kind when 'coffee' then w.coffee else w.tarot end;
   select count(*) into held from public.coffee_requests where owner_id=w.id and state='queued' and charge='stone';
   if used and w.promo+w.paid<=held then raise exception 'insufficient_stones'; end if;
   update public.coffee_requests set charge=case when used then 'stone' else 'free' end where job_id=new.job_id;
 elsif new.state='completed' and old.state<>'completed' and new.charge in ('stone','free') then
   w:=atlas_private.lock_wallet(new.owner_id);
   amount:=(new.charge='stone')::int;
   update atlas_private.wallets set coffee=coffee or new.kind='coffee',tarot=tarot or new.kind='tarot',
     paid=paid-greatest(0,amount-promo),promo=greatest(0,promo-amount) where id=w.id;
   insert into atlas_private.movements values('read:'||new.job_id,w.id,new.kind,-amount,now());
   new.charge:='settled';
 end if;
 return new;
end $$;
create trigger reserve_wallet after insert on public.coffee_requests for each row execute function atlas_private.charge_reading();
create trigger settle_wallet before update of state on public.coffee_requests for each row execute function atlas_private.charge_reading();

create function atlas_private.merge_accounts(ticket text) returns uuid language plpgsql security definer set search_path='' as $$
declare m atlas_private.merge_permits; s atlas_private.wallets; t atlas_private.wallets;
begin
 select * into strict m from atlas_private.merge_permits
 where fingerprint=encode(sha256(convert_to(ticket,'utf8')),'hex') and target_id=auth.uid() for update;
 if m.done then return m.target_id; end if;
 if m.expires_at<now() or not exists(select from auth.identities where user_id=m.target_id and provider='google')
 then raise insufficient_privilege; end if;
 -- Auth links and merges on the same user serialize on the Auth row.
 perform 1 from auth.users where id in (m.source_id,m.target_id) order by id for update;
 if not exists(select from auth.users where id=m.source_id and is_anonymous)
 or exists(select from auth.identities where user_id=m.source_id) then raise insufficient_privilege; end if;
 insert into atlas_private.wallets(id) select unnest(array[m.source_id,m.target_id]) order by 1 on conflict do nothing;
 perform 1 from atlas_private.wallets where id in(m.source_id,m.target_id) order by id for update;
 select * into strict s from atlas_private.wallets where id=m.source_id;
 select * into strict t from atlas_private.wallets where id=m.target_id;
 if t.merged_into is not null or (s.merged_into is not null and s.merged_into<>t.id) then raise insufficient_privilege; end if;
 if s.merged_into is null then
   if exists(select from public.coffee_requests where owner_id in(s.id,t.id) and state='queued') then raise exception 'reading_in_progress'; end if;
   update atlas_private.wallets set paid=t.paid+s.paid,promo=greatest(0,s.promo+t.promo-case when s.gifted and t.gifted then 5 else 0 end),
     moon=s.moon or t.moon,gifted=t.gifted or s.gifted,coffee=t.coffee or s.coffee,tarot=t.tarot or s.tarot where id=t.id;
   update atlas_private.wallets set merged_into=t.id,paid=0,promo=0 where id=s.id;
   insert into atlas_private.movements values('merge:'||s.id,t.id,'merge_promo_adjustment',-case when s.gifted and t.gifted then least(5,s.promo+t.promo) else 0 end,now());
 end if;
 update atlas_private.merge_permits set done=true where fingerprint=m.fingerprint;
 return m.target_id;
end $$;
create function public.atlas_complete_merge(ticket text) returns uuid language sql security invoker set search_path='' as $$
 select atlas_private.merge_accounts(ticket)
$$;

create function atlas_private.issue_merge(source_id uuid,target_id uuid,fingerprint text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if fingerprint !~ '^[0-9a-f]{64}$' or not exists(select from auth.users u where u.id=source_id and u.is_anonymous)
 or not exists(select from auth.identities i where i.user_id=target_id and i.provider='google') then raise insufficient_privilege; end if;
 insert into atlas_private.merge_permits values(fingerprint,source_id,target_id,now()+interval '20 minutes',false);
end $$;
create function public.atlas_issue_merge(source_id uuid,target_id uuid,fingerprint text) returns void
language sql security invoker set search_path='' as $$select atlas_private.issue_merge(source_id,target_id,fingerprint)$$;

create function atlas_private.credit_play(who uuid,receipt text,sku text,quantity int) returns void
language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets; stones int; entry atlas_private.movements;
begin
 if receipt !~ '^[0-9a-f]{64}$' or quantity not between 1 and 1000 or sku not in ('atlas_stone_1','atlas_stone_3','atlas_stone_5') then raise exception 'invalid purchase'; end if;
 if not exists(select from auth.identities where user_id=who and provider='google') then raise insufficient_privilege; end if;
 w:=atlas_private.lock_wallet(who);
 stones:=right(sku,1)::int*quantity;
 insert into atlas_private.movements values('play:'||receipt,who,sku,stones,now()) on conflict do nothing;
 if found then update atlas_private.wallets set paid=paid+stones where id=who;
 else
 select * into strict entry from atlas_private.movements where event='play:'||receipt;
 if (entry.owner_id,entry.reason,entry.delta) is distinct from (who,sku,stones) then raise exception 'receipt_conflict'; end if;
 end if;
end $$;
create function public.atlas_credit_play(who uuid,receipt text,sku text,quantity int) returns void
language sql security invoker set search_path='' as $$select atlas_private.credit_play(who,receipt,sku,quantity)$$;

create function atlas_private.reserve_tarot(proof text,requested uuid,job uuid,fingerprint text,spread text) returns uuid
language plpgsql security definer set search_path='' as $$
declare owner uuid:=auth.uid(); existing public.coffee_requests;
begin
 perform atlas_private.check_writer(proof);
 if owner is null or fingerprint !~ '^[0-9a-f]{64}$' or spread not in ('tarot','daily') then raise insufficient_privilege; end if;
 insert into public.coffee_requests(owner_id,request_id,job_id,request_hash,kind)
 values(owner,requested,job,fingerprint,spread) on conflict(owner_id,request_id) do nothing;
 select * into strict existing from public.coffee_requests where owner_id=owner and request_id=requested;
 if (existing.kind,existing.request_hash) is distinct from (spread,fingerprint) then raise exception 'request conflict'; end if;
 return existing.job_id;
end $$;
create function public.reserve_tarot(proof text,requested uuid,job uuid,fingerprint text,spread text) returns uuid
language sql security invoker set search_path='' as $$ select atlas_private.reserve_tarot(proof,requested,job,fingerprint,spread) $$;
create or replace function atlas_private.finish_coffee(proof text, job uuid, outcome text, payload jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform atlas_private.check_writer(proof);
  if outcome not in ('completed','failed','cancelled') or
     (outcome = 'completed' and (coalesce(length(payload->>'text'),0)=0 or
       payload->>'model' is distinct from 'kimi-k3.1-pro' or
       payload->>'promptVersion' is distinct from (select case when kind='coffee' then 'atlas-fortune-prompt-v24' else 'atlas-tarot-prompt-v1' end from public.coffee_requests where job_id=job))) then
    raise exception 'invalid result';
  end if;
  update public.coffee_requests set state=outcome, answer=payload
    where job_id=job and state='queued';
  if not found and not exists(select from public.coffee_requests
    where job_id=job and state=outcome and answer is not distinct from payload) then
    raise exception 'job conflict';
  end if;
end $$;

grant usage on schema atlas_private to service_role;
revoke all on function atlas_private.lock_wallet(uuid) from public,anon,authenticated,service_role;
revoke all on function atlas_private.charge_reading() from public,anon,authenticated,service_role;
revoke all on function atlas_private.can_read_reading(uuid) from public,anon,authenticated,service_role;
grant execute on function atlas_private.can_read_reading(uuid) to authenticated;
revoke all on function atlas_private.wallet_action(text,text) from public,anon,authenticated,service_role;
grant execute on function atlas_private.wallet_action(text,text) to authenticated;
revoke all on function public.atlas_wallet(text,text) from public,anon,authenticated,service_role;
grant execute on function public.atlas_wallet(text,text) to authenticated;
revoke all on function atlas_private.merge_accounts(text) from public,anon,authenticated,service_role;
grant execute on function atlas_private.merge_accounts(text) to authenticated;
revoke all on function public.atlas_complete_merge(text) from public,anon,authenticated,service_role;
grant execute on function public.atlas_complete_merge(text) to authenticated;
revoke all on function atlas_private.issue_merge(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function atlas_private.issue_merge(uuid,uuid,text) to service_role;
revoke all on function public.atlas_issue_merge(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.atlas_issue_merge(uuid,uuid,text) to service_role;
revoke all on function atlas_private.credit_play(uuid,text,text,int) from public,anon,authenticated,service_role;
grant execute on function atlas_private.credit_play(uuid,text,text,int) to service_role;
revoke all on function public.atlas_credit_play(uuid,text,text,int) from public,anon,authenticated,service_role;
grant execute on function public.atlas_credit_play(uuid,text,text,int) to service_role;
revoke all on function atlas_private.reserve_tarot(text,uuid,uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function atlas_private.reserve_tarot(text,uuid,uuid,text,text) to authenticated;
revoke all on function public.reserve_tarot(text,uuid,uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.reserve_tarot(text,uuid,uuid,text,text) to authenticated;
alter table atlas_private.wallets enable row level security;
revoke all on atlas_private.wallets from public,anon,authenticated;
alter table atlas_private.movements enable row level security;
revoke all on atlas_private.movements from public,anon,authenticated;
alter table atlas_private.merge_permits enable row level security;
revoke all on atlas_private.merge_permits from public,anon,authenticated;
