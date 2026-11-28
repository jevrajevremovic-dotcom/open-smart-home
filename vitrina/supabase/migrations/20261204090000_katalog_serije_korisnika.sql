-- Geek Srbija: katalog i serije koje prave korisnici (uz odobrenje moderatora), duplikati u serijama,
-- javni napredak u serijama i razmena duplikata. Stari ugrađeni katalog i serije se brišu.

-- Stari predmeti i serije su bili ugrađeni u kod; oznake na njih više ne važe
delete from public.catalog_marks;
delete from public.series_progress;
update public.listings set catalog_id = null where catalog_id is not null;

create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$ select k in ('drustvene','kartice','figure','stripovi','retro','vinil','numizmatika','lego') $$;

-- ---------------------------------------------------------------- katalog
create table public.catalog_items (
  id text primary key default ('p' || substr(md5(random()::text || clock_timestamp()::text), 1, 10)) check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 2 and 120),
  category text not null check (public.je_kategorija(category)),
  brand text check (brand is null or char_length(brand) <= 80),
  year smallint check (year is null or year between 1850 and 2100),
  number text check (number is null or char_length(number) <= 40),
  description text not null default '' check (char_length(description) <= 1000),
  status text not null default 'predlog' check (status in ('predlog','odobren','odbijen')),
  created_by uuid references public.profiles (id) on delete set null,
  review_note text,
  created_at timestamptz not null default now()
);
create index catalog_items_naziv on public.catalog_items using gin (name gin_trgm_ops);
alter table public.catalog_items enable row level security;
create policy "odobreni predmeti su javni" on public.catalog_items for select
  using (status = 'odobren' or created_by = auth.uid() or public.je_moderator());
revoke insert, update, delete on public.catalog_items from anon, authenticated;

-- ---------------------------------------------------------------- serije
create table public.series (
  id text primary key default ('s' || substr(md5(random()::text || clock_timestamp()::text), 1, 10)) check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 3 and 120),
  category text not null check (public.je_kategorija(category)),
  description text not null default '' check (char_length(description) <= 1000),
  keyword text not null check (char_length(keyword) between 2 and 60),   -- po čemu se prepoznaju oglasi (npr. „zagor“)
  num_from integer check (num_from is null or num_from between 0 and 100000),
  num_to integer check (num_to is null or num_to between 0 and 100000),
  items text[] check (items is null or (cardinality(items) between 2 and 500)),
  status text not null default 'predlog' check (status in ('predlog','odobren','odbijen')),
  created_by uuid references public.profiles (id) on delete set null,
  review_note text,
  created_at timestamptz not null default now(),
  -- ili opseg brojeva (do 2000 brojeva) ili spisak naziva
  check ((items is null and num_from is not null and num_to is not null and num_to >= num_from and num_to - num_from < 2000)
      or (items is not null and num_from is null and num_to is null))
);
alter table public.series enable row level security;
create policy "odobrene serije su javne" on public.series for select
  using (status = 'odobren' or created_by = auth.uid() or public.je_moderator());
revoke insert, update, delete on public.series from anon, authenticated;

-- Napredak: imam, duplikati (višak za razmenu) i da li se vidi na profilu
alter table public.series_progress
  add column dupes text[] not null default '{}' check (cardinality(dupes) <= 2000),
  add column public boolean not null default true;
alter table public.series_progress add constraint series_progress_series_fk foreign key (series_id) references public.series (id) on delete cascade;

-- Javni napredak jednog kolekcionara (profil)
create function public.javne_serije(p_user uuid) returns table (series_id text, name text, imam integer, ukupno integer, duplikata integer)
language sql stable security definer set search_path = '' as $$
  select s.id, s.name, cardinality(sp.have), coalesce(cardinality(s.items), s.num_to - s.num_from + 1), cardinality(sp.dupes)
  from public.series_progress sp join public.series s on s.id = sp.series_id
  where sp.user_id = p_user and sp.public and s.status = 'odobren' and cardinality(sp.have) > 0
  order by cardinality(sp.have) desc
$$;
grant execute on function public.javne_serije(uuid) to anon, authenticated;

-- Ko još skuplja seriju: šta ima i šta mu je višak (za razmenu duplikata)
create function public.kolekcionari_serije(p_series text) returns table (username text, imam text[], duplikati text[], azurirano timestamptz)
language sql stable security definer set search_path = '' as $$
  select p.username, sp.have, sp.dupes, sp.updated_at
  from public.series_progress sp join public.profiles p on p.id = sp.user_id
  where sp.series_id = p_series and sp.public and (cardinality(sp.have) > 0 or cardinality(sp.dupes) > 0)
    and (p.banned_until is null or p.banned_until < now())
  order by sp.updated_at desc
  limit 200
$$;
grant execute on function public.kolekcionari_serije(text) to anon, authenticated;

-- ---------------------------------------------------------------- predlozi i moderacija
alter table public.moderation_log drop constraint moderation_log_target_type_check;
alter table public.moderation_log add constraint moderation_log_target_type_check
  check (target_type in ('listing','user','report','term','event','catalog','series'));

