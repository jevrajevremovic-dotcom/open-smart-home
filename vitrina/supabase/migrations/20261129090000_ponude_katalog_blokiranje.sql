-- Vitrina: blokiranje korisnika, ponude za nižu cenu (i za više stvari odjednom), popust na više stvari,
-- praćenje oglasa i pad cene, katalog (imam / želim), detaljna ocena stanja i broj kupovina na profilu.

-- ---------------------------------------------------------------- blokiranje
create table public.blocks (
  blocker_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
alter table public.blocks enable row level security;
create policy "moje blokade" on public.blocks for all to authenticated using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

-- Da li je p_ko blokirao p_koga (ko koga blokira nije javno, pa se proverava ovde)
create function public.blokirao(p_ko uuid, p_koga uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.blocks where blocker_id = p_ko and blocked_id = p_koga)
$$;
revoke execute on function public.blokirao(uuid, uuid) from public, anon;
grant execute on function public.blokirao(uuid, uuid) to authenticated;

-- Blokiran kupac ne može da započne razgovor
create or replace function public.razgovor_za_oglas(p_listing bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare r bigint; prodavac uuid;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  select seller_id into prodavac from public.listings where id = p_listing and status = 'active';
  if prodavac is null then raise exception 'Oglas ne postoji' using errcode = 'P0002'; end if;
  if prodavac = auth.uid() then raise exception 'To je tvoj oglas' using errcode = '42501'; end if;
  if public.blokirao(prodavac, auth.uid()) then raise exception 'Prodavac ne prima poruke od tebe' using errcode = '42501'; end if;
  insert into public.conversations (listing_id, buyer_id, seller_id) values (p_listing, auth.uid(), prodavac)
    on conflict (listing_id, buyer_id) do nothing;
  select id into r from public.conversations where listing_id = p_listing and buyer_id = auth.uid();
  return r;
end $$;

-- Poruke: direktno se upisuju samo obične i ponude za razmenu (ponude za cenu idu kroz posalji_ponudu),
-- i ne ako te je druga strana blokirala
alter table public.messages drop constraint messages_kind_check;
alter table public.messages add constraint messages_kind_check check (kind in ('text','trade','system','offer'));
drop policy "šaljem u svoj razgovor" on public.messages;
create policy "šaljem u svoj razgovor" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and read_at is null and kind in ('text','trade')
              and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)
                          and not public.blokirao(case when c.buyer_id = auth.uid() then c.seller_id else c.buyer_id end, auth.uid())));

-- ---------------------------------------------------------------- nove kolone oglasa i profila
alter table public.listings
  add column catalog_id text check (catalog_id is null or catalog_id ~ '^[a-z0-9-]{2,60}$'),
  add column grade text check (grade is null or char_length(grade) <= 24),
  add column accepts_offers boolean not null default true;
grant update (catalog_id, grade, accepts_offers, price) on public.listings to authenticated;

-- Popust kad kupac uzme više stvari od istog prodavca (npr. 3+ stvari = 10%)
alter table public.profiles
  add column bundle_min smallint check (bundle_min is null or bundle_min between 2 and 10),
  add column bundle_pct smallint check (bundle_pct is null or bundle_pct between 1 and 50);
grant update (bundle_min, bundle_pct) on public.profiles to authenticated;
grant select (bundle_min, bundle_pct) on public.profiles to anon, authenticated;

-- ---------------------------------------------------------------- promena cene i obaveštenje „pojeftinilo“
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda'));

-- Kad prodavac spusti cenu, stara cena ostaje precrtana (najviša dosadašnja), a kod poskupljenja se briše
create function public.pre_promene_cene() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.price is distinct from old.price then
    if old.is_auction then raise exception 'Cena licitacije se ne menja posle objave' using errcode = '42501'; end if;
    if new.price < old.price then new.old_price := greatest(coalesce(old.old_price, 0), old.price);
    elsif new.price >= coalesce(old.old_price, 0) then new.old_price := null; end if;
  end if;
  return new;
end $$;
create trigger pre_promene_cene before update of price on public.listings for each row execute function public.pre_promene_cene();

create function public.posle_promene_cene() returns trigger
language plpgsql security definer set search_path = '' as $$
declare f record;
begin
  if new.status <> 'active' or new.price >= old.price then return null; end if;
  for f in select user_id from public.favorites where listing_id = new.id and user_id <> new.seller_id loop
    perform public.obavesti(f.user_id, 'pojeftinilo', new.id, jsonb_build_object('naslov', new.title, 'iznos', new.price, 'staro', old.price), 'pojeftinilo:' || new.id || ':' || new.price);
  end loop;
  return null;
end $$;
create trigger posle_promene_cene after update of price on public.listings for each row execute function public.posle_promene_cene();

-- Koliko ljudi prati (sačuvalo) svaki aktivan oglas. Ko prati nije javno, broj jeste.
create function public.broj_cuvanja() returns table (listing_id bigint, n integer)
language sql stable security definer set search_path = '' as $$
  select f.listing_id, count(*)::int from public.favorites f join public.listings l on l.id = f.listing_id
  where l.status = 'active' group by f.listing_id
