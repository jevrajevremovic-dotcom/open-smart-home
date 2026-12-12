-- Geek Srbija: događaj se sam briše dan posle poslednjeg dana.
-- Jednokratni: kad je dan završetka (po beogradskom vremenu) pre današnjeg.
-- Koji se ponavljaju: tek kad prođe datum „do“; bez „do“ traju dok ih neko ne ukloni.
-- Dolasci, prodavci koji dolaze i ostalo vezano za događaj brišu se kaskadno.

create or replace function public.obrisi_prosle_dogadjaje() returns integer
language plpgsql security definer set search_path = '' as $$
declare danas date := (now() at time zone 'Europe/Belgrade')::date; n integer;
begin
  delete from public.events e
  where (e.recurrence is null and (e.ends_at at time zone 'Europe/Belgrade')::date < danas)
     or (e.recurrence is not null and e.recurrence ? 'do'
         and (e.recurrence->>'do') ~ '^\d{4}-\d{2}-\d{2}$' and (e.recurrence->>'do')::date < danas);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.obrisi_prosle_dogadjaje() from public, anon, authenticated;

-- svake noći u 00:20 UTC (01:20 ili 02:20 po beogradskom vremenu)
select cron.unschedule('vitrina-prosli-dogadjaji') where exists (select 1 from cron.job where jobname = 'vitrina-prosli-dogadjaji');
select cron.schedule('vitrina-prosli-dogadjaji', '20 0 * * *', $$select public.obrisi_prosle_dogadjaje();$$);
