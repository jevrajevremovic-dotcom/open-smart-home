-- Geek Srbija: istek oglasa posle 60 dana (sa podsetnikom), osvežavanje jednom nedeljno, poziv na ocenu posle prodaje,
-- vreme odgovora prodavca, fotografije u porukama i nedeljni izveštaj administratoru.

-- ---------------------------------------------------------------- istek i osvežavanje oglasa
alter table public.listings drop constraint listings_status_check;
alter table public.listings add constraint listings_status_check check (status in ('active', 'sold', 'ended', 'removed', 'expired'));
alter table public.listings add column expires_at timestamptz;
alter table public.listings add column bumped_at timestamptz;
alter table public.listings add column expiry_notified boolean not null default false;
-- postojeći oglasi: 60 dana od objave, a najmanje 14 dana od danas
alter table public.listings disable trigger oznaci_izmenu;
update public.listings set expires_at = greatest(created_at + interval '60 days', now() + interval '14 days') where not is_auction and expires_at is null;
alter table public.listings enable trigger oznaci_izmenu;
alter table public.listings alter column expires_at set default now() + interval '60 days';

-- Licitacije imaju svoj kraj: za njih istek ne važi
create function public.postavi_istek() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.is_auction then new.expires_at := null; end if;
  return new;
end $$;
create trigger postavi_istek before insert on public.listings for each row execute function public.postavi_istek();

-- „Osveži i produži“: oglas ide na vrh liste „Novo“ i važi još 60 dana; najviše jednom u 7 dana
create function public.osvezi_oglas(p_id bigint) returns timestamptz
language plpgsql security definer set search_path = '' as $$
declare l public.listings;
begin
  select * into l from public.listings where id = p_id and seller_id = auth.uid() for update;
  if not found then raise exception 'Oglas nije tvoj'; end if;
  if l.is_auction then raise exception 'Licitacija se ne osvežava'; end if;
  if l.status not in ('active', 'expired') then raise exception 'Prodat ili uklonjen oglas se ne osvežava'; end if;
  if coalesce(l.bumped_at, l.created_at) > now() - interval '7 days' and l.status = 'active' then
    raise exception 'Oglas može da se osveži jednom u 7 dana (sledeći put: %)', to_char(coalesce(l.bumped_at, l.created_at) + interval '7 days', 'DD.MM. HH24:MI');
  end if;
  update public.listings set status = 'active', bumped_at = now(), expires_at = now() + interval '60 days', expiry_notified = false where id = p_id;
  return now();
end $$;
revoke execute on function public.osvezi_oglas(bigint) from public, anon;
grant execute on function public.osvezi_oglas(bigint) to authenticated;

-- Svakog dana: podsetnik 5 dana pre isteka, pa istek
create function public.istek_oglasa() returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id, seller_id, title, expires_at from public.listings
           where status = 'active' and not expiry_notified and expires_at < now() + interval '5 days' loop
    perform public.obavesti(r.seller_id, 'istek', r.id, jsonb_build_object('naslov', r.title, 'kraj', r.expires_at), 'istek:' || r.id || ':' || r.expires_at::date);
    update public.listings set expiry_notified = true where id = r.id;
  end loop;
  update public.listings set status = 'expired' where status = 'active' and expires_at < now();
end $$;
revoke execute on function public.istek_oglasa() from public, anon, authenticated;

-- ---------------------------------------------------------------- nove vrste obaveštenja
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik','proba','prijava','istek','oceni'));

-- ---------------------------------------------------------------- poziv na ocenu posle prodaje
-- Kupac je poznat kad je pobedio na licitaciji ili mu je prihvaćena ponuda (winner_id), ili kad je o oglasu pisao samo jedan kupac.
create function public.pozovi_na_ocenu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare kupac uuid; prodavac text;
begin
  if new.status <> 'sold' or old.status = 'sold' then return new; end if;
  kupac := new.winner_id;
  if kupac is null then
    select case when count(distinct c.buyer_id) = 1 then min(c.buyer_id::text)::uuid end into kupac
    from public.conversations c where c.listing_id = new.id;
  end if;
  if kupac is null or exists (select 1 from public.reviews where reviewer_id = kupac and seller_id = new.seller_id and created_at > now() - interval '30 days') then return new; end if;
  select username into prodavac from public.profiles where id = new.seller_id;
  perform public.obavesti(kupac, 'oceni', new.id, jsonb_build_object('naslov', new.title, 'prodavac', prodavac), 'oceni:' || new.id);
  return new;
end $$;
create trigger pozovi_na_ocenu after update of status on public.listings for each row execute function public.pozovi_na_ocenu();

