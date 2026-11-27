-- Vitrina: događaji koje predlažu korisnici (uz odobrenje), događaji koji se ponavljaju, prodavci koji dolaze,
-- podsetnik dan ranije i nedeljna provera javnih kalendara sajmova (predlozi idu moderatoru na odobrenje).

-- ---------------------------------------------------------------- događaji: status, ponavljanje, izvor
alter table public.events
  alter column id set default ('e' || substr(md5(random()::text || clock_timestamp()::text), 1, 12)),
  add column status text not null default 'odobren' check (status in ('predlog','odobren','odbijen')),
  add column created_by uuid references public.profiles (id) on delete set null,
  add column organizer text check (organizer is null or char_length(organizer) <= 120),
  add column link text check (link is null or (link ~ '^https?://' and char_length(link) <= 500)),
  -- {"tip":"nedeljno"} ili {"tip":"mesecno","nedelja":1..4 ili -1 (poslednja)}, uz "do":"YYYY-MM-DD"
  add column recurrence jsonb check (recurrence is null or (recurrence->>'tip' in ('nedeljno','mesecno'))),
  add column source text not null default 'tim' check (source in ('tim','korisnik','kalendar')),
  add column source_url text unique,
  add column review_note text,
  add column created_at timestamptz not null default now();
alter table public.events add constraint events_title_len check (char_length(title) between 3 and 120);
alter table public.events add constraint events_desc_len check (char_length(description) <= 2000);

drop policy "događaji su javni" on public.events;
create policy "odobreni događaji su javni" on public.events for select
  using (status = 'odobren' or created_by = auth.uid() or public.je_moderator());
revoke insert, update, delete on public.events from anon, authenticated;

alter table public.moderation_log drop constraint moderation_log_target_type_check;
alter table public.moderation_log add constraint moderation_log_target_type_check check (target_type in ('listing','user','report','term','event'));

-- Predlog događaja: obični korisnik → čeka odobrenje; moderator → odmah objavljen. Vraća id.
create function public.predlozi_dogadjaj(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare novi text; mod boolean := public.je_moderator(); pocetak timestamptz; kraj timestamptz;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  if not mod and (select count(*) from public.events where created_by = auth.uid() and status = 'predlog') >= 5 then
    raise exception 'Već imaš 5 predloga koji čekaju odobrenje' using errcode = 'P0001';
  end if;
  pocetak := (p->>'pocetak')::timestamptz; kraj := (p->>'kraj')::timestamptz;
  if pocetak is null or kraj is null or kraj <= pocetak then raise exception 'Proveri datum i vreme' using errcode = 'P0001'; end if;
  if kraj < now() then raise exception 'Događaj je već prošao' using errcode = 'P0001'; end if;
  insert into public.events (title, kind, city, venue, starts_at, ends_at, description, organizer, link, recurrence, status, source, created_by)
  values (trim(p->>'naziv'), coalesce(nullif(p->>'tip', ''), 'Sajam'), p->>'grad', coalesce(p->>'mesto', ''), pocetak, kraj,
          coalesce(p->>'opis', ''), nullif(trim(p->>'organizator'), ''), nullif(trim(p->>'link'), ''),
          case when p->'ponavljanje' is null or jsonb_typeof(p->'ponavljanje') = 'null' then null else p->'ponavljanje' end,
          case when mod then 'odobren' else 'predlog' end, case when mod then 'tim' else 'korisnik' end, auth.uid())
  returning id into novi;
  return novi;
end $$;
revoke execute on function public.predlozi_dogadjaj(jsonb) from public, anon;
grant execute on function public.predlozi_dogadjaj(jsonb) to authenticated;

-- Moderator: odobri, odbij ili obriši; uz odobravanje može i da ispravi polja
create function public.mod_dogadjaj(p_id text, p_akcija text, p_polja jsonb default null, p_razlog text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_polja is not null then
    update public.events set
      title = coalesce(nullif(trim(p_polja->>'naziv'), ''), title), kind = coalesce(nullif(p_polja->>'tip', ''), kind),
      city = coalesce(nullif(p_polja->>'grad', ''), city), venue = coalesce(p_polja->>'mesto', venue),
      starts_at = coalesce((p_polja->>'pocetak')::timestamptz, starts_at), ends_at = coalesce((p_polja->>'kraj')::timestamptz, ends_at),
      description = coalesce(p_polja->>'opis', description), organizer = coalesce(nullif(trim(p_polja->>'organizator'), ''), organizer),
      link = coalesce(nullif(trim(p_polja->>'link'), ''), link),
      recurrence = case when p_polja ? 'ponavljanje' then nullif(p_polja->'ponavljanje', 'null'::jsonb) else recurrence end
    where id = p_id;
  end if;
  if p_akcija = 'odobri' then update public.events set status = 'odobren', review_note = null where id = p_id;
  elsif p_akcija = 'odbij' then update public.events set status = 'odbijen', review_note = p_razlog where id = p_id;
  elsif p_akcija = 'obrisi' then delete from public.events where id = p_id;
  elsif p_akcija <> 'izmeni' then raise exception 'Nepoznata radnja' using errcode = 'P0001';
  end if;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), 'dogadjaj_' || p_akcija, 'event', p_id, p_razlog);
