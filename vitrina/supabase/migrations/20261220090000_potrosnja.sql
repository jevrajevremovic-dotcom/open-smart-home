-- Geek Srbija: potrošnja besplatnog Supabase plana (baza 500 MB, skladište fotografija 1 GB) za administraciju i nedeljni izveštaj.
create function public.potrosnja() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(auth.role(), '') <> 'service_role' and not public.je_moderator() then raise exception 'Samo za administraciju'; end if;
  return jsonb_build_object(
    'baza_mb', round(pg_database_size(current_database()) / 1048576.0, 1),
    'baza_limit_mb', 500,
    'skladiste_mb', round(coalesce((select sum((metadata ->> 'size')::bigint) from storage.objects), 0) / 1048576.0, 1),
    'skladiste_limit_mb', 1024,
    'fotografija', (select count(*) from storage.objects where bucket_id = 'oglasi'),
    'slika_u_porukama', (select count(*) from storage.objects where bucket_id = 'poruke'));
end $$;
revoke execute on function public.potrosnja() from public, anon;
grant execute on function public.potrosnja() to authenticated, service_role;

create or replace function public.admin_izvestaj() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'primaoci', (select coalesce(jsonb_agg(u.email), '[]') from public.profiles p join auth.users u on u.id = p.id where p.role = 'admin' and u.email is not null),
    'novi_korisnici', (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'korisnika', (select count(*) from public.profiles),
    'novi_oglasi', (select count(*) from public.listings where created_at > now() - interval '7 days'),
    'aktivni_oglasi', (select count(*) from public.listings where status = 'active'),
    'prodato', (select count(*) from public.listings where status = 'sold' and coalesce(edited_at, created_at) > now() - interval '7 days'),
    'poruka', (select count(*) from public.messages where created_at > now() - interval '7 days'),
    'otvorene_prijave', (select count(*) from public.reports where status = 'open'),
    'greske', (select count(*) from public.client_errors where created_at > now() - interval '7 days'),
    'istekli', (select count(*) from public.listings where status = 'expired'),
    'nedeljni_pregled', (select count(*) from public.profiles where nedeljni_pregled),
    'potrosnja', jsonb_build_object(
      'baza_mb', round(pg_database_size(current_database()) / 1048576.0, 1), 'baza_limit_mb', 500,
      'skladiste_mb', round(coalesce((select sum((metadata ->> 'size')::bigint) from storage.objects), 0) / 1048576.0, 1), 'skladiste_limit_mb', 1024)
  )
$$;
