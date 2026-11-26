-- Vitrina: šema baze za pijacu kolekcionara.
-- Pravilo: klijent (anon/authenticated) sme samo ono što RLS i column grantovi dozvole;
-- osetljive radnje (ponuda na licitaciji, započinjanje razgovora) idu kroz security definer funkcije.

create extension if not exists pg_trgm;

-- ---------------------------------------------------------------- profili
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,24}$'),
  city text,
  bio text check (char_length(bio) <= 500),
  verified boolean not null default false,          -- menja samo administracija (service_role)
  imported_sales integer not null default 0,         -- prodaje pre Vitrine (npr. preneta reputacija), unosi administracija
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "profili su javni" on public.profiles for select using (true);
create policy "menjam svoj profil" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (username, city, bio) on public.profiles to authenticated;

-- Novi nalog dobija profil. Korisničko ime iz metapodataka, inače privremeno.
create function public.napravi_profil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  zeljeno text := lower(coalesce(new.raw_user_meta_data ->> 'username', ''));
begin
  if zeljeno !~ '^[a-z0-9_]{3,24}$' or exists (select 1 from public.profiles where username = zeljeno) then
    zeljeno := 'kolekcionar_' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;
  insert into public.profiles (id, username, city) values (new.id, zeljeno, new.raw_user_meta_data ->> 'city');
  return new;
end $$;
create trigger posle_registracije after insert on auth.users for each row execute function public.napravi_profil();

-- ---------------------------------------------------------------- oglasi
create table public.listings (
  id bigint generated always as identity primary key,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(title) between 3 and 90),
  category text not null check (category in ('drustvene','kartice','figure','stripovi','retro','vinil','numizmatika','lego')),
  condition text not null check (condition in ('Novo neotvoreno','Mint','Korišćeno','Oštećeno')),
  price integer not null check (price between 1 and 100000000),       -- fiksna cena ili početna cena licitacije
  old_price integer check (old_price is null or old_price > price),
  city text not null,
  description text not null default '' check (char_length(description) <= 1000),
  trade boolean not null default false,
  bundle boolean not null default false,
  featured boolean not null default false,          -- istaknuto: samo administracija
  gtin text check (gtin is null or gtin ~ '^\d{8,14}$'),
  photos text[] not null default '{}' check (cardinality(photos) <= 6),
  is_auction boolean not null default false,
  ends_at timestamptz,
  status text not null default 'active' check (status in ('active','sold','removed')),
  created_at timestamptz not null default now(),
  check (not is_auction or ends_at is not null)
);
create index listings_active_idx on public.listings (status, created_at desc);
create index listings_seller_idx on public.listings (seller_id);
create index listings_title_trgm on public.listings using gin (title gin_trgm_ops);
alter table public.listings enable row level security;
create policy "aktivni oglasi su javni" on public.listings for select using (status <> 'removed' or seller_id = auth.uid());
create policy "objavljujem svoje" on public.listings for insert to authenticated
  with check (seller_id = auth.uid() and featured = false and status = 'active'
              and (not is_auction or ends_at between now() + interval '1 day' and now() + interval '14 days'));
create policy "menjam svoje" on public.listings for update to authenticated using (seller_id = auth.uid()) with check (seller_id = auth.uid());
revoke update, delete on public.listings from anon, authenticated;
-- Trajanje licitacije i cena se ne menjaju posle objave (cena kod licitacije bi menjala minimum)
grant update (title, description, condition, trade, bundle, photos, status, city) on public.listings to authenticated;

