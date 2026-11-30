-- Geek Srbija: vrste (podkategorije) za sve kategorije, ime i prezime i telefon korisnika
-- (privatno, samo vlasnik ih čita) i izbor šta se prikazuje drugima.

-- ---------------------------------------------------------------- vrste za sve kategorije
create function public.je_podkategorija(k text, p text) returns boolean
language sql immutable set search_path = '' as $$
  select p is null or (k, p) in (values
    ('stripovi','manga'), ('stripovi','bonelli'), ('stripovi','americki'), ('stripovi','evropski'), ('stripovi','ostalo'),
    ('drustvene','strateske'), ('drustvene','porodicne'), ('drustvene','kooperativne'), ('drustvene','party'), ('drustvene','ostalo'),
    ('kartice','pokemon'), ('kartice','magic'), ('kartice','yugioh'), ('kartice','sportske'), ('kartice','ostalo'),
    ('figure','funko'), ('figure','akcione'), ('figure','anime'), ('figure','statue'), ('figure','ostalo'),
    ('videoigre','konzole'), ('videoigre','playstation'), ('videoigre','nintendo'), ('videoigre','xbox'), ('videoigre','pc'), ('videoigre','retro'), ('videoigre','oprema'),
    ('muzika','ploce'), ('muzika','cd'), ('muzika','kasete'), ('muzika','ostalo'),
    ('numizmatika','kovanice'), ('numizmatika','novcanice'), ('numizmatika','marke'), ('numizmatika','razglednice'), ('numizmatika','medalje'), ('numizmatika','ostalo'),
    ('lego','starwars'), ('lego','technic'), ('lego','city'), ('lego','ideas'), ('lego','harrypotter'), ('lego','ostalo'),
    ('slicice','fudbal'), ('slicice','crtani'), ('slicice','anime'), ('slicice','albumi'), ('slicice','ostalo'),
    ('modeli','autici'), ('modeli','modeli'), ('modeli','makete'), ('modeli','vozici'), ('modeli','ostalo'),
    ('minijature','warhammer40k'), ('minijature','sigmar'), ('minijature','rpg'), ('minijature','boje'), ('minijature','ostalo'),
    ('igracke','retro'), ('igracke','lutke'), ('igracke','plisane'), ('igracke','kinder'), ('igracke','ostalo'),
    ('film','dvd'), ('film','bluray'), ('film','vhs'), ('film','posteri'), ('film','ostalo'),
    ('odeca','majice'), ('odeca','duksevi'), ('odeca','jakne'), ('odeca','kape'), ('odeca','cosplay'), ('odeca','ostalo'),
    ('tablice','jugoslovenske'), ('tablice','srpske'), ('tablice','strane'), ('tablice','ostalo'))
$$;
alter table public.listings drop constraint listings_subcategory_check;

create or replace function public.oznaci_izmenu_oglasa() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.title, new.description, new.condition, new.price, new.city, new.trade, new.shipping, new.photos, new.subcategory)
     is distinct from (old.title, old.description, old.condition, old.price, old.city, old.trade, old.shipping, old.photos, old.subcategory)
     and old.created_at < now() - interval '10 minutes' then
    new.edited_at := now();
  end if;
  if not public.je_podkategorija(new.category, new.subcategory) then new.subcategory := null; end if;
  return new;
end $$;

