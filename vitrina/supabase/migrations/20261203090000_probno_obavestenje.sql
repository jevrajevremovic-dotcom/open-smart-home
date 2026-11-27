-- Geek Srbija: probno obaveštenje (korisnik proverava da mu push i e-mail stižu). Najviše jedno u minutu.
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik','proba'));

create function public.probno_obavestenje() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  perform public.obavesti(auth.uid(), 'proba', null, jsonb_build_object('naslov', 'Probno obaveštenje'),
                          'proba:' || to_char(now(), 'YYYYMMDDHH24MI'));
end $$;
revoke execute on function public.probno_obavestenje() from public, anon;
grant execute on function public.probno_obavestenje() to authenticated;
