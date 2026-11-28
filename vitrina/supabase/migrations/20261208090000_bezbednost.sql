-- Geek Srbija: bezbednost i zaštita od prevara.
-- 1) Ispravke iz Supabase provere (prava nad internim funkcijama, search_path)
-- 2) Strožija ograničenja za nove naloge
-- 3) Reči koje se često javljaju u prevarama (oglas/poruka prolazi, moderator dobija prijavu)
-- 4) Sumnjivo niska cena → prijava moderatoru
-- 5) Ista fotografija kod drugog prodavca → prijava moderatoru

-- ---------------------------------------------------------------- 1) prava i search_path
-- Funkcije okidača i interne funkcije ne treba da se pozivaju preko API-ja
-- (okidači rade i bez ovog prava).
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as fn from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef and p.prorettype = 'trigger'::regtype
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.fn);
  end loop;
end $$;

revoke execute on function public.ponovo_licitacija(bigint, integer) from public, anon;
grant execute on function public.ponovo_licitacija(bigint, integer) to authenticated;

alter function public.iznos(integer) set search_path = '';
alter function public.korak_licitacije(integer) set search_path = '';
alter function public.normalizuj(text) set search_path = '';

-- ---------------------------------------------------------------- 2) novi nalozi
-- Nov nalog: mlađi od 7 dana i još nema nijednu prodaju (ni ručno proveren, ni moderator)
create function public.nov_nalog(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select p.created_at > now() - interval '7 days' and not p.verified and p.role = 'user' and p.imported_sales = 0
       and not exists (select 1 from public.listings l where l.seller_id = p.id and l.status = 'sold')
    from public.profiles p where p.id = p_user), false)
$$;
revoke execute on function public.nov_nalog(uuid) from public, anon, authenticated;

create or replace function public.ogranicenje() returns trigger
language plpgsql security definer set search_path = '' as $$
declare n integer; nov boolean;
begin
  if tg_table_name = 'listings' then
    nov := public.nov_nalog(new.seller_id);
    select count(*) into n from public.listings where seller_id = new.seller_id and created_at > now() - interval '1 day';
    if nov and n >= 5 then raise exception 'Novi nalozi mogu da objave najviše 5 oglasa dnevno (prvih 7 dana ili do prve prodaje). Pokušaj sutra.' using errcode = '54000'; end if;
    if n >= 20 then raise exception 'Najviše 20 oglasa dnevno. Pokušaj sutra.' using errcode = '54000'; end if;
  elsif tg_table_name = 'messages' then
    select count(*) into n from public.messages where sender_id = new.sender_id and created_at > now() - interval '10 minutes';
    if n >= 30 then raise exception 'Šalješ previše poruka. Sačekaj nekoliko minuta.' using errcode = '54000'; end if;
  elsif tg_table_name = 'conversations' then
    nov := public.nov_nalog(new.buyer_id);
    select count(*) into n from public.conversations where buyer_id = new.buyer_id and created_at > now() - interval '1 day';
    if nov and n >= 15 then raise exception 'Novi nalozi mogu da započnu najviše 15 razgovora dnevno. Pokušaj sutra.' using errcode = '54000'; end if;
    if n >= 60 then raise exception 'Najviše 60 novih razgovora dnevno. Pokušaj sutra.' using errcode = '54000'; end if;
  elsif tg_table_name = 'reports' and new.reporter_id is not null then
    select count(*) into n from public.reports where reporter_id = new.reporter_id and created_at > now() - interval '1 day';
    if n >= 15 then raise exception 'Najviše 15 prijava dnevno.' using errcode = '54000'; end if;
  end if;
  return new;
end $$;
revoke execute on function public.ogranicenje() from public, anon, authenticated;
create trigger ogranicenje before insert on public.conversations for each row execute function public.ogranicenje();