-- ---------------------------------------------------------------- ponude na licitacijama
create table public.bids (
  id bigint generated always as identity primary key,
  listing_id bigint not null references public.listings (id) on delete cascade,
  bidder_id uuid not null references public.profiles (id) on delete cascade,
  amount integer not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index bids_listing_idx on public.bids (listing_id, amount desc);
alter table public.bids enable row level security;
create policy "ponude su javne" on public.bids for select using (true);
revoke insert, update, delete on public.bids from anon, authenticated;

-- Korak licitacije, isti kao u aplikaciji
create function public.korak_licitacije(cena integer) returns integer
language sql immutable as $$ select case when cena < 5000 then 100 when cena < 20000 then 500 else 1000 end $$;

-- Ponuda: zaključava oglas, proverava minimum i vreme, a ponuda u poslednja 2 minuta produžava licitaciju na 2 minuta.
create function public.licitiraj(p_listing bigint, p_amount integer)
returns table (najvisa integer, kraj timestamptz, broj_ponuda integer)
language plpgsql security definer set search_path = '' as $$
declare
  o public.listings%rowtype;
  trenutna integer;
  minimum integer;
begin
  if auth.uid() is null then raise exception 'Prijavi se da bi licitirao' using errcode = '28000'; end if;
  select * into o from public.listings where id = p_listing for update;
  if not found or not o.is_auction or o.status <> 'active' then raise exception 'Licitacija ne postoji' using errcode = 'P0002'; end if;
  if o.seller_id = auth.uid() then raise exception 'Ne možeš licitirati na svom oglasu' using errcode = '42501'; end if;
  if o.ends_at <= now() then raise exception 'Licitacija je završena' using errcode = 'P0001'; end if;
  select max(amount) into trenutna from public.bids where listing_id = p_listing;
  minimum := case when trenutna is null then o.price else trenutna + public.korak_licitacije(trenutna) end;
  if p_amount < minimum then raise exception 'Najmanja ponuda je % RSD', minimum using errcode = 'P0001'; end if;
  insert into public.bids (listing_id, bidder_id, amount) values (p_listing, auth.uid(), p_amount);
  if o.ends_at - now() < interval '2 minutes' then
    update public.listings set ends_at = now() + interval '2 minutes' where id = p_listing returning ends_at into o.ends_at;
  end if;
  return query select p_amount, o.ends_at, (select count(*)::int from public.bids where listing_id = p_listing);
end $$;
revoke execute on function public.licitiraj(bigint, integer) from public, anon;
grant execute on function public.licitiraj(bigint, integer) to authenticated;

-- ---------------------------------------------------------------- lista želja
create table public.favorites (
  user_id uuid not null references public.profiles (id) on delete cascade,
  listing_id bigint not null references public.listings (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, listing_id)
);
alter table public.favorites enable row level security;
create policy "moja lista želja" on public.favorites for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------------------------------------------------------------- poruke
create table public.conversations (
  id bigint generated always as identity primary key,
  listing_id bigint not null references public.listings (id) on delete cascade,
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (listing_id, buyer_id),
  check (buyer_id <> seller_id)
);
alter table public.conversations enable row level security;
create policy "učesnici vide razgovor" on public.conversations for select to authenticated using (auth.uid() in (buyer_id, seller_id));
revoke insert, update, delete on public.conversations from anon, authenticated;

create table public.messages (
  id bigint generated always as identity primary key,
  conversation_id bigint not null references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  kind text not null default 'text' check (kind in ('text','trade')),
  payload jsonb,                                     -- ponuda za razmenu: { predmeti: [...], doplata }
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index messages_conv_idx on public.messages (conversation_id, created_at);
alter table public.messages enable row level security;
create policy "učesnici čitaju poruke" on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));
create policy "šaljem u svoj razgovor" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and read_at is null
              and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));
create policy "primalac označava pročitano" on public.messages for update to authenticated
  using (sender_id <> auth.uid() and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));
revoke update, delete on public.messages from anon, authenticated;
grant update (read_at) on public.messages to authenticated;

-- Razgovor o oglasu: vrati postojeći ili napravi novi (kupac = ja, prodavac = vlasnik oglasa)
create function public.razgovor_za_oglas(p_listing bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare r bigint; prodavac uuid;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  select seller_id into prodavac from public.listings where id = p_listing and status = 'active';
  if prodavac is null then raise exception 'Oglas ne postoji' using errcode = 'P0002'; end if;
  if prodavac = auth.uid() then raise exception 'To je tvoj oglas' using errcode = '42501'; end if;
  insert into public.conversations (listing_id, buyer_id, seller_id) values (p_listing, auth.uid(), prodavac)
    on conflict (listing_id, buyer_id) do nothing;
  select id into r from public.conversations where listing_id = p_listing and buyer_id = auth.uid();
  return r;
end $$;
revoke execute on function public.razgovor_za_oglas(bigint) from public, anon;
grant execute on function public.razgovor_za_oglas(bigint) to authenticated;

-- ---------------------------------------------------------------- recenzije
create table public.reviews (
  id bigint generated always as identity primary key,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  body text not null default '' check (char_length(body) <= 500),
  created_at timestamptz not null default now(),
  unique (seller_id, reviewer_id),
  check (seller_id <> reviewer_id)
);
alter table public.reviews enable row level security;
create policy "recenzije su javne" on public.reviews for select using (true);
-- Recenziju može da ostavi samo neko ko je sa prodavcem razgovarao o oglasu koji je prodat
create policy "recenzija posle kupovine" on public.reviews for insert to authenticated
  with check (reviewer_id = auth.uid() and exists (
    select 1 from public.conversations c join public.listings l on l.id = c.listing_id
    where c.buyer_id = auth.uid() and c.seller_id = reviews.seller_id and l.status = 'sold'));
revoke update, delete on public.reviews from anon, authenticated;

-- ---------------------------------------------------------------- kolekcija (polica)
create table public.collection_items (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 90),
  category text not null check (category in ('drustvene','kartice','figure','stripovi','retro','vinil','numizmatika','lego')),
  condition text not null check (condition in ('Novo neotvoreno','Mint','Korišćeno','Oštećeno')),
  purchase_price integer check (purchase_price is null or purchase_price >= 0),
  public boolean not null default true,              -- vidi se na javnom profilu („polica“); nabavna cena nikad
  created_at timestamptz not null default now()
);
alter table public.collection_items enable row level security;
create policy "moja kolekcija" on public.collection_items for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
-- Javna polica bez nabavnih cena
create function public.javna_polica(p_user uuid)
returns table (id text, name text, category text, condition text)
language sql stable security definer set search_path = '' as $$
  select id, name, category, condition from public.collection_items where user_id = p_user and public order by created_at