-- ---------------------------------------------------------------- vreme odgovora prodavca
-- Srednje vreme (medijana, u minutima) od prve poruke kupca u razgovoru do prvog odgovora prodavca, za poslednjih 90 dana.
create function public.vreme_odgovora(p_username text) returns table (minuta integer, razgovora integer)
language sql stable security definer set search_path = '' as $$
  with prodavac as (select id from public.profiles where username = lower(p_username)),
  par as (
    select c.id,
      (select min(m.created_at) from public.messages m where m.conversation_id = c.id and m.sender_id = c.buyer_id) as pitanje,
      (select min(m.created_at) from public.messages m where m.conversation_id = c.id and m.sender_id = c.seller_id
         and m.created_at > (select min(m2.created_at) from public.messages m2 where m2.conversation_id = c.id and m2.sender_id = c.buyer_id)) as odgovor
    from public.conversations c where c.seller_id = (select id from prodavac) and c.created_at > now() - interval '90 days'
  )
  select (percentile_cont(0.5) within group (order by extract(epoch from odgovor - pitanje) / 60))::integer, count(*)::integer
  from par where odgovor is not null
  having count(*) >= 3
$$;
grant execute on function public.vreme_odgovora(text) to anon, authenticated;

-- ---------------------------------------------------------------- fotografije u porukama
alter table public.messages drop constraint messages_kind_check;
alter table public.messages add constraint messages_kind_check check (kind in ('text', 'trade', 'system', 'offer', 'slika'));
-- privatno skladište: fotografiju vide samo dvoje učesnika razgovora (putanja: <razgovor>/<korisnik>/<ime>.jpg)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('poruke', 'poruke', false, 2097152, array['image/jpeg'])
on conflict (id) do nothing;
create policy "učesnici vide slike iz poruka" on storage.objects for select to authenticated
  using (bucket_id = 'poruke' and exists (select 1 from public.conversations c
    where c.id::text = (storage.foldername(name))[1] and auth.uid() in (c.buyer_id, c.seller_id)));
create policy "učesnik šalje sliku u razgovor" on storage.objects for insert to authenticated
  with check (bucket_id = 'poruke' and (storage.foldername(name))[2] = auth.uid()::text and exists (select 1 from public.conversations c
    where c.id::text = (storage.foldername(name))[1] and auth.uid() in (c.buyer_id, c.seller_id)));
-- moderator vidi sliku iz prijavljene poruke
create policy "moderator vidi prijavljene slike" on storage.objects for select to authenticated
  using (bucket_id = 'poruke' and public.je_moderator() and exists (select 1 from public.messages m join public.reports r on r.message_id = m.id
    where m.kind = 'slika' and m.payload ->> 'put' = name));

-- ---------------------------------------------------------------- nedeljni izveštaj administratoru (ponedeljkom)
create function public.admin_izvestaj() returns jsonb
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
    'nedeljni_pregled', (select count(*) from public.profiles where nedeljni_pregled)
  )
$$;
revoke execute on function public.admin_izvestaj() from public, anon, authenticated;
grant execute on function public.admin_izvestaj() to service_role;

create function public.pokreni_admin_izvestaj() returns void
language plpgsql security definer set search_path = '' as $$
declare adresa text; tajna text;
begin
  select decrypted_secret into adresa from vault.decrypted_secrets where name = 'vitrina_funkcije_url';
  select decrypted_secret into tajna from vault.decrypted_secrets where name = 'vitrina_cron_tajna';
  if adresa is null or tajna is null then return; end if;
  perform net.http_post(url := adresa || '/posalji-obavestenja',
                        headers := jsonb_build_object('Authorization', 'Bearer ' || tajna, 'Content-Type', 'application/json'),
                        body := '{"admin": true}'::jsonb, timeout_milliseconds := 30000);
end $$;
revoke execute on function public.pokreni_admin_izvestaj() from public, anon, authenticated;

select cron.schedule('vitrina-istek-oglasa', '15 6 * * *', $$select public.istek_oglasa();$$);
select cron.schedule('vitrina-admin-izvestaj', '0 7 * * 1', $$select public.pokreni_admin_izvestaj();$$);

-- poruka sa fotografijom: putanja mora biti u fascikli tog razgovora i pošiljaoca
drop policy "šaljem u svoj razgovor" on public.messages;
create policy "šaljem u svoj razgovor" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and read_at is null and kind in ('text', 'trade', 'slika')
    and (kind <> 'slika' or payload ->> 'put' like conversation_id::text || '/' || auth.uid()::text || '/%')
    and exists (select 1 from public.conversations c where c.id = messages.conversation_id and auth.uid() in (c.buyer_id, c.seller_id)
      and not public.blokirao(case when c.buyer_id = auth.uid() then c.seller_id else c.buyer_id end, auth.uid())));
