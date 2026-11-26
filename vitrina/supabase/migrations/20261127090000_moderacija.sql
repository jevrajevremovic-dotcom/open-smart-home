-- Vitrina: administracija i moderacija.
-- Uloge (user/moderator/admin) dodeljuje samo administracija direktno u bazi.
-- Moderatori rade isključivo kroz mod_* funkcije, koje svaku radnju upisuju u dnevnik.

-- ---------------------------------------------------------------- uloge i blokade
alter table public.profiles
  add column role text not null default 'user' check (role in ('user','moderator','admin')),
  add column banned_until timestamptz,
  add column ban_reason text;

alter table public.listings add column removed_reason text;

-- Blokada i razlog nisu javni: ostali vide samo ove kolone profila
revoke select on public.profiles from anon, authenticated;
grant select (id, username, city, bio, verified, imported_sales, role, created_at) on public.profiles to anon, authenticated;

-- Korisnik vidi svoju ulogu i blokadu
create function public.moj_status() returns table (role text, banned_until timestamptz, ban_reason text)
language sql stable security definer set search_path = '' as $$
  select role, banned_until, ban_reason from public.profiles where id = auth.uid()
$$;
grant execute on function public.moj_status() to authenticated;

create function public.je_moderator() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role in ('moderator','admin'))
$$;
create function public.je_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
$$;
create function public.je_blokiran(p_user uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_user and banned_until > now())
$$;
grant execute on function public.je_moderator(), public.je_admin(), public.je_blokiran(uuid) to anon, authenticated;

-- Blokiran korisnik ne objavljuje, ne licitira i ne piše. Proverava se u trigerima, da poruka bude jasna.
create function public.proveri_blokadu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare do_kada timestamptz;
begin
  select banned_until into do_kada from public.profiles where id = auth.uid();
  if do_kada > now() then
    raise exception 'Nalog je blokiran do %', to_char(do_kada at time zone 'Europe/Belgrade', 'DD.MM.YYYY. HH24:MI') using errcode = '42501';
  end if;
  return new;
end $$;
create trigger blokada before insert on public.listings for each row execute function public.proveri_blokadu();
create trigger blokada before insert on public.bids for each row execute function public.proveri_blokadu();
create trigger blokada before insert on public.messages for each row execute function public.proveri_blokadu();
create trigger blokada before insert on public.reviews for each row execute function public.proveri_blokadu();

-- Moderator vidi i uklonjene oglase
drop policy "aktivni oglasi su javni" on public.listings;
create policy "aktivni oglasi su javni" on public.listings for select
  using (status <> 'removed' or seller_id = auth.uid() or public.je_moderator());

-- ---------------------------------------------------------------- dnevnik moderacije
create table public.moderation_log (
  id bigint generated always as identity primary key,
  moderator_id uuid references public.profiles (id) on delete set null,   -- null = automatska radnja
  action text not null,
  target_type text not null check (target_type in ('listing','user','report','term')),
  target_id text not null,
  reason text,
  created_at timestamptz not null default now()
);
alter table public.moderation_log enable row level security;
create policy "moderatori čitaju dnevnik" on public.moderation_log for select to authenticated using (public.je_moderator());
revoke insert, update, delete on public.moderation_log from anon, authenticated;