-- postojeći oglasi: vrsta po naslovu (okidač je isključen, da se ne upiše kao izmena oglasa)
alter table public.listings disable trigger oznaci_izmenu;
update public.listings l set subcategory = v.p from (
  select id, case category
    when 'drustvene' then case when lower(title) ~ '(codenames|dixit|exploding|uno|party|activity|alias|taboo)' then 'party'
      when lower(title) ~ '(pandemic|spirit island|gloomhaven|hanabi|the crew|arkham|kooperativ)' then 'kooperativne'
      when lower(title) ~ '(carcassonne|ticket to ride|catan|azul|kingdomino|splendor|porodi)' then 'porodicne'
      when lower(title) ~ '(wingspan|terraforming|brass|scythe|twilight|ark nova|everdell|agricola|strateg)' then 'strateske' end
    when 'kartice' then case when lower(title) ~ '(pok[eé]mon|pikachu|charizard)' then 'pokemon' when lower(title) ~ '(magic|mtg)' then 'magic'
      when lower(title) ~ '(yu-?gi)' then 'yugioh' when lower(title) ~ '(panini|topps|nba|fudbal|sport)' then 'sportske' end
    when 'figure' then case when lower(title) ~ 'funko' then 'funko' when lower(title) ~ '(statue|bista|bust|1/4|1/6 scale)' then 'statue'
      when lower(title) ~ '(anime|figma|nendoroid|banpresto|dragon ball|one piece|naruto)' then 'anime' when lower(title) ~ '(marvel legends|action|hot toys|mcfarlane|neca)' then 'akcione' end
    when 'videoigre' then case when lower(title) ~ '(konzol|console|game ?boy|ps[1-5] konz)' then 'konzole' when lower(title) ~ '(ps1|ps2|nes|snes|sega|atari|commodore|retro)' then 'retro'
      when lower(title) ~ '(ps[345]|playstation)' then 'playstation' when lower(title) ~ '(nintendo|switch|wii|3ds)' then 'nintendo' when lower(title) ~ 'xbox' then 'xbox'
      when lower(title) ~ '(\mpc\M|steam)' then 'pc' when lower(title) ~ '(d[žz]ojstik|kontroler|controller)' then 'oprema' end
    when 'muzika' then case when lower(title) ~ '(\mlp\M|vinil|plo[čc]a|gramofon)' then 'ploce' when lower(title) ~ '(\mcd\M|compact disc)' then 'cd' when lower(title) ~ '(kaset|\mmc\M)' then 'kasete' end
    when 'numizmatika' then case when lower(title) ~ '(mark[ae]|filatel)' then 'marke' when lower(title) ~ 'razglednic' then 'razglednice'
      when lower(title) ~ '(nov[čc]anic)' then 'novcanice' when lower(title) ~ '(medalj|orden)' then 'medalje' when lower(title) ~ '(kovanic|nov[čc]i[ćc]|dinar)' then 'kovanice' end
    when 'lego' then case when lower(title) ~ 'star wars' then 'starwars' when lower(title) ~ 'technic' then 'technic' when lower(title) ~ '\mcity\M' then 'city'
      when lower(title) ~ '(ideas|creator expert|icons)' then 'ideas' when lower(title) ~ 'harry potter' then 'harrypotter' end
    when 'slicice' then case when lower(title) ~ '(euro|svetsko|mundijal|world cup|fudbal|liga|uefa)' then 'fudbal' when lower(title) ~ '(pok[eé]mon|anime|dragon ball)' then 'anime'
      when lower(title) ~ '(disney|diznij|crtan|film)' then 'crtani' when lower(title) ~ 'album' then 'albumi' end
    when 'modeli' then case when lower(title) ~ '(hot wheels|matchbox|auti[ćc])' then 'autici' when lower(title) ~ '(1:18|1:24|1:43|diecast|die-cast)' then 'modeli'
      when lower(title) ~ '(maket|kit|revell|tamiya|airfix)' then 'makete' when lower(title) ~ '(vozi[ćc]|m[äa]rklin|piko)' then 'vozici' end
    when 'minijature' then case when lower(title) ~ '(40k|space marine|warhammer 40)' then 'warhammer40k' when lower(title) ~ '(sigmar|aos)' then 'sigmar'
      when lower(title) ~ '(d&d|dungeons|rpg|pathfinder)' then 'rpg' when lower(title) ~ '(citadel|boj[ae]|vallejo|kist)' then 'boje' end
    when 'igracke' then case when lower(title) ~ '(he-man|transformers|tamagotchi|retro|gi joe)' then 'retro' when lower(title) ~ '(barbie|lutk)' then 'lutke'
      when lower(title) ~ '(pli[šs])' then 'plisane' when lower(title) ~ 'kinder' then 'kinder' end
    when 'film' then case when lower(title) ~ '(blu-?ray|4k|uhd|steelbook)' then 'bluray' when lower(title) ~ 'dvd' then 'dvd' when lower(title) ~ 'vhs' then 'vhs' when lower(title) ~ 'poster' then 'posteri' end
    when 'odeca' then case when lower(title) ~ '(majic|t-?shirt)' then 'majice' when lower(title) ~ '(duks|hoodie)' then 'duksevi' when lower(title) ~ 'jakn' then 'jakne'
      when lower(title) ~ '(kap[aeu]|ka[čc]ket)' then 'kape' when lower(title) ~ 'cosplay' then 'cosplay' end
    when 'tablice' then case when lower(title) ~ '(sfrj|jugosl|yu)' then 'jugoslovenske' when lower(title) ~ '(srbij|srpsk)' then 'srpske' end
  end as p
  from public.listings where subcategory is null and category <> 'stripovi'
) v where v.id = l.id and v.p is not null;
alter table public.listings enable trigger oznaci_izmenu;

