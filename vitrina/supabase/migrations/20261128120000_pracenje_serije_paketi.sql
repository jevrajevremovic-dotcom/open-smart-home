-- Vitrina: praćenje prodavaca, kolekcionarske serije, paketi po delovima i načini dostave.

-- ---------------------------------------------------------------- oglasi: delovi paketa i dostava
alter table public.listings
  add column items jsonb not null default '[]' check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 30),
  add column shipping text[] not null default '{}' check (shipping <@ array['posta','licno']);
grant update (items, shipping) on public.listings to authenticated;

-- ---------------------------------------------------------------- praćenje prodavaca
create table public.follows (
  follower_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, seller_id),
  check (follower_id <> seller_id)
);
alter table public.follows enable row level security;
create policy "moja praćenja" on public.follows for all to authenticated using (follower_id = auth.uid()) with check (follower_id = auth.uid());
-- Broj pratilaca je javan, a ko koga prati nije
create function public.broj_pratilaca(p_seller uuid) returns integer
language sql stable security definer set search_path = '' as $$ select count(*)::int from public.follows where seller_id = p_seller $$;
grant execute on function public.broj_pratilaca(uuid) to anon, authenticated;

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje'));

-- Novi oglas praćenog prodavca → obaveštenje pratiocima (dodaje se postojećem trigeru posle_oglasa)
create function public.obavesti_pratioce() returns trigger
language plpgsql security definer set search_path = '' as $$
declare f record; ime text;
begin
  if new.status <> 'active' then return null; end if;
  select username into ime from public.profiles where id = new.seller_id;
  for f in select follower_id from public.follows where seller_id = new.seller_id loop
    perform public.obavesti(f.follower_id, 'pracenje', new.id, jsonb_build_object('naslov', new.title, 'iznos', new.price, 'prodavac', ime), 'pracenje:' || new.id);
  end loop;
  return null;
end $$;
create trigger obavesti_pratioce after insert on public.listings for each row execute function public.obavesti_pratioce();

-- ---------------------------------------------------------------- kolekcionarske serije (šta imam)
create table public.series_progress (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  series_id text not null check (char_length(series_id) <= 40),
  have text[] not null default '{}' check (cardinality(have) <= 2000),
  updated_at timestamptz not null default now(),
  primary key (user_id, series_id)
);
alter table public.series_progress enable row level security;
create policy "moje serije" on public.series_progress for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