create function public.zapisi(p_action text, p_type text, p_id text, p_reason text) returns void
language sql security definer set search_path = '' as $$
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), p_action, p_type, p_id, p_reason)
$$;
revoke execute on function public.zapisi(text, text, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- prijave
create table public.reports (
  id bigint generated always as identity primary key,
  reporter_id uuid default auth.uid() references public.profiles (id) on delete set null,  -- null = automatska prijava
  listing_id bigint references public.listings (id) on delete cascade,
  reported_user_id uuid references public.profiles (id) on delete cascade,
  message_id bigint references public.messages (id) on delete cascade,
  reason text not null check (reason in ('prevara','lazni_predmet','zabranjeno','uvredljivo','spam','pogresna_kategorija','drugo','automatski')),
  details text not null default '' check (char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open','resolved','dismissed')),
  resolution_note text,
  resolved_by uuid references public.profiles (id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  check (num_nonnulls(listing_id, reported_user_id, message_id) >= 1)
);
create index reports_open_idx on public.reports (status, created_at desc);
-- Ista osoba ne prijavljuje isti oglas dvaput dok je prijava otvorena
create unique index reports_jedna_otvorena on public.reports (reporter_id, listing_id) where status = 'open' and listing_id is not null;
alter table public.reports enable row level security;
create policy "prijavljujem" on public.reports for insert to authenticated
  with check (reporter_id = auth.uid() and status = 'open' and reason <> 'automatski' and resolved_by is null
              and (reported_user_id is null or reported_user_id <> auth.uid())
              -- poruku sme da prijavi samo učesnik razgovora
              and (message_id is null or exists (select 1 from public.messages m join public.conversations c on c.id = m.conversation_id
                                                 where m.id = message_id and auth.uid() in (c.buyer_id, c.seller_id))));
create policy "vidim svoje prijave, moderator sve" on public.reports for select to authenticated
  using (reporter_id = auth.uid() or public.je_moderator());
revoke update, delete on public.reports from anon, authenticated;

-- Moderator čita samo prijavljene poruke (ne i ostatak razgovora)
create policy "moderator čita prijavljene poruke" on public.messages for select to authenticated
  using (public.je_moderator() and exists (select 1 from public.reports r where r.message_id = messages.id));

-- Tri različite osobe prijave isti oglas → oglas se sklanja dok ga moderator ne pregleda
create function public.posle_prijave() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.listing_id is not null and (
       select count(distinct reporter_id) from public.reports
       where listing_id = new.listing_id and status = 'open' and reporter_id is not null) >= 3 then
    update public.listings set status = 'removed', removed_reason = 'Privremeno sklonjeno posle više prijava, čeka pregled moderatora.'
      where id = new.listing_id and status = 'active';
    if found then
      insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
        values (null, 'automatski_sklonjen', 'listing', new.listing_id::text, '3 ili više prijava');
    end if;
  end if;
  return new;
end $$;
create trigger posle_prijave after insert on public.reports for each row execute function public.posle_prijave();

-- ---------------------------------------------------------------- zabranjene i sumnjive reči
create table public.moderation_terms (
  term text primary key check (char_length(term) between 2 and 60),
  action text not null check (action in ('blokiraj','oznaci')),   -- blokiraj = odbij objavu, oznaci = objavi i prijavi moderatoru
  note text,
  created_at timestamptz not null default now()
);
alter table public.moderation_terms enable row level security;
create policy "moderatori vide reči" on public.moderation_terms for select to authenticated using (public.je_moderator());
create policy "admin menja reči" on public.moderation_terms for all to authenticated using (public.je_admin()) with check (public.je_admin());

-- Normalizacija: mala slova, bez kvačica, bez razmaka i tačaka između slova („w h a t s a p p“, „w.app“)
create function public.normalizuj(t text) returns text
language sql immutable as $$
  select regexp_replace(translate(lower(coalesce(t, '')), 'čćžšđ', 'cczsd'), '[^a-z0-9]+', '', 'g')
$$;

create function public.proveri_sadrzaj() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  tekst text;
  r record;
begin
  if tg_table_name = 'listings' then tekst := public.normalizuj(new.title || ' ' || new.description);
  else tekst := public.normalizuj(new.body); end if;
  for r in select term, action from public.moderation_terms loop
    if position(public.normalizuj(r.term) in tekst) > 0 then
      if r.action = 'blokiraj' then
        raise exception 'Tekst sadrži nedozvoljen sadržaj („%“). Izmeni ga i pokušaj ponovo.', r.term using errcode = '22023';
      end if;
      -- „oznaci“: objava prolazi, prijavu pravi triger oznaci_sumnjivo posle upisa
    end if;
  end loop;
  return new;
end $$;
create trigger proveri_sadrzaj before insert or update of title, description on public.listings for each row execute function public.proveri_sadrzaj();
create trigger proveri_sadrzaj before insert on public.messages for each row execute function public.proveri_sadrzaj();

create function public.oznaci_sumnjivo() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  tekst text;
  pogodak text;
begin
  if tg_table_name = 'listings' then tekst := public.normalizuj(new.title || ' ' || new.description);
  else tekst := public.normalizuj(new.body); end if;
  select term into pogodak from public.moderation_terms where action = 'oznaci' and position(public.normalizuj(term) in tekst) > 0 limit 1;
  if pogodak is not null then
    if tg_table_name = 'listings' then
      insert into public.reports (reporter_id, listing_id, reason, details) values (null, new.id, 'automatski', 'Sadrži reč: ' || pogodak);
    else
      insert into public.reports (reporter_id, message_id, reported_user_id, reason, details) values (null, new.id, new.sender_id, 'automatski', 'Sadrži reč: ' || pogodak);
    end if;
  end if;
  return null;
end $$;
create trigger oznaci_sumnjivo after insert on public.listings for each row execute function public.oznaci_sumnjivo();
create trigger oznaci_sumnjivo after insert on public.messages for each row execute function public.oznaci_sumnjivo();

-- ---------------------------------------------------------------- ograničenja protiv spama
create function public.ogranicenje() returns trigger
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  if tg_table_name = 'listings' then
    select count(*) into n from public.listings where seller_id = new.seller_id and created_at > now() - interval '1 day';
    if n >= 20 then raise exception 'Najviše 20 oglasa dnevno. Pokušaj sutra.' using errcode = '54000'; end if;
  elsif tg_table_name = 'messages' then
    select count(*) into n from public.messages where sender_id = new.sender_id and created_at > now() - interval '10 minutes';
    if n >= 30 then raise exception 'Šalješ previše poruka. Sačekaj nekoliko minuta.' using errcode = '54000'; end if;
  elsif tg_table_name = 'reports' and new.reporter_id is not null then
    select count(*) into n from public.reports where reporter_id = new.reporter_id and created_at > now() - interval '1 day';
    if n >= 15 then raise exception 'Najviše 15 prijava dnevno.' using errcode = '54000'; end if;
  end if;
  return new;
end $$;
create trigger ogranicenje before insert on public.listings for each row execute function public.ogranicenje();
create trigger ogranicenje before insert on public.messages for each row execute function public.ogranicenje();
create trigger ogranicenje before insert on public.reports for each row execute function public.ogranicenje();

-- ---------------------------------------------------------------- radnje moderatora
create function public.mod_oglas(p_id bigint, p_akcija text, p_razlog text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_akcija = 'ukloni' then
    if coalesce(trim(p_razlog), '') = '' then raise exception 'Upiši razlog uklanjanja' using errcode = '22023'; end if;
    update public.listings set status = 'removed', removed_reason = p_razlog where id = p_id;
  elsif p_akcija = 'vrati' then
    update public.listings set status = 'active', removed_reason = null where id = p_id;
  elsif p_akcija = 'istakni' then
    update public.listings set featured = true where id = p_id;
  elsif p_akcija = 'skini_istaknuto' then
    update public.listings set featured = false where id = p_id;
  else raise exception 'Nepoznata radnja %', p_akcija; end if;
  if not found then raise exception 'Oglas ne postoji' using errcode = 'P0002'; end if;
  perform public.zapisi(p_akcija, 'listing', p_id::text, p_razlog);
end $$;

create function public.mod_korisnik(p_id uuid, p_akcija text, p_dana integer default null, p_razlog text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare uloga text;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_id = auth.uid() then raise exception 'Ne možeš menjati sopstveni nalog' using errcode = '42501'; end if;
  select role into uloga from public.profiles where id = p_id;
  if uloga is null then raise exception 'Korisnik ne postoji' using errcode = 'P0002'; end if;
  if uloga <> 'user' and not public.je_admin() then raise exception 'Moderatore može da menja samo administrator' using errcode = '42501'; end if;
  if p_akcija = 'proveri' then
    update public.profiles set verified = true where id = p_id;
  elsif p_akcija = 'skini_proveru' then
    update public.profiles set verified = false where id = p_id;
  elsif p_akcija = 'blokiraj' then
    if p_dana is null or p_dana not between 1 and 3650 then raise exception 'Trajanje blokade: 1 do 3650 dana' using errcode = '22023'; end if;
    if coalesce(trim(p_razlog), '') = '' then raise exception 'Upiši razlog blokade' using errcode = '22023'; end if;
    update public.profiles set banned_until = now() + make_interval(days => p_dana), ban_reason = p_razlog where id = p_id;
    -- Oglasi blokiranog korisnika se sklanjaju sa sajta
    update public.listings set status = 'removed', removed_reason = 'Nalog prodavca je blokiran.' where seller_id = p_id and status = 'active';
  elsif p_akcija = 'odblokiraj' then
    update public.profiles set banned_until = null, ban_reason = null where id = p_id;
  elsif p_akcija in ('postavi_moderatora','ukloni_moderatora') then
    if not public.je_admin() then raise exception 'Samo administrator dodeljuje uloge' using errcode = '42501'; end if;
    update public.profiles set role = case when p_akcija = 'postavi_moderatora' then 'moderator' else 'user' end where id = p_id;
  else raise exception 'Nepoznata radnja %', p_akcija; end if;
  perform public.zapisi(p_akcija, 'user', p_id::text, coalesce(p_razlog, '') || case when p_dana is not null then ' (' || p_dana || ' dana)' else '' end);
end $$;

create function public.mod_prijava(p_id bigint, p_status text, p_napomena text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_status not in ('resolved','dismissed') then raise exception 'Status mora biti resolved ili dismissed'; end if;
  update public.reports set status = p_status, resolution_note = p_napomena, resolved_by = auth.uid(), resolved_at = now() where id = p_id and status = 'open';
  if not found then raise exception 'Prijava ne postoji ili je već rešena' using errcode = 'P0002'; end if;
  perform public.zapisi(p_status, 'report', p_id::text, p_napomena);
end $$;

-- Pregled za kontrolnu tablu
create function public.mod_statistika() returns table (
  aktivni_oglasi integer, uklonjeni_oglasi integer, korisnika integer, novih_korisnika_7d integer,
  otvorenih_prijava integer, blokiranih integer, ponuda_24h integer, poruka_24h integer, oglasa_24h integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  return query select
    (select count(*)::int from public.listings where status = 'active'),
    (select count(*)::int from public.listings where status = 'removed'),
    (select count(*)::int from public.profiles),
    (select count(*)::int from public.profiles where created_at > now() - interval '7 days'),
    (select count(*)::int from public.reports where status = 'open'),
    (select count(*)::int from public.profiles where banned_until > now()),
    (select count(*)::int from public.bids where created_at > now() - interval '1 day'),
    (select count(*)::int from public.messages where created_at > now() - interval '1 day'),
    (select count(*)::int from public.listings where created_at > now() - interval '1 day');
end $$;

-- Korisnici za moderatore (email i blokade nisu javni)
create function public.mod_korisnici(p_upit text default '') returns table (
  id uuid, username text, email text, city text, role text, verified boolean, banned_until timestamptz, ban_reason text,
  created_at timestamptz, oglasa integer, prijava integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  return query select p.id, p.username, u.email::text, p.city, p.role, p.verified, p.banned_until, p.ban_reason, p.created_at,
    (select count(*)::int from public.listings l where l.seller_id = p.id and l.status = 'active'),
    (select count(*)::int from public.reports r where r.reported_user_id = p.id or r.listing_id in (select l.id from public.listings l where l.seller_id = p.id))
  from public.profiles p join auth.users u on u.id = p.id
  where p_upit = '' or p.username ilike '%' || p_upit || '%' or u.email ilike '%' || p_upit || '%'
  order by p.created_at desc limit 100;
end $$;

revoke execute on function public.mod_oglas(bigint, text, text), public.mod_korisnik(uuid, text, integer, text), public.mod_prijava(bigint, text, text),
  public.mod_statistika(), public.mod_korisnici(text) from public, anon;
grant execute on function public.mod_oglas(bigint, text, text), public.mod_korisnik(uuid, text, integer, text), public.mod_prijava(bigint, text, text),
  public.mod_statistika(), public.mod_korisnici(text) to authenticated;

alter publication supabase_realtime add table public.reports;