end $$;
revoke execute on function public.mod_dogadjaj(text, text, jsonb, text) from public, anon;
grant execute on function public.mod_dogadjaj(text, text, jsonb, text) to authenticated;

-- ---------------------------------------------------------------- dolasci po terminu (za događaje koji se ponavljaju)
alter table public.event_attendees add column day date;
alter table public.event_attendees drop constraint event_attendees_pkey;
create unique index event_attendees_jedinstveno on public.event_attendees (event_id, user_id, coalesce(day, date '2000-01-01'));

drop function public.broj_dolazaka();
create function public.broj_dolazaka() returns table (event_id text, day date, going integer)
language sql stable security definer set search_path = '' as $$
  select e.id, null::date, e.base_going + (select count(*) from public.event_attendees a where a.event_id = e.id and a.day is null)::int
  from public.events e where e.status = 'odobren'
  union all
  select a.event_id, a.day, count(*)::int from public.event_attendees a join public.events e on e.id = a.event_id
  where a.day is not null and e.status = 'odobren' group by a.event_id, a.day
$$;
grant execute on function public.broj_dolazaka() to anon, authenticated;

-- ---------------------------------------------------------------- prodavci koji dolaze (javno)
create table public.event_sellers (
  event_id text not null references public.events (id) on delete cascade,
  day date,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  note text not null default '' check (char_length(note) <= 140),
  created_at timestamptz not null default now()
);
create unique index event_sellers_jedinstveno on public.event_sellers (event_id, user_id, coalesce(day, date '2000-01-01'));
alter table public.event_sellers enable row level security;
create policy "ko prodaje je javno" on public.event_sellers for select using (true);
create policy "prijavljujem sebe" on public.event_sellers for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from public.events e where e.id = event_id and e.status = 'odobren'));
create policy "menjam svoje" on public.event_sellers for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "odjavljujem sebe" on public.event_sellers for delete to authenticated using (user_id = auth.uid());
create trigger blokada before insert on public.event_sellers for each row execute function public.proveri_blokadu();

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check
  check (kind in ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik'));

-- Prodavac javi da dolazi → obavesti one koji ga prate
create function public.obavesti_o_prodavcu_na_dogadjaju() returns trigger
language plpgsql security definer set search_path = '' as $$
declare e record; ime text; f record;
begin
  select title, city, starts_at into e from public.events where id = new.event_id;
  select username into ime from public.profiles where id = new.user_id;
  for f in select follower_id from public.follows where seller_id = new.user_id loop
    perform public.obavesti(f.follower_id, 'dogadjaj', null,
      jsonb_build_object('naslov', e.title, 'prodavac', ime, 'grad', e.city, 'dogadjaj', new.event_id, 'dan', coalesce(new.day::text, e.starts_at::date::text), 'napomena', new.note),
      'dogadjaj:' || new.event_id || ':' || coalesce(new.day::text, '') || ':' || new.user_id);
  end loop;
  return null;
end $$;
create trigger obavesti_o_prodavcu after insert on public.event_sellers for each row execute function public.obavesti_o_prodavcu_na_dogadjaju();

-- Dan ranije: podsetnik onima koji idu i prodavcima koji dolaze
create function public.podseti_na_dogadjaje() returns void
language plpgsql security definer set search_path = '' as $$
declare r record; sutra date := ((now() at time zone 'Europe/Belgrade') + interval '1 day')::date;
begin
  for r in
    select distinct x.user_id, e.id, e.title, e.city, e.venue, coalesce(x.day, (e.starts_at at time zone 'Europe/Belgrade')::date) as dan, e.starts_at
    from (select event_id, day, user_id from public.event_attendees union select event_id, day, user_id from public.event_sellers) x
    join public.events e on e.id = x.event_id and e.status = 'odobren'
    where coalesce(x.day, (e.starts_at at time zone 'Europe/Belgrade')::date) = sutra
  loop
    perform public.obavesti(r.user_id, 'podsetnik', null,
      jsonb_build_object('naslov', r.title, 'grad', r.city, 'mesto', r.venue, 'dogadjaj', r.id, 'dan', r.dan::text,
                         'vreme', to_char(r.starts_at at time zone 'Europe/Belgrade', 'HH24:MI')),
      'podsetnik:' || r.id || ':' || r.dan);
  end loop;
end $$;
select cron.schedule('vitrina-podsetnik', '0 8 * * *', $$select public.podseti_na_dogadjaje();$$);

-- ---------------------------------------------------------------- nedeljna provera javnih kalendara sajmova
create function public.latinica(t text) returns text
language sql immutable set search_path = '' as $$
  select translate(replace(replace(replace(replace(replace(replace(t, 'Љ', 'Lj'), 'Њ', 'Nj'), 'Џ', 'Dž'), 'љ', 'lj'), 'њ', 'nj'), 'џ', 'dž'),
    'АБВГДЂЕЖЗИЈКЛМНОПРСТЋУФХЦЧШабвгдђежзијклмнопрстћуфхцчш',
    'ABVGDĐEŽZIJKLMNOPRSTĆUFHCČŠabvgdđežzijklmnoprstćufhcčš')
$$;

create table public.event_sources (
  id text primary key,
  url text not null,              -- {godina} se menja tekućom i sledećom godinom
  parser text not null check (parser in ('sajam.rs','sajam.net')),
  city text not null,
  venue text not null,
  active boolean not null default true
);
alter table public.event_sources enable row level security;
create policy "moderatori vide izvore" on public.event_sources for select to authenticated using (public.je_moderator());
insert into public.event_sources values
  ('beogradski-sajam', 'https://sajam.rs/kalendar-{godina}/', 'sajam.rs', 'Beograd', 'Beogradski sajam', true),
  ('novosadski-sajam', 'https://sajam.net/sr/posetioci/najave', 'sajam.net', 'Novi Sad', 'Novosadski sajam', true);

create table public.event_fetches (
  request_id bigint primary key,
  source_id text not null references public.event_sources (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.event_fetches enable row level security;

create function public.skupi_dogadjaje_posalji() returns void
language plpgsql security definer set search_path = '' as $$
declare s record; g integer; godina integer := extract(year from now())::int;
begin
  for s in select * from public.event_sources where active loop
    for g in select unnest(case when s.url like '%{godina}%' then array[godina, godina + 1] else array[godina] end) loop
      insert into public.event_fetches (request_id, source_id)
      values (net.http_get(replace(s.url, '{godina}', g::text), headers := '{"User-Agent":"VitrinaKalendar/1.0 (kolekcionarski dogadjaji; geeksrbija.in.rs)"}'::jsonb, timeout_milliseconds := 20000), s.id);
    end loop;
  end loop;
end $$;

-- Iz HTML-a izvlači naziv, datume i link; zadržava samo ono što liči na kolekcionarstvo, igre i pop kulturu
create function public.skupi_dogadjaje_obradi() returns integer
language plpgsql security definer set search_path = '' as $$
declare f record; m text[]; s record; naslov text; tekst text; d1 date; d2 date; n integer := 0; href text;
  meseci text[] := array['januar','februar','mart','april','maj','jun','jul','avgust','septembar','oktobar','novembar','decembar'];
  kljucne text := 'kolekcion|antikvit|strip|comic|igrač|igrack|igara|igre\M|društven|drustven|lego|figur|vinil|ploč|numizmat|filatel|retro|gaming|game|gejm|anime|manga|buvlj|berz|hobi|maket|modelar|tcg|pokemon|cosplay|\mcon\M|fantast|sci-fi|knjig';
begin
  for f in select ef.request_id, ef.source_id, r.status_code, r.content from public.event_fetches ef
           join net._http_response r on r.id = ef.request_id loop
    select * into s from public.event_sources where id = f.source_id;
    if f.status_code = 200 and f.content is not null then
      if s.parser = 'sajam.rs' then
        -- Svaki događaj ima dva linka na istu adresu: naziv i datum
        for href, naslov, tekst in
          select x[1], min(t) filter (where t !~ '\d{4}'), min(t) filter (where t ~ '\d{4}')
          from (select regexp_matches(f.content, '<a[^>]+href="(https://sajam\.rs/[^"]*-20\d\d/[a-z0-9%-]+/)"[^>]*>((?:[^<]|<(?!/a>))*)</a>', 'g') as x) a,
               lateral (select nullif(trim(regexp_replace(regexp_replace(public.latinica(x[2]), '<[^>]+>', ' ', 'g'), '\s+', ' ', 'g')), '') as t) b
          group by x[1]
        loop
          continue when naslov is null or tekst is null;
          m := regexp_match(lower(replace(tekst, '&#8211;', '–')), '(\d{1,2})\.?\s*(?:([a-zčćšžđ]+)\s*(?=[–-]))?(?:[–-]\s*(\d{1,2})\.?\s*)?([a-zčćšžđ]+)\s+(\d{4})');
          continue when m is null or array_position(meseci, m[4]) is null;
          d2 := make_date(m[5]::int, array_position(meseci, m[4]), coalesce(m[3], m[1])::int);
          d1 := make_date(m[5]::int, coalesce(array_position(meseci, m[2]), array_position(meseci, m[4])), m[1]::int);
          naslov := upper(left(lower(naslov), 1)) || substr(lower(naslov), 2);
          continue when lower(naslov) !~ kljucne or d2 < current_date;
          insert into public.events (id, title, kind, city, venue, starts_at, ends_at, description, link, status, source, source_url)
          values ('k' || substr(md5(href), 1, 12), left(naslov, 120), 'Sajam', s.city, s.venue,
                  (d1 + time '10:00') at time zone 'Europe/Belgrade', (d2 + time '18:00') at time zone 'Europe/Belgrade',
                  '', href, 'predlog', 'kalendar', href)
          on conflict (source_url) do nothing;
          if found then n := n + 1; end if;
        end loop;
      elsif s.parser = 'sajam.net' then
        for href, tekst in
          select distinct x[1], trim(regexp_replace(regexp_replace(x[2], '<[^>]+>', ' ', 'g'), '\s+', ' ', 'g'))
          from (select regexp_matches(f.content, '<a[^>]+href="(https://sajam\.net/sr/dogadjaj/[^"]+)"[^>]*>((?:[^<]|<(?!/a>))*)</a>', 'g') as x) a
        loop
          m := regexp_match(tekst, '^(\d\d)\.(\d\d)\.(\d{4})\.?\s*(?:[–-]\s*(\d\d)\.(\d\d)\.(\d{4})\.?)?\s*(?:U toku|Uskoro|Završeno)?\s*(.+?)\s*→$');
          continue when m is null;
          d1 := make_date(m[3]::int, m[2]::int, m[1]::int);
          d2 := coalesce(make_date(m[6]::int, m[5]::int, m[4]::int), d1);
          naslov := m[7];
          continue when lower(naslov) !~ kljucne or d2 < current_date;
          insert into public.events (id, title, kind, city, venue, starts_at, ends_at, description, link, status, source, source_url)
          values ('k' || substr(md5(href), 1, 12), left(naslov, 120), 'Sajam', s.city, s.venue,
                  (d1 + time '10:00') at time zone 'Europe/Belgrade', (d2 + time '18:00') at time zone 'Europe/Belgrade',
                  '', href, 'predlog', 'kalendar', href)
          on conflict (source_url) do nothing;
          if found then n := n + 1; end if;
        end loop;
      end if;
    end if;
    delete from public.event_fetches where request_id = f.request_id;
  end loop;
  delete from public.event_fetches where created_at < now() - interval '1 day'; -- zahtevi bez odgovora
  return n;
end $$;
-- Ponedeljkom ujutru: prvo zahtevi, deset minuta kasnije obrada odgovora
select cron.schedule('vitrina-kalendari-posalji', '0 5 * * 1', $$select public.skupi_dogadjaje_posalji();$$);
select cron.schedule('vitrina-kalendari-obradi', '10 5 * * 1', $$select public.skupi_dogadjaje_obradi();$$);

-- Moderator može da pokrene proveru odmah (iz administracije)
create function public.mod_proveri_kalendare() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  perform public.skupi_dogadjaje_posalji();
end $$;
create function public.mod_obradi_kalendare() returns integer
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  return public.skupi_dogadjaje_obradi();
end $$;
revoke execute on function public.skupi_dogadjaje_posalji(), public.skupi_dogadjaje_obradi(), public.podseti_na_dogadjaje() from public, anon, authenticated;
revoke execute on function public.mod_proveri_kalendare(), public.mod_obradi_kalendare() from public, anon;
grant execute on function public.mod_proveri_kalendare(), public.mod_obradi_kalendare() to authenticated;
