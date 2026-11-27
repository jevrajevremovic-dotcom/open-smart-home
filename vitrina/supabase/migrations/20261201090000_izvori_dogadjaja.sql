-- Geek Srbija: novi izvori za nedeljnu proveru događaja.
--   jsonld    – strane sa schema.org Event podacima (Turistička organizacija Novog Sada)
--   rss-datum – RSS u kom je datum objave datum događaja (Kulturni centar Beograda)
--   rss-tekst – RSS najava; datum se čita iz naslova i teksta (SKCNS, Dom omladine, Dečji kulturni centar)
-- U adresi izvora {godina} i {mesec} (YYYY-MM) menjaju se tekućim i narednim periodima.

alter table public.event_sources drop constraint event_sources_parser_check;
alter table public.event_sources add constraint event_sources_parser_check
  check (parser in ('sajam.rs','sajam.net','jsonld','rss-datum','rss-tekst'));
insert into public.event_sources (id, url, parser, city, venue) values
  ('novi-sad-turizam', 'https://novisad.travel/kalendar-dogadjaja/mesec/{mesec}/', 'jsonld', 'Novi Sad', ''),
  ('skcns', 'https://skcns.org/feed/', 'rss-tekst', 'Novi Sad', 'SKCNS Fabrika'),
  ('kcb', 'https://www.kcb.org.rs/feed/', 'rss-datum', 'Beograd', 'Kulturni centar Beograda'),
  ('dom-omladine', 'https://domomladine.org/feed/', 'rss-tekst', 'Beograd', 'Dom omladine Beograda'),
  ('dkcb', 'https://www.dkcb.rs/feed/', 'rss-tekst', 'Beograd', 'Dečji kulturni centar Beograd');