$$;
grant execute on function public.javna_polica(uuid) to anon, authenticated;

-- ---------------------------------------------------------------- potrage („Tražim“)
create table public.saved_searches (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  term text not null check (char_length(term) between 2 and 60),
  category text,
  max_price integer check (max_price is null or max_price > 0),
  include_shops boolean not null default true,
  public boolean not null default false,             -- prikaži u „Šta drugi traže“
  seen jsonb not null default '[]',
  created_at timestamptz not null default now()
);
alter table public.saved_searches enable row level security;
create policy "moje potrage" on public.saved_searches for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create function public.sta_drugi_traze()
returns table (username text, city text, term text, category text, max_price integer, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.username, p.city, s.term, s.category, s.max_price, s.created_at
  from public.saved_searches s join public.profiles p on p.id = s.user_id
  where s.public order by s.created_at desc limit 50
$$;
grant execute on function public.sta_drugi_traze() to anon, authenticated;

-- ---------------------------------------------------------------- događaji
create table public.events (
  id text primary key,
  title text not null,
  kind text not null,
  city text not null,
  venue text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  description text not null default '',
  base_going integer not null default 0,             -- broj prijavljenih van sajta (npr. sa Facebook događaja)
  check (ends_at > starts_at)
);
alter table public.events enable row level security;
create policy "događaji su javni" on public.events for select using (true);

create table public.event_attendees (
  event_id text not null references public.events (id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  primary key (event_id, user_id)
);
alter table public.event_attendees enable row level security;
create policy "moji dolasci" on public.event_attendees for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create function public.broj_dolazaka() returns table (event_id text, going integer)
language sql stable security definer set search_path = '' as $$
  select e.id, e.base_going + count(a.user_id)::int from public.events e left join public.event_attendees a on a.event_id = e.id group by e.id
$$;
grant execute on function public.broj_dolazaka() to anon, authenticated;

-- ---------------------------------------------------------------- poređenje cena (puni ga uvoz feedova)
create table public.shops (
  id text primary key,
  name text not null,
  city text not null,
  site text not null,
  shipping integer not null default 0,
  free_from integer
);
create table public.products (
  id text primary key,
  name text not null,
  category text not null,
  brand text,
  gtin text,
  updated_at timestamptz not null default now()
);
create table public.offers (
  product_id text not null references public.products (id) on delete cascade,
  shop_id text not null references public.shops (id) on delete cascade,
  title text not null,
  price integer not null,
  old_price integer,
  availability text not null check (availability in ('na_stanju','prednarudzba','nema')),
  link text not null,
  updated_at timestamptz not null default now(),
  primary key (product_id, shop_id)
);
create table public.price_history (
  product_id text not null references public.products (id) on delete cascade,
  day date not null,
  min_price integer not null,
  primary key (product_id, day)
);
alter table public.shops enable row level security;
alter table public.products enable row level security;
alter table public.offers enable row level security;
alter table public.price_history enable row level security;
create policy "javno" on public.shops for select using (true);
create policy "javno" on public.products for select using (true);
create policy "javno" on public.offers for select using (true);
create policy "javno" on public.price_history for select using (true);
revoke insert, update, delete on public.shops, public.products, public.offers, public.price_history from anon, authenticated;

-- ---------------------------------------------------------------- statistika prodavaca
create view public.seller_stats with (security_invoker = true) as
  select p.id, p.username,
         (select round(avg(r.rating)::numeric, 1) from public.reviews r where r.seller_id = p.id) as rating,
         (select count(*) from public.reviews r where r.seller_id = p.id)::int as review_count,
         p.imported_sales + (select count(*) from public.listings l where l.seller_id = p.id and l.status = 'sold')::int as sold_count
  from public.profiles p;

-- ---------------------------------------------------------------- fotografije
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('oglasi', 'oglasi', true, 2 * 1024 * 1024, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
-- Svako otprema samo u svoju fasciklu: oglasi/<user id>/...
create policy "otpremam u svoju fasciklu" on storage.objects for insert to authenticated
  with check (bucket_id = 'oglasi' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "brišem svoje slike" on storage.objects for delete to authenticated
  using (bucket_id = 'oglasi' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------- realtime
alter publication supabase_realtime add table public.bids, public.listings, public.messages;
