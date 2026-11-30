-- Geek Srbija: nedeljni pregled e-mailom (petkom ujutru), samo za korisnike koji ga uključe.
-- Sadrži: nove oglase iz prethodne nedelje u kategorijama koje korisnika zanimaju (potrage „Tražim“,
-- lista želja, sopstveni oglasi; ako toga nema, iz svih kategorija), sačuvane licitacije koje ističu
-- u naredna 3 dana i sledeće događaje.

alter table public.profiles add column nedeljni_pregled boolean not null default false;
alter table public.profiles add column nedeljni_poslat_at timestamptz;
-- Korisnik ga uključuje i čita preko funkcija ispod (kolona nema update dozvolu za korisnike)

create function public.moj_nedeljni_pregled() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select nedeljni_pregled from public.profiles where id = auth.uid()), false)
$$;
create function public.postavi_nedeljni_pregled(p_ukljuci boolean) returns void
language sql security definer set search_path = '' as $$
  update public.profiles set nedeljni_pregled = coalesce(p_ukljuci, false) where id = auth.uid()
$$;
revoke execute on function public.moj_nedeljni_pregled(), public.postavi_nedeljni_pregled(boolean) from public, anon;
grant execute on function public.moj_nedeljni_pregled(), public.postavi_nedeljni_pregled(boolean) to authenticated;

-- Sadržaj pregleda za sve kojima treba poslati (poziva ga samo funkcija za slanje, sa service_role ključem)
create function public.nedeljni_pregled_za_slanje() returns jsonb
language sql stable security definer set search_path = '' as $$
  with primaoci as (
    select p.id, p.username, u.email
    from public.profiles p join auth.users u on u.id = p.id
    where p.nedeljni_pregled and u.email is not null
      and (p.banned_until is null or p.banned_until < now())
      and (p.nedeljni_poslat_at is null or p.nedeljni_poslat_at < now() - interval '6 days')
  ), zanima as (
    select r.id, array_remove(array_agg(distinct k), null) as kat from primaoci r
    left join lateral (
      select s.category as k from public.saved_searches s where s.user_id = r.id
      union select l.category from public.favorites f join public.listings l on l.id = f.listing_id where f.user_id = r.id
      union select l.category from public.listings l where l.seller_id = r.id
    ) x on true group by r.id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'user_id', r.id, 'username', r.username, 'email', r.email,
    'oglasi', (select coalesce(jsonb_agg(o order by o->>'created_at' desc), '[]') from (
      select jsonb_build_object('id', l.id, 'naslov', l.title, 'cena', l.price, 'grad', l.city, 'licitacija', l.is_auction,
                                'slika', coalesce(l.thumb, l.photos[1]), 'created_at', l.created_at) as o
      from public.listings l
      where l.status = 'active' and l.seller_id <> r.id and l.created_at > now() - interval '7 days'
        and (cardinality(z.kat) = 0 or l.category = any (z.kat))
      order by l.created_at desc limit 6) t),
    'licitacije', (select coalesce(jsonb_agg(o), '[]') from (
      select jsonb_build_object('id', l.id, 'naslov', l.title, 'kraj', l.ends_at,
             'iznos', coalesce((select max(b.amount) from public.bids b where b.listing_id = l.id), l.price)) as o
      from public.favorites f join public.listings l on l.id = f.listing_id
      where f.user_id = r.id and l.is_auction and l.status = 'active' and l.ends_at between now() and now() + interval '3 days'
      order by l.ends_at limit 4) t),
    'dogadjaji', (select coalesce(jsonb_agg(o), '[]') from (
      select jsonb_build_object('id', e.id, 'naslov', e.title, 'grad', e.city, 'pocetak', e.starts_at) as o
      from public.events e where e.status = 'odobren' and e.starts_at between now() and now() + interval '14 days'
      order by e.starts_at limit 3) t)
  )), '[]')
  from primaoci r join zanima z on z.id = r.id
$$;

create function public.oznaci_nedeljni_poslat(p_ids uuid[]) returns void
language sql security definer set search_path = '' as $$
  update public.profiles set nedeljni_poslat_at = now() where id = any (p_ids)
$$;

create function public.pokreni_nedeljni_pregled() returns void
language plpgsql security definer set search_path = '' as $$
declare adresa text; tajna text;
begin
  select decrypted_secret into adresa from vault.decrypted_secrets where name = 'vitrina_funkcije_url';
  select decrypted_secret into tajna from vault.decrypted_secrets where name = 'vitrina_cron_tajna';
  if adresa is null or tajna is null then return; end if;
  if not exists (select 1 from public.profiles where nedeljni_pregled) then return; end if;
  perform net.http_post(url := adresa || '/posalji-obavestenja',
                        headers := jsonb_build_object('Authorization', 'Bearer ' || tajna, 'Content-Type', 'application/json'),
                        body := '{"nedeljni": true}'::jsonb, timeout_milliseconds := 60000);
end $$;

revoke execute on function public.nedeljni_pregled_za_slanje(), public.oznaci_nedeljni_poslat(uuid[]), public.pokreni_nedeljni_pregled() from public, anon, authenticated;
grant execute on function public.nedeljni_pregled_za_slanje(), public.oznaci_nedeljni_poslat(uuid[]) to service_role;

-- Petkom u 8:00 po srpskom vremenu (7:00 UTC zimi)
select cron.schedule('vitrina-nedeljni-pregled', '0 7 * * 5', $$select public.pokreni_nedeljni_pregled();$$);
