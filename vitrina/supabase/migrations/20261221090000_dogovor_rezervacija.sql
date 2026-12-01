-- Geek Srbija: rezervacija oglasa, dogovor u poruci (broj pošiljke i potvrda prijema), najniža ponuda,
-- „nosim na događaj“, fotografija za proveru i režim „na odmoru“.

-- ---------------------------------------------------------------- nove kolone i vrste
alter table public.listings
  add column reserved_for uuid references public.profiles (id) on delete set null,
  add column reserved_until timestamptz,
  add column min_offer integer check (min_offer is null or min_offer > 0),
  add column proof_photo text,
  add column proof_at timestamptz,
  add column paused_at timestamptz;
grant update (min_offer) on public.listings to authenticated;

alter table public.listings drop constraint listings_status_check;
alter table public.listings add constraint listings_status_check check (status in ('active', 'sold', 'ended', 'removed', 'expired', 'paused'));

alter table public.profiles
  add column away_until date,
  add column away_from timestamptz,
  add column away_note text check (away_note is null or char_length(away_note) <= 200);
-- profil se čita po kolonama: datum povratka i poruka su javni (vide se na profilu i oglasima)
grant select (away_until, away_note) on public.profiles to anon, authenticated;

alter table public.messages drop constraint messages_kind_check;
alter table public.messages add constraint messages_kind_check check (kind in ('text', 'trade', 'system', 'offer', 'slika', 'dogovor'));

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik','proba','prijava','istek','oceni',
   'rezervisano','rezervacija_istekla','dogovor','odmor'));

-- Status oglasa vlasnik menja samo u „prodato“ ili „uklonjeno“ (pauza ide preko odmora, aktivacija preko osvežavanja);
-- interne kolone (rezervacija, pauza, provera) menjaju samo funkcije ispod.
create function public.cuvaj_status_oglasa() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('authenticated', 'anon') and new.status is distinct from old.status
     and not (new.status in ('sold', 'removed') and old.status in ('active', 'paused', 'expired')) then
    raise exception 'Status oglasa ne može ovako da se promeni' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger cuvaj_status_oglasa before update of status on public.listings for each row execute function public.cuvaj_status_oglasa();

-- ---------------------------------------------------------------- rezervacija
-- Prodavac rezerviše oglas za kupca iz razgovora (najviše 7 dana); kupac ili prodavac je ukidaju.
create function public.rezervisi_oglas(p_razgovor bigint, p_sati integer default 48) returns timestamptz
language plpgsql security definer set search_path = '' as $$
declare c record; l record; do_ timestamptz;
begin
  select * into c from public.conversations where id = p_razgovor;
  if not found or c.seller_id <> auth.uid() then raise exception 'Samo prodavac rezerviše oglas' using errcode = '42501'; end if;
  select * into l from public.listings where id = c.listing_id for update;
  if not found or l.status <> 'active' or l.is_auction then raise exception 'Rezervisati se može samo aktivan oglas sa fiksnom cenom' using errcode = 'P0001'; end if;
  if l.reserved_for is not null and l.reserved_for <> c.buyer_id and l.reserved_until > now() then
    raise exception 'Oglas je već rezervisan za drugog kupca' using errcode = 'P0001';
  end if;
  do_ := now() + make_interval(hours => least(greatest(coalesce(p_sati, 48), 1), 168));
  update public.listings set reserved_for = c.buyer_id, reserved_until = do_ where id = l.id;
  insert into public.messages (conversation_id, sender_id, body, kind)
  values (c.id, null, 'Oglas je rezervisan za kupca do ' || to_char(do_ at time zone 'Europe/Belgrade', 'DD.MM. HH24:MI') || '. Drugi kupci za to vreme ne mogu da šalju ponude.', 'system');
  perform public.obavesti(c.buyer_id, 'rezervisano', l.id,
    jsonb_build_object('naslov', l.title, 'do', do_, 'prodavac', (select username from public.profiles where id = c.seller_id), 'razgovor', c.id));
  return do_;
