create function atlas_private.reserve_confirmed(proof text,requested uuid,job uuid,fingerprint text,feature text,spend boolean)
returns uuid language plpgsql security definer set search_path='' as $$
declare w atlas_private.wallets; existing public.coffee_requests;
begin
 perform atlas_private.check_writer(proof);
 w:=atlas_private.lock_wallet(auth.uid());
 select * into existing from public.coffee_requests where owner_id=w.id and request_id=requested;
 if found then
   if (existing.kind,existing.request_hash) is distinct from (feature,fingerprint) then raise exception 'request conflict'; end if;
   return existing.job_id;
 end if;
 if (feature='coffee' and w.coffee or feature='tarot' and w.tarot) and spend is not true then
   raise exception 'stone_confirmation_required';
 end if;
 if feature='coffee' then return atlas_private.reserve_coffee(proof,requested,job,fingerprint); end if;
 return atlas_private.reserve_tarot(proof,requested,job,fingerprint,feature);
end $$;
create function public.atlas_reserve_reading(proof text,requested uuid,job uuid,fingerprint text,feature text,spend boolean)
returns uuid language sql security invoker set search_path='' as $$ select atlas_private.reserve_confirmed(proof,requested,job,fingerprint,feature,spend) $$;
revoke all on function atlas_private.reserve_confirmed(text,uuid,uuid,text,text,boolean),public.atlas_reserve_reading(text,uuid,uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function atlas_private.reserve_confirmed(text,uuid,uuid,text,text,boolean),public.atlas_reserve_reading(text,uuid,uuid,text,text,boolean) to authenticated;