alter table public.listings add constraint listings_podkategorija check (public.je_podkategorija(category, subcategory));

-- ---------------------------------------------------------------- ime, telefon i šta se prikazuje
create table public.profile_private (
  id uuid primary key references public.profiles (id) on delete cascade,
  full_name text check (full_name is null or char_length(full_name) between 2 and 80),
  phone text check (phone is null or phone ~ '^\+?[0-9][0-9 /-]{5,19}$'),
  show_name boolean not null default false,
  show_phone boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.profile_private enable row level security;
create policy "svoje vidim" on public.profile_private for select to authenticated using (id = auth.uid());
create policy "svoje upisujem" on public.profile_private for insert to authenticated with check (id = auth.uid());
create policy "svoje menjam" on public.profile_private for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
revoke all on public.profile_private from anon;
grant select, insert, update on public.profile_private to authenticated;

-- Novi nalog: ime, telefon i izbor prikaza iz podataka sa registracije (neispravan unos se preskače)
create or replace function public.napravi_profil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  zeljeno text := lower(coalesce(new.raw_user_meta_data ->> 'username', ''));
  ime text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '');
  tel text := nullif(trim(coalesce(new.raw_user_meta_data ->> 'phone', '')), '');
begin
  if zeljeno !~ '^[a-z0-9_]{3,24}$' or exists (select 1 from public.profiles where username = zeljeno) then
    zeljeno := 'kolekcionar_' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;
  insert into public.profiles (id, username, city) values (new.id, zeljeno, new.raw_user_meta_data ->> 'city');
  if ime is not null and char_length(ime) not between 2 and 80 then ime := null; end if;
  if tel is not null and tel !~ '^\+?[0-9][0-9 /-]{5,19}$' then tel := null; end if;
  insert into public.profile_private (id, full_name, phone, show_name, show_phone)
  values (new.id, ime, tel, coalesce((new.raw_user_meta_data ->> 'show_name')::boolean, false), coalesce((new.raw_user_meta_data ->> 'show_phone')::boolean, false));
  return new;
end $$;

-- Javni kontakt: ime samo ako ga korisnik prikazuje; telefon samo ako ga prikazuje i samo prijavljenima
create function public.javni_kontakt(p_username text) returns table (ime text, telefon text, ima_telefon boolean)
language sql stable security definer set search_path = '' as $$
  select case when pp.show_name then pp.full_name end,
         case when pp.show_phone and auth.uid() is not null then pp.phone end,
         coalesce(pp.show_phone and pp.phone is not null, false)
  from public.profiles p join public.profile_private pp on pp.id = p.id
  where p.username = lower(p_username)
$$;
grant execute on function public.javni_kontakt(text) to anon, authenticated;
