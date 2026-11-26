-- Record which balance funded a saved reading so a failed repair can undo it.
alter table public.coffee_requests add column funding text
  check (funding in ('free','promo','paid'));
alter table public.coffee_requests add column queued_at timestamptz not null default now();
update public.coffee_requests set queued_at=created_at where state='queued';
update public.coffee_requests r set funding='free' where charge='settled'
  and not exists (select from atlas_private.movements where event='read:'||r.job_id and delta<0);
create function atlas_private.expire_readings(who uuid) returns void
language sql security definer set search_path='' as $$
  update public.coffee_requests set state='failed'
  where job_id in (select job_id from public.coffee_requests
    where owner_id=who and state='queued' and queued_at<now()-interval '1 hour'
    for update skip locked)
$$;
revoke all on function atlas_private.expire_readings(uuid) from public,anon,authenticated,service_role;


create or replace function atlas_private.lock_wallet(who uuid) returns atlas_private.wallets
language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets;
begin
 if who is null then raise insufficient_privilege; end if;
 insert into atlas_private.wallets(id) values(who) on conflict do nothing;
 select * into strict w from atlas_private.wallets where id=who for update;
 if w.merged_into is not null then raise exception 'guest_retired'; end if;
 perform atlas_private.expire_readings(who);
 select * into strict w from atlas_private.wallets where id=who;
 return w;
end $$;

create or replace function atlas_private.charge_reading() returns trigger language plpgsql security definer set search_path='' as $$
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
 elsif new.state='queued' and old.state='completed' then
   perform atlas_private.lock_wallet(new.owner_id);
   new.queued_at:=now();
 elsif new.state in ('failed','cancelled') and old.state='queued' and old.charge='settled' and old.funding is not null then
   -- A merge cannot retire a wallet while a repair is queued.
   select * into strict w from atlas_private.wallets where id=new.owner_id for update;
   update atlas_private.wallets set paid=paid+(old.funding='paid')::int,
     promo=promo+(old.funding='promo')::int,
     coffee=coffee and not (old.funding='free' and old.kind='coffee'
       and not exists(select from public.coffee_requests r join atlas_private.wallets x on x.id=r.owner_id
         where coalesce(x.merged_into,x.id)=w.id and r.job_id<>new.job_id and r.kind='coffee' and r.funding='free' and r.charge='settled')),
     tarot=tarot and not (old.funding='free' and old.kind='tarot'
       and not exists(select from public.coffee_requests r join atlas_private.wallets x on x.id=r.owner_id
         where coalesce(x.merged_into,x.id)=w.id and r.job_id<>new.job_id and r.kind='tarot' and r.funding='free' and r.charge='settled'))
     where id=w.id;
   insert into atlas_private.movements values('repair-refund:'||new.job_id,w.id,'repair_refund',
     (old.funding<>'free')::int,now());
   new.charge:=null;
 elsif new.state='completed' and old.state<>'completed' and new.charge in ('stone','free') then
   select * into strict w from atlas_private.wallets where id=new.owner_id and merged_into is null for update;
   amount:=(new.charge='stone')::int;
   update atlas_private.wallets set coffee=coffee or new.kind='coffee',tarot=tarot or new.kind='tarot',
     paid=paid-greatest(0,amount-promo),promo=greatest(0,promo-amount) where id=w.id;
   insert into atlas_private.movements values('read:'||new.job_id,w.id,new.kind,-amount,now());
   new.funding:=case when amount=0 then 'free' when w.promo>0 then 'promo' else 'paid' end;
   new.charge:='settled';
 end if;
 return new;
end $$;

create or replace function atlas_private.merge_accounts(ticket text) returns uuid language plpgsql security definer set search_path='' as $$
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
 perform atlas_private.expire_readings(m.source_id);
 perform atlas_private.expire_readings(m.target_id);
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