create function public.predlozi_predmet(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare novi text; mod boolean := public.je_moderator();
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  if not mod and (select count(*) from public.catalog_items where created_by = auth.uid() and status = 'predlog') >= 10 then
    raise exception 'Već imaš 10 predloga koji čekaju odobrenje' using errcode = 'P0001';
  end if;
  insert into public.catalog_items (name, category, brand, year, number, description, status, created_by)
  values (trim(p->>'naziv'), p->>'kat', nullif(trim(p->>'brend'), ''), nullif(p->>'godina', '')::smallint, nullif(trim(p->>'broj'), ''),
          coalesce(trim(p->>'opis'), ''), case when mod then 'odobren' else 'predlog' end, auth.uid())
  returning id into novi;
  return novi;
end $$;

create function public.predlozi_seriju(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare novi text; mod boolean := public.je_moderator(); stavke text[];
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  if not mod and (select count(*) from public.series where created_by = auth.uid() and status = 'predlog') >= 5 then
    raise exception 'Već imaš 5 serija koje čekaju odobrenje' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p->'stavke') = 'array' then
    select array_agg(left(trim(x), 80)) into stavke from jsonb_array_elements_text(p->'stavke') x where trim(x) <> '';
  end if;
  insert into public.series (name, category, description, keyword, num_from, num_to, items, status, created_by)
  values (trim(p->>'naziv'), p->>'kat', coalesce(trim(p->>'opis'), ''), lower(trim(p->>'kljuc')),
          case when stavke is null then (p->>'od')::int end, case when stavke is null then (p->>'do')::int end, stavke,
          case when mod then 'odobren' else 'predlog' end, auth.uid())
  returning id into novi;
  return novi;
end $$;

-- Moderator: odobri, odbij, obriši ili izmeni (polja kao u predlogu)
create function public.mod_katalog(p_tip text, p_id text, p_akcija text, p_polja jsonb default null, p_razlog text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare stavke text[];
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_tip = 'predmet' then
    if p_polja is not null then
      update public.catalog_items set name = coalesce(nullif(trim(p_polja->>'naziv'), ''), name), category = coalesce(nullif(p_polja->>'kat', ''), category),
        brand = nullif(trim(coalesce(p_polja->>'brend', brand)), ''), year = coalesce(nullif(p_polja->>'godina', '')::smallint, year),
        number = nullif(trim(coalesce(p_polja->>'broj', number)), ''), description = coalesce(p_polja->>'opis', description)
      where id = p_id;
    end if;
    if p_akcija = 'odobri' then update public.catalog_items set status = 'odobren', review_note = null where id = p_id;
    elsif p_akcija = 'odbij' then update public.catalog_items set status = 'odbijen', review_note = p_razlog where id = p_id;
    elsif p_akcija = 'obrisi' then update public.listings set catalog_id = null where catalog_id = p_id; delete from public.catalog_marks where catalog_id = p_id; delete from public.catalog_items where id = p_id;
    elsif p_akcija <> 'izmeni' then raise exception 'Nepoznata radnja' using errcode = 'P0001'; end if;
  elsif p_tip = 'serija' then
    if p_polja is not null then
      if jsonb_typeof(p_polja->'stavke') = 'array' then
        select array_agg(left(trim(x), 80)) into stavke from jsonb_array_elements_text(p_polja->'stavke') x where trim(x) <> '';
      end if;
      update public.series set name = coalesce(nullif(trim(p_polja->>'naziv'), ''), name), category = coalesce(nullif(p_polja->>'kat', ''), category),
        description = coalesce(p_polja->>'opis', description), keyword = coalesce(nullif(lower(trim(p_polja->>'kljuc')), ''), keyword),
        num_from = case when stavke is null and p_polja ? 'od' then (p_polja->>'od')::int when stavke is not null then null else num_from end,
        num_to = case when stavke is null and p_polja ? 'do' then (p_polja->>'do')::int when stavke is not null then null else num_to end,
        items = case when stavke is not null then stavke when p_polja ? 'od' then null else items end
      where id = p_id;
    end if;
    if p_akcija = 'odobri' then update public.series set status = 'odobren', review_note = null where id = p_id;
    elsif p_akcija = 'odbij' then update public.series set status = 'odbijen', review_note = p_razlog where id = p_id;
    elsif p_akcija = 'obrisi' then delete from public.series where id = p_id;
    elsif p_akcija <> 'izmeni' then raise exception 'Nepoznata radnja' using errcode = 'P0001'; end if;
  else
    raise exception 'Nepoznat tip' using errcode = 'P0001';
  end if;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
  values (auth.uid(), p_tip || '_' || p_akcija, case when p_tip = 'predmet' then 'catalog' else 'series' end, p_id, p_razlog);
end $$;

revoke execute on function public.predlozi_predmet(jsonb), public.predlozi_seriju(jsonb), public.mod_katalog(text, text, text, jsonb, text) from public, anon;
grant execute on function public.predlozi_predmet(jsonb), public.predlozi_seriju(jsonb), public.mod_katalog(text, text, text, jsonb, text) to authenticated;
