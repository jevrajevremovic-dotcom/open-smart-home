-- Geek Srbija: pre puštanja korisnika.
-- 1) Brisanje sopstvenog naloga (pravo na brisanje podataka)
-- 2) Moderatori dobijaju obaveštenje kada stigne prijava (najviše jedno na sat)
-- 3) Beleženje grešaka iz pregledača, da znamo kad nekome nešto pukne

-- ---------------------------------------------------------------- 1) brisanje naloga
-- Brisanjem iz auth.users nestaje profil i sve što je vezano za njega (oglasi, poruke, kolekcija…);
-- predmeti iz kataloga, serijali i događaji koje je predložio ostaju, bez autora.
-- Fotografije oglasa briše pregledač pre ovog poziva (Storage ne dozvoljava brisanje iz SQL-a).
create function public.obrisi_nalog(p_potvrda text) returns void
language plpgsql security definer set search_path = '' as $$
declare ime text;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  select username into ime from public.profiles where id = auth.uid();
  if ime is null or p_potvrda is distinct from ime then
    raise exception 'Za potvrdu upiši svoje korisničko ime' using errcode = 'P0001';
  end if;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
  values (null, 'nalog_obrisan', 'user', auth.uid()::text, 'Korisnik je sam obrisao nalog @' || ime);
  delete from auth.users where id = auth.uid();
end $$;
revoke execute on function public.obrisi_nalog(text) from public, anon;
grant execute on function public.obrisi_nalog(text) to authenticated;

-- ---------------------------------------------------------------- 2) obaveštenje moderatorima
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in (
  'nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje',
  'pojeftinilo','ponuda','dogadjaj','podsetnik','proba','prijava'));

create function public.obavesti_moderatore() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m record; otvorenih integer;
begin
  select count(*) into otvorenih from public.reports where status = 'open';
  for m in select id from public.profiles where role in ('moderator','admin') and id is distinct from new.reporter_id loop
    perform public.obavesti(m.id, 'prijava', new.listing_id,
      jsonb_build_object('razlog', new.reason, 'detalji', left(new.details, 140), 'otvorenih', otvorenih,
                         'automatski', new.reporter_id is null),
      'prijava-' || to_char(now(), 'YYYYMMDDHH24'));
  end loop;
  return null;
end $$;
revoke execute on function public.obavesti_moderatore() from public, anon, authenticated;
create trigger obavesti_moderatore after insert on public.reports for each row execute function public.obavesti_moderatore();

-- ---------------------------------------------------------------- 3) greške iz pregledača
create table public.client_errors (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles (id) on delete set null,
  message text not null,
  source text,
  url text,
  user_agent text,
  version text,
  created_at timestamptz not null default now()
);
alter table public.client_errors enable row level security;
create policy "moderatori vide greške" on public.client_errors for select to authenticated using (public.je_moderator());
revoke insert, update, delete on public.client_errors from anon, authenticated;

-- Upis ide samo kroz ovu funkciju: skraćuje tekst i ograničava broj upisa (zaštita od zatrpavanja)
create function public.zapisi_gresku(p_poruka text, p_izvor text, p_url text, p_ua text, p_verzija text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.client_errors where created_at > now() - interval '1 hour') >= 300 then return; end if;
  if auth.uid() is not null and (select count(*) from public.client_errors where user_id = auth.uid() and created_at > now() - interval '1 hour') >= 20 then return; end if;
  -- ista greška sa iste strane u poslednjih 10 minuta se ne upisuje ponovo
  if exists (select 1 from public.client_errors where message = left(p_poruka, 500) and url is not distinct from left(p_url, 300)
             and created_at > now() - interval '10 minutes') then return; end if;
  insert into public.client_errors (user_id, message, source, url, user_agent, version)
  values (auth.uid(), left(coalesce(p_poruka, ''), 500), left(p_izvor, 2000), left(p_url, 300), left(p_ua, 300), left(p_verzija, 40));
end $$;
revoke execute on function public.zapisi_gresku(text, text, text, text, text) from public;
grant execute on function public.zapisi_gresku(text, text, text, text, text) to anon, authenticated;

-- Greške starije od 30 dana se brišu
select cron.schedule('vitrina-greske-ciscenje', '30 4 * * *', $$delete from public.client_errors where created_at < now() - interval '30 days'$$);

-- ---------------------------------------------------------------- 4) mala slika za kartice
-- Kartice oglasa učitavaju malu verziju prve fotografije (400 px) umesto pune (do 1000 px)
alter table public.listings add column thumb text
  check (thumb is null or (char_length(thumb) <= 300 and split_part(thumb, '/', 1) = seller_id::text));

-- ---------------------------------------------------------------- 5) opisi događaja bez HTML-a
-- Uvezeni događaji (RSS) su ponekad imali HTML oznake i „&hellip;“ u opisu; čisti se pri svakom upisu.
create function public.cist_tekst(t text) returns text
language sql immutable set search_path = '' as $$
  select btrim(regexp_replace(
    replace(replace(replace(replace(replace(replace(replace(replace(replace(
      regexp_replace(replace(coalesce(t, ''), '\n', E'\n'), '<(br|/p|/li)[^>]*>', E'\n', 'gi'),
    '&hellip;', '…'), '&nbsp;', ' '), '&quot;', '"'), '&#8217;', '’'), '&#8220;', '“'), '&#8221;', '”'), '&#8211;', '–'), '&#039;', ''''), '&amp;', '&'),
    '<[^>]+>', '', 'g'), E' \n\r\t')
$$;
create function public.ocisti_opis_dogadjaja() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.description := left(public.cist_tekst(new.description), 2000);
  return new;
end $$;
create trigger ocisti_opis before insert or update of description on public.events for each row execute function public.ocisti_opis_dogadjaja();
update public.events set description = description where description ~ '<[a-zA-Z/]|&[a-z#0-9]+;|\\n';

-- ---------------------------------------------------------------- 6) dozvole za nove kolone oglasa
-- Izmena oglasa je dozvoljena samo za navedene kolone; otisci fotografija i mala slika se upisuju
-- odmah posle otpremanja fotografija, pa i za njih treba dozvola (bez nje objava sa slikama pada).
grant update (photo_hashes, thumb) on public.listings to authenticated;