$$;
grant execute on function public.broj_cuvanja() to anon, authenticated;

-- ---------------------------------------------------------------- ponude za nižu cenu
create function public.rsd(p integer) returns text
language sql immutable set search_path = '' as $$ select replace(to_char(p, 'FM999G999G999'), ',', '.') || ' RSD' $$;
-- Kupac nudi iznos za jedan oglas ili za više oglasa istog prodavca (p_oglasi). Ponuda je poruka vrste 'offer':
-- payload { iznos, status: ceka | prihvacena | odbijena | povucena | zamenjena, oglasi: [id…] }.
create function public.posalji_ponudu(p_listing bigint, p_iznos integer, p_oglasi bigint[] default null, p_poruka text default null) returns bigint
language plpgsql security definer set search_path = '' as $$
declare conv bigint; o record; svi bigint[]; zbir integer; naslovi text; tekst text;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  svi := (select array_agg(distinct x) from unnest(coalesce(p_oglasi, '{}') || array[p_listing]) x);
  if cardinality(svi) > 20 then raise exception 'Najviše 20 stvari u jednoj ponudi' using errcode = 'P0001'; end if;
  select * into o from public.listings where id = p_listing;
  if not found or o.status <> 'active' then raise exception 'Oglas ne postoji' using errcode = 'P0002'; end if;
  if o.is_auction then raise exception 'Na licitaciji se licitira, ne šalje ponuda' using errcode = 'P0001'; end if;
  if exists (select 1 from public.listings l where l.id = any (svi)
             and (l.status <> 'active' or l.is_auction or l.seller_id <> o.seller_id or not l.accepts_offers)) or
     (select count(*) from public.listings where id = any (svi)) <> cardinality(svi) then
    raise exception 'Neki od oglasa nisu dostupni za ponudu' using errcode = 'P0001';
  end if;
  select sum(price)::int, string_agg(title, ', ' order by id) into zbir, naslovi from public.listings where id = any (svi);
  if p_iznos >= zbir then raise exception 'Ponuda treba da bude niža od cene (%)', zbir using errcode = 'P0001'; end if;
  if p_iznos < ceil(zbir * 0.4) then raise exception 'Ponuda je preniska. Najmanje % RSD.', ceil(zbir * 0.4)::int using errcode = 'P0001'; end if;
  conv := public.razgovor_za_oglas(p_listing);
  update public.messages set payload = payload || '{"status":"zamenjena"}'
    where conversation_id = conv and kind = 'offer' and payload->>'status' = 'ceka';
  tekst := 'Ponuda: ' || public.rsd(p_iznos) ||
           case when cardinality(svi) > 1 then ' za ' || cardinality(svi) || ' stvari: ' || naslovi else '' end ||
           case when coalesce(trim(p_poruka), '') <> '' then E'\n' || left(trim(p_poruka), 500) else '' end;
  insert into public.messages (conversation_id, sender_id, body, kind, payload)
    values (conv, auth.uid(), left(tekst, 2000), 'offer', jsonb_build_object('iznos', p_iznos, 'status', 'ceka', 'oglasi', to_jsonb(svi), 'zbir', zbir));
  return conv;
end $$;
revoke execute on function public.posalji_ponudu(bigint, integer, bigint[], text) from public, anon;
grant execute on function public.posalji_ponudu(bigint, integer, bigint[], text) to authenticated;