-- ---------------------------------------------------------------- 3) reči prevare
-- „oznaci“: tekst se objavljuje, a moderator dobija automatsku prijavu
insert into public.moderation_terms (term, action, note) values
  ('uplata unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('uplatu unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('uplati unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('plaćanje unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('platiš unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('plati unapred', 'oznaci', 'prevara: plaćanje unapred'),
  ('avansno', 'oznaci', 'prevara: plaćanje unapred'),
  ('western union', 'oznaci', 'prevara: novčana doznaka'),
  ('moneygram', 'oznaci', 'prevara: novčana doznaka'),
  ('paysafe', 'oznaci', 'prevara: vaučer'),
  ('kripto', 'oznaci', 'prevara: kripto'),
  ('crypto', 'oznaci', 'prevara: kripto'),
  ('bitcoin', 'oznaci', 'prevara: kripto'),
  ('usdt', 'oznaci', 'prevara: kripto'),
  ('binance', 'oznaci', 'prevara: kripto'),
  ('whatsapp', 'oznaci', 'prevara: prelazak u drugu aplikaciju'),
  ('telegram', 'oznaci', 'prevara: prelazak u drugu aplikaciju'),
  ('pošalji kod', 'oznaci', 'prevara: krađa naloga'),
  ('pošalji mi kod', 'oznaci', 'prevara: krađa naloga'),
  ('kod iz poruke', 'oznaci', 'prevara: krađa naloga'),
  ('kod iz sms', 'oznaci', 'prevara: krađa naloga'),
  ('verifikacioni kod', 'oznaci', 'prevara: krađa naloga'),
  ('broj kartice', 'oznaci', 'prevara: podaci kartice'),
  ('podatke kartice', 'oznaci', 'prevara: podaci kartice'),
  ('podaci kartice', 'oznaci', 'prevara: podaci kartice'),
  ('cvv', 'oznaci', 'prevara: podaci kartice'),
  ('link za plaćanje', 'oznaci', 'prevara: lažna stranica za plaćanje'),
  ('link za uplatu', 'oznaci', 'prevara: lažna stranica za plaćanje'),
  ('link za preuzimanje novca', 'oznaci', 'prevara: lažna stranica za plaćanje')
on conflict (term) do nothing;

-- ---------------------------------------------------------------- 4) sumnjivo niska cena
-- Uobičajena cena: medijana sličnih oglasa (isti predmet iz kataloga, ili sličan naslov u istoj kategoriji).
-- Treba bar 3 poređenja; null ako ih nema dovoljno.
create function public.uobicajena_cena(p_id bigint) returns integer
language plpgsql stable security definer set search_path = '' as $$
declare o record; c numeric;
begin
  select id, title, category, catalog_id into o from public.listings where id = p_id;
  if not found then return null; end if;
  if o.catalog_id is not null then
    select percentile_cont(0.5) within group (order by coalesce(l.final_price, l.price)) into c
    from (select * from public.listings where catalog_id = o.catalog_id and id <> o.id and status <> 'removed' and not is_auction
          order by created_at desc limit 50) l
    having count(*) >= 3;
  end if;
  if c is null then
    select percentile_cont(0.5) within group (order by coalesce(l.final_price, l.price)) into c
    from (select * from public.listings where category = o.category and id <> o.id and status <> 'removed' and not is_auction
            and public.similarity(title, o.title) >= 0.6
          order by created_at desc limit 50) l
    having count(*) >= 3;
  end if;
  return round(c)::integer;
end $$;
grant execute on function public.uobicajena_cena(bigint) to anon, authenticated;

create function public.proveri_cenu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare u integer;
begin
  if new.is_auction or new.price < 1000 then return null; end if;
  u := public.uobicajena_cena(new.id);
  if u is not null and new.price < u * 0.4
     and not exists (select 1 from public.reports where listing_id = new.id and reason = 'automatski' and details like 'Sumnjivo niska cena%' and status = 'open') then
    insert into public.reports (reporter_id, listing_id, reported_user_id, reason, details)
    values (null, new.id, new.seller_id, 'automatski', 'Sumnjivo niska cena: ' || public.iznos(new.price) || ', slični oglasi oko ' || public.iznos(u));
  end if;
  return null;
end $$;
revoke execute on function public.proveri_cenu() from public, anon, authenticated;
create trigger proveri_cenu after insert or update of price on public.listings for each row execute function public.proveri_cenu();

-- ---------------------------------------------------------------- 5) ista fotografija kod drugog prodavca
-- Otisak slike (dHash, 64 bita kao 16 heksadecimalnih znakova) računa pregledač pri objavi
alter table public.listings add column photo_hashes text[] not null default '{}'
  check (cardinality(photo_hashes) <= 6 and array_to_string(photo_hashes, '') ~ '^([0-9a-f]{16})*$');

create function public.proveri_slike() returns trigger
language plpgsql security definer set search_path = '' as $$
declare d record;
begin
  if cardinality(new.photo_hashes) = 0 then return null; end if;
  select l.id, l.seller_id, p.username into d
  from (select id, seller_id, photo_hashes from public.listings
        where seller_id <> new.seller_id and cardinality(photo_hashes) > 0
        order by created_at desc limit 5000) l
  join public.profiles p on p.id = l.seller_id
  where exists (
    select 1 from unnest(l.photo_hashes) a, unnest(new.photo_hashes) b
    where bit_count(('x' || a)::bit(64) # ('x' || b)::bit(64)) <= 5)
  limit 1;
  if d.id is not null
     and not exists (select 1 from public.reports where listing_id = new.id and reason = 'automatski' and details like 'Ista fotografija%' and status = 'open') then
    insert into public.reports (reporter_id, listing_id, reported_user_id, reason, details)
    values (null, new.id, new.seller_id, 'automatski', 'Ista fotografija kao u oglasu #' || d.id || ' prodavca ' || d.username || ' (moguće ukradena slika)');
  end if;
  return null;
end $$;
revoke execute on function public.proveri_slike() from public, anon, authenticated;
create trigger proveri_slike after insert or update of photo_hashes on public.listings for each row execute function public.proveri_slike();