-- ---------------------------------------------------------------- pomoćne funkcije
-- HTML entiteti i oznake u čist tekst
create function public.html_tekst(t text) returns text
language plpgsql immutable set search_path = '' as $$
declare m text[];
begin
  if t is null then return null; end if;
  t := replace(replace(t, '<![CDATA[', ''), ']]>', '');
  t := regexp_replace(t, '<[^>]+>', ' ', 'g');
  for m in select regexp_matches(t, '&#(\d{2,6});', 'g') loop
    t := replace(t, '&#' || m[1] || ';', chr(m[1]::int));
  end loop;
  t := replace(replace(replace(replace(replace(replace(t, '&amp;', '&'), '&quot;', '"'), '&nbsp;', ' '), '&lt;', '<'), '&gt;', '>'), '&apos;', '''');
  return trim(regexp_replace(t, '\s+', ' ', 'g'));
end $$;

-- Da li naslov liči na kolekcionarstvo, igre i pop kulturu
create function public.kolekcionarski(t text) returns boolean
language sql immutable set search_path = '' as $$
  select x ~ 'kolekcion|antikvit|antikvar|strip|comic|igrač|igrack|igara|igre\M|društven|drustven|lego|figur|vinil|ploč|kaset|numizmat|filatel|retro|gaming|game|gejm|anime|manga|buvlj|hobi|maket|modelar|minijatur|automobilč|autić|tcg|pokemon|cosplay|kosplej|\mcon\M|fantast|sci-fi|knjig|berz[a-z]* (vinila|ploč|kaset|knjig|stripov|novca|marak|kolekcion|antikv)'
     and x !~ 'konkurs|otvoren poziv|audicij|radionic'
  from (select lower(public.latinica(coalesce(t, ''))) as x) a
$$;

-- Vreme iz schema.org podataka; „ponoć“ znači ceo dan (neki sajtovi tada šalju i pogrešnu vremensku zonu)
create function public.jsonld_vreme(t text, sat time) returns timestamptz
language sql stable set search_path = '' as $$
  select case when t is null or t = '' then null
              when t !~ 'T' or t ~ 'T(00:00:00|23:59:59)' then (left(t, 10)::date + sat) at time zone 'Europe/Belgrade'
              else t::timestamptz end
$$;

create function public.vrsta_dogadjaja(t text, podrazumevano text) returns text
language sql immutable set search_path = '' as $$
  select case
    when x ~ 'buvlj' then 'Buvljak' when x ~ 'berz' then 'Berza' when x ~ 'turnir' then 'Turnir'
    when x ~ 'festival|\mcon\M|vikend' then 'Festival' when x ~ 'izložb|izlozb' then 'Izložba'
    when x ~ 'sajam|sajm' then 'Sajam' when x ~ 'razmen' then 'Razmena' else podrazumevano end
  from (select lower(public.latinica(coalesce(t, ''))) as x) a
$$;

-- Upis nađenog događaja kao predloga; vraća 1 ako je nov
create function public.ubaci_predlog_dogadjaja(p_url text, p_naslov text, p_tip text, p_grad text, p_mesto text,
  p_od timestamptz, p_do timestamptz, p_opis text default '') returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  if p_url is null or p_naslov is null or p_od is null or char_length(p_naslov) < 3 then return 0; end if;
  if coalesce(p_do, p_od) < now() then return 0; end if;
  insert into public.events (id, title, kind, city, venue, starts_at, ends_at, description, link, status, source, source_url)
  values ('k' || substr(md5(p_url), 1, 12), left(p_naslov, 120), p_tip, p_grad, left(coalesce(p_mesto, ''), 120), p_od,
          case when p_do is null or p_do <= p_od then p_od + interval '8 hours' else p_do end,
          left(coalesce(p_opis, ''), 600), p_url, 'predlog', 'kalendar', p_url)
  on conflict (source_url) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Datum (i vreme, ako ga ima) iz teksta najave: „13. decembra u 19 časova“, „od 12. do 14. decembra“, „13.12.2026.“
create function public.datum_iz_teksta(t text, OUT od timestamptz, OUT do_ timestamptz)
language plpgsql stable set search_path = '' as $$
declare x text := lower(public.latinica(coalesce(t, ''))); m text[]; d1 date; d2 date; god integer; mes integer;
  stems text[] := array['januar','februar','mart','april','maj','jun','jul','avgust','septemb','oktob','novemb','decemb'];
  danas date := (now() at time zone 'Europe/Belgrade')::date; h1 time := time '10:00'; h2 time := time '18:00';
begin
  m := regexp_match(x, '(\d{1,2})\.?\s*(?:(?:i|-|–|do)\s*(\d{1,2})\.?\s*)?(januar|februar|mart|april|maj|jun|jul|avgust|septemb|oktob|novemb|decemb)[a-z]*\.?\s*(\d{4})?');
  if m is not null then
    mes := array_position(stems, m[3]); god := coalesce(m[4]::int, extract(year from danas)::int);
    begin d1 := make_date(god, mes, m[1]::int); d2 := make_date(god, mes, coalesce(m[2], m[1])::int);
    exception when others then return; end;
  else
    m := regexp_match(x, '\m(\d{1,2})\.(\d{1,2})\.(\d{4})?');
    if m is null or m[2]::int not between 1 and 12 then return; end if;
    god := coalesce(m[3]::int, extract(year from danas)::int);
    begin d1 := make_date(god, m[2]::int, m[1]::int); d2 := d1; exception when others then return; end;
  end if;
  if m[4] is null and d2 < danas - 7 then d1 := d1 + interval '1 year'; d2 := d2 + interval '1 year'; end if; -- „5. januara“ krajem godine
  if d2 < d1 then d2 := d1; end if;
  m := regexp_match(x, '(\d{1,2})(?:[:.](\d{2}))?\s*(?:h|č|cas|sat)?\s*(?:-|–|do)\s*(\d{1,2})(?:[:.](\d{2}))?\s*(?:h|č|cas|sat)');
  if m is not null and m[1]::int < 24 and m[3]::int < 24 then
    h1 := make_time(m[1]::int, coalesce(m[2], '0')::int, 0); h2 := make_time(m[3]::int, coalesce(m[4], '0')::int, 0);
  else
    m := regexp_match(x, '(?:\mu|\mod|pocetak u|početak u)\s*(\d{1,2})(?:[:.](\d{2}))?\s*(?:h\M|č|cas|sat)');
    if m is not null and m[1]::int < 24 then h1 := make_time(m[1]::int, coalesce(m[2], '0')::int, 0); h2 := least(h1 + interval '3 hours', time '23:59'); end if;
  end if;
  od := (d1 + h1) at time zone 'Europe/Belgrade';
  do_ := (d2 + h2) at time zone 'Europe/Belgrade';
end $$;

-- ---------------------------------------------------------------- parseri po vrsti izvora
create function public.obradi_jsonld(p_html text, s public.event_sources) returns integer
language plpgsql security definer set search_path = '' as $$
declare blk text; j jsonb; e jsonb; n integer := 0; naslov text;
begin
  for blk in select x[1] from regexp_matches(p_html, '<script[^>]*application/ld\+json[^>]*>((?:[^<]|<(?!/script>))*)</script>', 'g') x loop
    begin j := blk::jsonb; exception when others then continue; end;
    for e in select v from jsonb_path_query(j, 'lax $.** ? (@."@type" like_regex "Event$")') v loop
      naslov := public.html_tekst(e->>'name');
      continue when not public.kolekcionarski(naslov);
      begin
        n := n + public.ubaci_predlog_dogadjaja(e->>'url', naslov, public.vrsta_dogadjaja(naslov, 'Festival'),
          coalesce(nullif(e#>>'{location,address,addressLocality}', ''), s.city), coalesce(public.html_tekst(e#>>'{location,name}'), s.venue),
          public.jsonld_vreme(e->>'startDate', time '10:00'), public.jsonld_vreme(e->>'endDate', time '18:00'), public.html_tekst(e->>'description'));
      exception when others then continue; -- neispravan datum u jednom događaju ne ruši ostale
      end;
    end loop;
  end loop;
  return n;
end $$;

create function public.obradi_rss(p_xml text, s public.event_sources) returns integer
language plpgsql security definer set search_path = '' as $$
declare it text; naslov text; opis text; link text; v_od timestamptz; v_do timestamptz; n integer := 0;
begin
  for it in select x[1] from regexp_matches(p_xml, '<item>((?:[^<]|<(?!/item>))*)</item>', 'g') x loop
    naslov := public.latinica(public.html_tekst((regexp_match(it, '<title>((?:[^<]|<(?!/title>))*)</title>'))[1]));
    continue when not public.kolekcionarski(naslov);
    link := trim(public.html_tekst((regexp_match(it, '<link>((?:[^<]|<(?!/link>))*)</link>'))[1]));
    opis := public.latinica(public.html_tekst(coalesce((regexp_match(it, '<description>((?:[^<]|<(?!/description>))*)</description>'))[1], '')));
    if s.parser = 'rss-datum' then
      begin v_od := ((regexp_match(it, '<pubDate>([^<]+)</pubDate>'))[1])::timestamptz; exception when others then continue; end;
      v_do := v_od + interval '3 hours';
    else
      select t.od, t.do_ into v_od, v_do from public.datum_iz_teksta(naslov || ' ' || opis) t;
      continue when v_od is null;
    end if;
    n := n + public.ubaci_predlog_dogadjaja(link, naslov, public.vrsta_dogadjaja(naslov, 'Festival'), s.city, s.venue, v_od, v_do, left(opis, 600));
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------- slanje zahteva i obrada (zamenjuju prethodne)
create or replace function public.skupi_dogadjaje_posalji() returns void
language plpgsql security definer set search_path = '' as $$
declare s record; adresa text; godina integer := extract(year from now())::int; i integer;
begin
  for s in select * from public.event_sources where active loop
    for adresa in
      select distinct replace(replace(s.url, '{godina}', g::text), '{mesec}', to_char(date_trunc('month', now()) + make_interval(months => m), 'YYYY-MM'))
      from unnest(case when s.url like '%{godina}%' then array[godina, godina + 1] else array[godina] end) g,
           unnest(case when s.url like '%{mesec}%' then array[0, 1, 2] else array[0] end) m
    loop
      insert into public.event_fetches (request_id, source_id)
      values (net.http_get(adresa, headers := '{"User-Agent":"GeekSrbijaKalendar/1.0 (kolekcionarski dogadjaji; geeksrbija.in.rs)"}'::jsonb, timeout_milliseconds := 30000), s.id);
    end loop;
  end loop;
end $$;

create or replace function public.skupi_dogadjaje_obradi() returns integer
language plpgsql security definer set search_path = '' as $$
declare f record; m text[]; s public.event_sources; naslov text; tekst text; d1 date; d2 date; n integer := 0; href text;
  meseci text[] := array['januar','februar','mart','april','maj','jun','jul','avgust','septembar','oktobar','novembar','decembar'];
begin
  for f in select ef.request_id, ef.source_id, r.status_code, r.content from public.event_fetches ef
           join net._http_response r on r.id = ef.request_id loop
    select * into s from public.event_sources where id = f.source_id;
    if f.status_code = 200 and f.content is not null then
      begin
        if s.parser = 'jsonld' then n := n + public.obradi_jsonld(f.content, s);
        elsif s.parser in ('rss-datum', 'rss-tekst') then n := n + public.obradi_rss(f.content, s);
        elsif s.parser = 'sajam.rs' then
          -- Svaki događaj ima dva linka na istu adresu: naziv i datum
          for href, naslov, tekst in
            select x[1], min(t) filter (where t !~ '\d{4}'), min(t) filter (where t ~ '\d{4}')
            from (select regexp_matches(f.content, '<a[^>]+href="(https://sajam\.rs/[^"]*-20\d\d/[a-z0-9%-]+/)"[^>]*>((?:[^<]|<(?!/a>))*)</a>', 'g') as x) a,
                 lateral (select nullif(public.html_tekst(public.latinica(x[2])), '') as t) b
            group by x[1]
          loop
            continue when naslov is null or tekst is null;
            m := regexp_match(lower(tekst), '(\d{1,2})\.?\s*(?:([a-zčćšžđ]+)\s*(?=[–-]))?(?:[–-]\s*(\d{1,2})\.?\s*)?([a-zčćšžđ]+)\s+(\d{4})');
            continue when m is null or array_position(meseci, m[4]) is null;
            d2 := make_date(m[5]::int, array_position(meseci, m[4]), coalesce(m[3], m[1])::int);
            d1 := make_date(m[5]::int, coalesce(array_position(meseci, m[2]), array_position(meseci, m[4])), m[1]::int);
            naslov := upper(left(lower(naslov), 1)) || substr(lower(naslov), 2);
            continue when not public.kolekcionarski(naslov);
            n := n + public.ubaci_predlog_dogadjaja(href, naslov, 'Sajam', s.city, s.venue,
                   (d1 + time '10:00') at time zone 'Europe/Belgrade', (d2 + time '18:00') at time zone 'Europe/Belgrade');
          end loop;
        elsif s.parser = 'sajam.net' then
          for href, tekst in
            select distinct x[1], public.html_tekst(x[2])
            from (select regexp_matches(f.content, '<a[^>]+href="(https://sajam\.net/sr/dogadjaj/[^"]+)"[^>]*>((?:[^<]|<(?!/a>))*)</a>', 'g') as x) a
          loop
            m := regexp_match(tekst, '^(\d\d)\.(\d\d)\.(\d{4})\.?\s*(?:[–-]\s*(\d\d)\.(\d\d)\.(\d{4})\.?)?\s*(?:U toku|Uskoro|Završeno)?\s*(.+?)\s*→$');
            continue when m is null or not public.kolekcionarski(m[7]);
            d1 := make_date(m[3]::int, m[2]::int, m[1]::int);
            d2 := coalesce(make_date(m[6]::int, m[5]::int, m[4]::int), d1);
            n := n + public.ubaci_predlog_dogadjaja(href, m[7], 'Sajam', s.city, s.venue,
                   (d1 + time '10:00') at time zone 'Europe/Belgrade', (d2 + time '18:00') at time zone 'Europe/Belgrade');
          end loop;
        end if;
      exception when others then
        raise warning 'Izvor % nije obrađen: %', s.id, sqlerrm; -- jedan pokvaren izvor ne zaustavlja ostale
      end;
    end if;
    delete from public.event_fetches where request_id = f.request_id;
  end loop;
  delete from public.event_fetches where created_at < now() - interval '1 day';
  return n;
end $$;

revoke execute on function public.ubaci_predlog_dogadjaja(text, text, text, text, text, timestamptz, timestamptz, text),
  public.obradi_jsonld(text, public.event_sources), public.obradi_rss(text, public.event_sources),
  public.skupi_dogadjaje_posalji(), public.skupi_dogadjaje_obradi() from public, anon, authenticated;