-- Odgovor na ponudu: primalac prihvata, odbija ili daje kontraponudu; pošiljalac može da je povuče.
create function public.odgovori_na_ponudu(p_poruka bigint, p_odluka text, p_iznos integer default null) returns void
language plpgsql security definer set search_path = '' as $$
declare m record; c record; kupac uuid; iznos integer; ids bigint[]; zbir integer; l record; naslov text; ime text;
begin
  select * into m from public.messages where id = p_poruka and kind = 'offer';
  if not found then raise exception 'Ponuda ne postoji' using errcode = 'P0002'; end if;
  select * into c from public.conversations where id = m.conversation_id;
  if auth.uid() not in (c.buyer_id, c.seller_id) then raise exception 'Nije tvoja ponuda' using errcode = '42501'; end if;
  if m.payload->>'status' <> 'ceka' then raise exception 'Na ovu ponudu je već odgovoreno' using errcode = 'P0001'; end if;
  if p_odluka = 'povuci' then
    if m.sender_id <> auth.uid() then raise exception 'Samo pošiljalac povlači ponudu' using errcode = '42501'; end if;
  elsif m.sender_id = auth.uid() then raise exception 'Čeka se odgovor druge strane' using errcode = '42501';
  end if;
  iznos := (m.payload->>'iznos')::int;
  ids := array(select jsonb_array_elements_text(m.payload->'oglasi')::bigint);
  kupac := c.buyer_id;
  select username into ime from public.profiles where id = auth.uid();
  select title into naslov from public.listings where id = c.listing_id;

  if p_odluka = 'prihvati' then
    if exists (select 1 from public.listings where id = any (ids) and status <> 'active') then
      raise exception 'Neki od oglasa više nisu aktivni' using errcode = 'P0001';
    end if;
    select sum(price)::int into zbir from public.listings where id = any (ids);
    -- Konačna cena se deli po oglasima srazmerno ceni
    for l in select id, price from public.listings where id = any (ids) loop
      update public.listings set status = 'sold', winner_id = kupac, final_price = greatest(1, round(iznos::numeric * l.price / zbir)), ended_at = now() where id = l.id;
    end loop;
    update public.messages set payload = payload || '{"status":"prihvacena"}' where id = m.id;
    insert into public.messages (conversation_id, sender_id, body, kind) values (c.id, null,
      'Ponuda od ' || public.rsd(iznos) || ' je prihvaćena. Oglas je označen kao prodat; dogovorite plaćanje i slanje.', 'system');
  elsif p_odluka = 'odbij' then
    update public.messages set payload = payload || '{"status":"odbijena"}' where id = m.id;
    insert into public.messages (conversation_id, sender_id, body, kind) values (c.id, null, 'Ponuda od ' || public.rsd(iznos) || ' je odbijena.', 'system');
  elsif p_odluka = 'povuci' then
    update public.messages set payload = payload || '{"status":"povucena"}' where id = m.id;
    insert into public.messages (conversation_id, sender_id, body, kind) values (c.id, null, 'Ponuda je povučena.', 'system');
  elsif p_odluka = 'kontra' then
    select sum(price)::int into zbir from public.listings where id = any (ids);
    if p_iznos is null or p_iznos <= iznos or p_iznos >= zbir then
      raise exception 'Kontraponuda treba da bude između % i % RSD', iznos, zbir using errcode = 'P0001';
    end if;
    update public.messages set payload = payload || '{"status":"zamenjena"}' where id = m.id;
    insert into public.messages (conversation_id, sender_id, body, kind, payload) values (c.id, auth.uid(),
      'Kontraponuda: ' || public.rsd(p_iznos), 'offer',
      jsonb_build_object('iznos', p_iznos, 'status', 'ceka', 'oglasi', m.payload->'oglasi', 'zbir', zbir));
    return; -- nova poruka sama šalje obaveštenje
  else
    raise exception 'Nepoznata odluka' using errcode = 'P0001';
  end if;
  if p_odluka <> 'povuci' then
    perform public.obavesti(m.sender_id, 'ponuda', c.listing_id,
      jsonb_build_object('naslov', naslov, 'iznos', iznos, 'odluka', p_odluka, 'od', ime, 'razgovor', c.id));
  end if;
end $$;
revoke execute on function public.odgovori_na_ponudu(bigint, text, integer) from public, anon;
grant execute on function public.odgovori_na_ponudu(bigint, text, integer) to authenticated;

-- ---------------------------------------------------------------- katalog: imam / želim
create table public.catalog_marks (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  catalog_id text not null check (catalog_id ~ '^[a-z0-9-]{2,60}$'),
  kind text not null check (kind in ('imam','zelim')),
  created_at timestamptz not null default now(),
  primary key (user_id, catalog_id, kind)
);
alter table public.catalog_marks enable row level security;
create policy "moje oznake" on public.catalog_marks for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create function public.katalog_brojevi() returns table (catalog_id text, imam integer, zelim integer)
language sql stable security definer set search_path = '' as $$
  select catalog_id, count(*) filter (where kind = 'imam')::int, count(*) filter (where kind = 'zelim')::int
  from public.catalog_marks group by catalog_id
$$;
grant execute on function public.katalog_brojevi() to anon, authenticated;

-- Novi oglas za predmet iz kataloga → obavesti one koji ga žele
create function public.obavesti_zeljene() returns trigger
language plpgsql security definer set search_path = '' as $$
declare f record;
begin
  if new.status <> 'active' or new.catalog_id is null then return null; end if;
  for f in select user_id from public.catalog_marks where catalog_id = new.catalog_id and kind = 'zelim' and user_id <> new.seller_id loop
    perform public.obavesti(f.user_id, 'trazim', new.id, jsonb_build_object('naslov', new.title, 'iznos', new.price, 'pojam', new.title), 'trazim:' || new.id);
  end loop;
  return null;
end $$;
create trigger obavesti_zeljene after insert on public.listings for each row execute function public.obavesti_zeljene();

-- ---------------------------------------------------------------- statistika: i kupovine
create or replace view public.seller_stats with (security_invoker = true) as
  select p.id, p.username,
         (select round(avg(r.rating)::numeric, 1) from public.reviews r where r.seller_id = p.id) as rating,
         (select count(*) from public.reviews r where r.seller_id = p.id)::int as review_count,
         p.imported_sales + (select count(*) from public.listings l where l.seller_id = p.id and l.status = 'sold')::int as sold_count,
         (select count(*) from public.listings l where l.winner_id = p.id and l.status = 'sold')::int as bought_count
  from public.profiles p;