end $$;

create function public.ukini_rezervaciju(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare l record; c bigint;
begin
  select * into l from public.listings where id = p_id for update;
  if not found or l.reserved_for is null then return; end if;
  if auth.uid() not in (l.seller_id, l.reserved_for) then raise exception 'Nije tvoja rezervacija' using errcode = '42501'; end if;
  select id into c from public.conversations where listing_id = l.id and buyer_id = l.reserved_for;
  update public.listings set reserved_for = null, reserved_until = null where id = l.id;
  if c is not null then
    insert into public.messages (conversation_id, sender_id, body, kind) values (c, null,
      case when auth.uid() = l.seller_id then 'Prodavac je ukinuo rezervaciju.' else 'Kupac je odustao od rezervacije.' end, 'system');
  end if;
end $$;

-- Svakog sata: istekle rezervacije se ukidaju, prodavac dobija obaveštenje
create function public.istek_rezervacija() returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id, seller_id, title from public.listings where reserved_for is not null and reserved_until < now() loop
    update public.listings set reserved_for = null, reserved_until = null where id = r.id;
    perform public.obavesti(r.seller_id, 'rezervacija_istekla', r.id, jsonb_build_object('naslov', r.title), 'rez:' || r.id || ':' || to_char(now(), 'YYYYMMDDHH24'));
  end loop;
end $$;

-- ---------------------------------------------------------------- dogovor u poruci
-- Tok: predlog (ceka) → prihvaćen (dogovoren; oglas rezervisan za kupca) → [poslato, sa brojem pošiljke] → primljeno (oglas prodat, poziv na ocenu).
create function public.predlozi_dogovor(p_razgovor bigint, p_cena integer, p_nacin text, p_rok date, p_napomena text default null) returns bigint
language plpgsql security definer set search_path = '' as $$
declare c record; l record; id_ bigint; tekst text;
begin
  select * into c from public.conversations where id = p_razgovor;
  if not found or auth.uid() not in (c.buyer_id, c.seller_id) then raise exception 'Nije tvoj razgovor' using errcode = '42501'; end if;
  if c.listing_id is null then raise exception 'Dogovor se pravi u razgovoru o oglasu' using errcode = 'P0001'; end if;
  select * into l from public.listings where id = c.listing_id;
  if not found or not (l.status = 'active' or (l.status = 'sold' and l.winner_id = c.buyer_id)) then
    raise exception 'Oglas nije dostupan za dogovor' using errcode = 'P0001';
  end if;
  if l.status = 'active' and l.reserved_for is not null and l.reserved_for <> c.buyer_id and l.reserved_until > now() then
    raise exception 'Oglas je rezervisan za drugog kupca' using errcode = 'P0001';
  end if;
  if p_cena is null or p_cena < 1 or p_cena > 10000000 then raise exception 'Upiši cenu' using errcode = 'P0001'; end if;
  if p_nacin not in ('posta', 'licno') then raise exception 'Izaberi način preuzimanja' using errcode = 'P0001'; end if;
  if p_rok is null or p_rok < current_date or p_rok > current_date + 30 then raise exception 'Rok može biti od danas do 30 dana' using errcode = 'P0001'; end if;
  if exists (select 1 from public.messages where conversation_id = c.id and kind = 'dogovor' and payload->>'status' in ('dogovoren', 'poslato')) then
    raise exception 'Već imate dogovor u toku. Otkažite ga pre novog.' using errcode = 'P0001';
  end if;
  update public.messages set payload = payload || '{"status":"zamenjen"}' where conversation_id = c.id and kind = 'dogovor' and payload->>'status' = 'ceka';
  tekst := 'Predlog dogovora: ' || public.rsd(p_cena) || ', ' || case p_nacin when 'posta' then 'slanje poštom' else 'lično preuzimanje' end
           || ', do ' || to_char(p_rok, 'DD.MM.YYYY.') || case when coalesce(trim(p_napomena), '') <> '' then E'\n' || left(trim(p_napomena), 300) else '' end;
  insert into public.messages (conversation_id, sender_id, body, kind, payload)
  values (c.id, auth.uid(), tekst, 'dogovor', jsonb_build_object('cena', p_cena, 'nacin', p_nacin, 'rok', p_rok, 'status', 'ceka',
    'napomena', nullif(left(trim(coalesce(p_napomena, '')), 300), ''), 'oglas', l.id))
  returning id into id_;
  return id_;
end $$;

create function public.dogovor_korak(p_poruka bigint, p_korak text, p_posiljka text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare m record; c record; l record; st text; novo text; sistem text; primalac uuid; ime text; broj text;
begin
  select * into m from public.messages where id = p_poruka and kind = 'dogovor' for update;
  if not found then raise exception 'Dogovor ne postoji' using errcode = 'P0002'; end if;
  select * into c from public.conversations where id = m.conversation_id;
  if auth.uid() not in (c.buyer_id, c.seller_id) then raise exception 'Nije tvoj dogovor' using errcode = '42501'; end if;
  select * into l from public.listings where id = c.listing_id for update;
  st := m.payload->>'status';
  select username into ime from public.profiles where id = auth.uid();

  if p_korak in ('prihvati', 'odbij') then
    if st <> 'ceka' then raise exception 'Na ovaj predlog je već odgovoreno' using errcode = 'P0001'; end if;
    if m.sender_id = auth.uid() then raise exception 'Čeka se odgovor druge strane' using errcode = '42501'; end if;
    if p_korak = 'prihvati' then
      if not (l.status = 'active' or (l.status = 'sold' and l.winner_id = c.buyer_id)) then raise exception 'Oglas više nije dostupan' using errcode = 'P0001'; end if;
      if l.status = 'active' and l.reserved_for is not null and l.reserved_for <> c.buyer_id and l.reserved_until > now() then
        raise exception 'Oglas je rezervisan za drugog kupca' using errcode = 'P0001';
      end if;
      novo := 'dogovoren';
      if l.status = 'active' and not l.is_auction then
        update public.listings set reserved_for = c.buyer_id, reserved_until = ((m.payload->>'rok')::date + 8)::timestamp at time zone 'Europe/Belgrade' where id = l.id;
      end if;
      sistem := 'Dogovor je prihvaćen: ' || public.rsd((m.payload->>'cena')::int) || '. Oglas je rezervisan za kupca.'
        || case when m.payload->>'nacin' = 'posta' then ' Kada prodavac pošalje paket, upisuje broj pošiljke.' else ' Posle primopredaje kupac potvrđuje prijem.' end;
    else
      novo := 'odbijen'; sistem := 'Predlog dogovora je odbijen.';
    end if;
  elsif p_korak = 'povuci' then
    if st <> 'ceka' or m.sender_id <> auth.uid() then raise exception 'Predlog ne može da se povuče' using errcode = 'P0001'; end if;
    novo := 'povucen'; sistem := 'Predlog dogovora je povučen.';
  elsif p_korak = 'poslato' then
    if auth.uid() <> c.seller_id then raise exception 'Broj pošiljke upisuje prodavac' using errcode = '42501'; end if;
    if st not in ('dogovoren', 'poslato') or m.payload->>'nacin' <> 'posta' then raise exception 'Dogovor nije za slanje poštom' using errcode = 'P0001'; end if;
    broj := upper(regexp_replace(coalesce(p_posiljka, ''), '\s', '', 'g'));
    if broj !~ '^[A-Z0-9]{6,30}$' then raise exception 'Upiši broj pošiljke (npr. PE123456789RS)' using errcode = 'P0001'; end if;
    novo := 'poslato'; sistem := 'Prodavac je poslao paket. Broj pošiljke: ' || broj || '. Kada stigne, kupac potvrđuje prijem.';
    update public.listings set reserved_until = greatest(coalesce(reserved_until, now()), now() + interval '14 days') where id = l.id and reserved_for = c.buyer_id;
  elsif p_korak = 'primljeno' then
    if auth.uid() <> c.buyer_id then raise exception 'Prijem potvrđuje kupac' using errcode = '42501'; end if;
    if st not in ('dogovoren', 'poslato') then raise exception 'Dogovor nije u toku' using errcode = 'P0001'; end if;
    novo := 'primljeno'; sistem := 'Kupac je potvrdio prijem. Prodaja je završena, hvala!';
    if l.status in ('active', 'paused', 'expired') then
      update public.listings set status = 'sold', winner_id = c.buyer_id, final_price = (m.payload->>'cena')::int, ended_at = now(),
        reserved_for = null, reserved_until = null where id = l.id;
    end if;
  elsif p_korak = 'otkazi' then
    if st not in ('dogovoren', 'poslato') then raise exception 'Dogovor nije u toku' using errcode = 'P0001'; end if;
    if st = 'poslato' and auth.uid() = c.seller_id then raise exception 'Paket je poslat: otkazati može samo kupac, ili se javi podršci' using errcode = 'P0001'; end if;
    novo := 'otkazan'; sistem := case when auth.uid() = c.seller_id then 'Prodavac je otkazao dogovor.' else 'Kupac je otkazao dogovor.' end;
    update public.listings set reserved_for = null, reserved_until = null where id = l.id and reserved_for = c.buyer_id and status = 'active';
  else
    raise exception 'Nepoznat korak' using errcode = 'P0001';
  end if;

  update public.messages set payload = payload || jsonb_build_object('status', novo)
    || case when broj is not null then jsonb_build_object('posiljka', broj) else '{}'::jsonb end where id = m.id;
  insert into public.messages (conversation_id, sender_id, body, kind) values (c.id, null, sistem, 'system');
  primalac := case when auth.uid() = c.buyer_id then c.seller_id else c.buyer_id end;
  perform public.obavesti(primalac, 'dogovor', l.id, jsonb_build_object('naslov', l.title, 'od', ime, 'korak', novo, 'razgovor', c.id,
    'cena', (m.payload->>'cena')::int, 'posiljka', broj));
end $$;

-- ---------------------------------------------------------------- najniža ponuda i rezervacija u ponudama
create or replace function public.posalji_ponudu(p_listing bigint, p_iznos integer, p_oglasi bigint[] default null, p_poruka text default null)
returns bigint language plpgsql security definer set search_path = '' as $$
declare conv bigint; o record; svi bigint[]; zbir integer; minimum integer; naslovi text; tekst text;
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
  if exists (select 1 from public.listings l where l.id = any (svi) and l.reserved_for is not null and l.reserved_for <> auth.uid() and l.reserved_until > now()) then
    raise exception 'Oglas je rezervisan za drugog kupca' using errcode = 'P0001';
  end if;
  select sum(price)::int, sum(coalesce(min_offer, 0))::int, string_agg(title, ', ' order by id) into zbir, minimum, naslovi from public.listings where id = any (svi);
  if p_iznos >= zbir then raise exception 'Ponuda treba da bude niža od cene (%)', zbir using errcode = 'P0001'; end if;
  if minimum > 0 and p_iznos < minimum then raise exception 'Prodavac ne prima ponude ispod % RSD', minimum using errcode = 'P0001'; end if;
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

-- ---------------------------------------------------------------- „nosim na događaj“
create table public.event_listings (
  id bigint generated always as identity primary key,
  event_id text not null references public.events (id) on delete cascade,
  day date,
  listing_id bigint not null references public.listings (id) on delete cascade,
  seller_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);
create unique index event_listings_jedinstveno on public.event_listings (event_id, coalesce(day, '2000-01-01'::date), listing_id);
alter table public.event_listings enable row level security;
create policy "šta stiže na događaj je javno" on public.event_listings for select using (true);
grant select on public.event_listings to anon, authenticated;

create function public.nosim_na_dogadjaj(p_listing bigint, p_dogadjaj text, p_dan date default null, p_nosim boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
declare l record; e record;
begin
  select * into l from public.listings where id = p_listing;
  if not found or l.seller_id <> auth.uid() then raise exception 'Nije tvoj oglas' using errcode = '42501'; end if;
  if not p_nosim then
    delete from public.event_listings where listing_id = p_listing and event_id = p_dogadjaj and coalesce(day, '2000-01-01') = coalesce(p_dan, '2000-01-01');
    return;
  end if;
  if l.status <> 'active' then raise exception 'Samo aktivan oglas' using errcode = 'P0001'; end if;
  select * into e from public.events where id = p_dogadjaj and status = 'odobren';
  if not found then raise exception 'Događaj ne postoji' using errcode = 'P0002'; end if;
  if coalesce(p_dan, (e.ends_at at time zone 'Europe/Belgrade')::date) < current_date then raise exception 'Događaj je prošao' using errcode = 'P0001'; end if;
  if (select count(*) from public.event_listings where seller_id = auth.uid() and event_id = p_dogadjaj and coalesce(day, '2000-01-01') = coalesce(p_dan, '2000-01-01')) >= 60 then
    raise exception 'Najviše 60 oglasa po događaju' using errcode = 'P0001';
  end if;
  insert into public.event_listings (event_id, day, listing_id, seller_id) values (p_dogadjaj, p_dan, p_listing, auth.uid())
  on conflict (event_id, coalesce(day, '2000-01-01'::date), listing_id) do nothing;
  -- ko nosi robu, dolazi i da prodaje (pratioci dobijaju obaveštenje kao i do sada)
  insert into public.event_sellers (event_id, day, user_id) values (p_dogadjaj, p_dan, auth.uid())
  on conflict (event_id, user_id, coalesce(day, '2000-01-01'::date)) do nothing;
end $$;

-- ---------------------------------------------------------------- fotografija za proveru
-- Fotografija predmeta sa papirićem (korisničko ime i datum); vreme otpremanja beleži server.
create function public.postavi_proveru(p_id bigint, p_put text) returns timestamptz
language plpgsql security definer set search_path = '' as $$
declare l record; staro text;
begin
  select * into l from public.listings where id = p_id for update;
  if not found or l.seller_id <> auth.uid() then raise exception 'Nije tvoj oglas' using errcode = '42501'; end if;
  staro := l.proof_photo;
  if p_put is null then
    update public.listings set proof_photo = null, proof_at = null where id = p_id;
  else
    if p_put not like auth.uid()::text || '/' || p_id || '/provera-%' or not exists (select 1 from storage.objects where bucket_id = 'oglasi' and name = p_put) then
      raise exception 'Fotografija nije pronađena' using errcode = 'P0001';
    end if;
    update public.listings set proof_photo = p_put, proof_at = now() where id = p_id;
  end if;
  return now();
end $$;

-- ---------------------------------------------------------------- na odmoru
create function public.postavi_odmor(p_do date, p_poruka text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if p_do is null or p_do < current_date or p_do > current_date + 90 then raise exception 'Odmor može da traje najviše 90 dana' using errcode = 'P0001'; end if;
  update public.profiles set away_until = p_do, away_from = coalesce(case when away_until >= current_date then away_from end, now()),
    away_note = nullif(left(trim(coalesce(p_poruka, '')), 200), '') where id = auth.uid();
  update public.listings set status = 'paused', paused_at = now() where seller_id = auth.uid() and status = 'active' and not is_auction;
end $$;

create function public.zavrsi_odmor(p_korisnik uuid default null) returns integer
language plpgsql security definer set search_path = '' as $$
declare ko uuid := coalesce(p_korisnik, auth.uid()); n integer;
begin
  if p_korisnik is not null and auth.uid() is not null and p_korisnik <> auth.uid() then raise exception 'Nije dozvoljeno' using errcode = '42501'; end if;
  -- istek se pomera za vreme pauze, da odmor ne „pojede“ trajanje oglasa
  update public.listings set status = 'active', expires_at = expires_at + (now() - coalesce(paused_at, now())), paused_at = null
    where seller_id = ko and status = 'paused';
  get diagnostics n = row_count;
  update public.profiles set away_until = null, away_from = null, away_note = null where id = ko;
  return n;
end $$;

create function public.povratak_sa_odmora() returns void
language plpgsql security definer set search_path = '' as $$
declare r record; n integer;
begin
  for r in select id from public.profiles where away_until < current_date loop
    n := public.zavrsi_odmor(r.id);
    perform public.obavesti(r.id, 'odmor', null, jsonb_build_object('oglasa', n), 'odmor:' || r.id || ':' || current_date);
  end loop;
end $$;

-- Automatski odgovor: jednom po razgovoru za vreme odmora
create or replace function public.posle_poruke() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record; primalac uuid; od text; pr record;
begin
  if new.kind = 'system' then return null; end if;
  select cv.*, l.title into c from public.conversations cv left join public.listings l on l.id = cv.listing_id where cv.id = new.conversation_id;
  primalac := case when new.sender_id = c.buyer_id then c.seller_id else c.buyer_id end;
  select username into od from public.profiles where id = new.sender_id;
  perform public.obavesti(primalac, 'nova_poruka', c.listing_id,
    jsonb_build_object('naslov', c.title, 'od', od, 'razgovor', new.conversation_id, 'isecak', left(new.body, 140), 'razmena', new.kind = 'trade', 'direktno', c.listing_id is null));
  select username, away_until, away_from, away_note into pr from public.profiles where id = primalac;
  if pr.away_until >= current_date and not exists (select 1 from public.messages where conversation_id = new.conversation_id and kind = 'system'
       and payload->>'odmor' = pr.away_from::text) then
    insert into public.messages (conversation_id, sender_id, body, kind, payload) values (new.conversation_id, null,
      '@' || pr.username || ' je na odmoru do ' || to_char(pr.away_until, 'DD.MM.YYYY.') || ' i odgovoriće kada se vrati.'
      || case when pr.away_note is not null then E'\n„' || pr.away_note || '“' else '' end, 'system', jsonb_build_object('odmor', pr.away_from::text));
  end if;
  return null;
end $$;

-- ---------------------------------------------------------------- prava i raspored
revoke execute on function public.rezervisi_oglas(bigint, integer), public.ukini_rezervaciju(bigint), public.predlozi_dogovor(bigint, integer, text, date, text),
  public.dogovor_korak(bigint, text, text), public.nosim_na_dogadjaj(bigint, text, date, boolean), public.postavi_proveru(bigint, text),
  public.postavi_odmor(date, text), public.zavrsi_odmor(uuid) from public, anon;
grant execute on function public.rezervisi_oglas(bigint, integer), public.ukini_rezervaciju(bigint), public.predlozi_dogovor(bigint, integer, text, date, text),
  public.dogovor_korak(bigint, text, text), public.nosim_na_dogadjaj(bigint, text, date, boolean), public.postavi_proveru(bigint, text),
  public.postavi_odmor(date, text), public.zavrsi_odmor(uuid) to authenticated;
revoke execute on function public.istek_rezervacija(), public.povratak_sa_odmora() from public, anon, authenticated;

select cron.schedule('vitrina-rezervacije-odmor', '7 * * * *', $$select public.istek_rezervacija(); select public.povratak_sa_odmora();$$);
