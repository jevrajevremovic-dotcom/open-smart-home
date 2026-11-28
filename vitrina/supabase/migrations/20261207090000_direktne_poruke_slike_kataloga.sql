-- Geek Srbija: direktne poruke između kolekcionara (bez oglasa, npr. za razmenu duplikata) i slika predmeta u katalogu.

-- ---------------------------------------------------------------- direktni razgovori
-- Razgovor bez oglasa: listing_id je prazan, buyer_id je onaj ko je započeo, seller_id sagovornik
alter table public.conversations alter column listing_id drop not null;
create unique index razgovor_par on public.conversations (least(buyer_id, seller_id), greatest(buyer_id, seller_id)) where listing_id is null;

create function public.razgovor_sa_korisnikom(p_user uuid) returns bigint
language plpgsql security definer set search_path = '' as $$
declare r bigint;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if p_user is null or p_user = auth.uid() then raise exception 'Ne možeš da pišeš sebi' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'Korisnik ne postoji' using errcode = 'P0002'; end if;
  if public.blokirao(p_user, auth.uid()) then raise exception 'Ovaj korisnik ne prima poruke od tebe' using errcode = '42501'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  select id into r from public.conversations
   where listing_id is null and least(buyer_id, seller_id) = least(auth.uid(), p_user) and greatest(buyer_id, seller_id) = greatest(auth.uid(), p_user);
  if r is null then
    insert into public.conversations (listing_id, buyer_id, seller_id) values (null, auth.uid(), p_user)
    on conflict do nothing returning id into r;
    if r is null then
      select id into r from public.conversations
       where listing_id is null and least(buyer_id, seller_id) = least(auth.uid(), p_user) and greatest(buyer_id, seller_id) = greatest(auth.uid(), p_user);
    end if;
  end if;
  return r;
end $$;
revoke execute on function public.razgovor_sa_korisnikom(uuid) from public, anon;
grant execute on function public.razgovor_sa_korisnikom(uuid) to authenticated;

-- Obaveštenje o novoj poruci radi i za razgovore bez oglasa
create or replace function public.posle_poruke() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record; primalac uuid; od text;
begin
  if new.kind = 'system' then return null; end if;
  select cv.*, l.title into c from public.conversations cv left join public.listings l on l.id = cv.listing_id where cv.id = new.conversation_id;
  primalac := case when new.sender_id = c.buyer_id then c.seller_id else c.buyer_id end;
  select username into od from public.profiles where id = new.sender_id;
  perform public.obavesti(primalac, 'nova_poruka', c.listing_id,
    jsonb_build_object('naslov', c.title, 'od', od, 'razgovor', new.conversation_id, 'isecak', left(new.body, 140), 'razmena', new.kind = 'trade', 'direktno', c.listing_id is null));
  return null;
end $$;

-- ---------------------------------------------------------------- slika predmeta u katalogu
alter table public.catalog_items add column photo text check (photo is null or (char_length(photo) <= 300 and photo ~ '^[0-9a-f-]{36}/katalog/[a-z0-9._-]+$'));

create or replace function public.predlozi_predmet(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare novi text; mod boolean := public.je_moderator(); slika text := nullif(p->>'slika', '');
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  if not mod and (select count(*) from public.catalog_items where created_by = auth.uid() and status = 'predlog') >= 10 then
    raise exception 'Već imaš 10 predloga koji čekaju odobrenje' using errcode = 'P0001';
  end if;
  -- Slika mora biti iz fascikle korisnika koji predlaže
  if slika is not null and split_part(slika, '/', 1) <> auth.uid()::text then raise exception 'Neispravna slika' using errcode = '42501'; end if;
  insert into public.catalog_items (name, category, brand, year, number, description, photo, status, created_by)
  values (trim(p->>'naziv'), p->>'kat', nullif(trim(p->>'brend'), ''), nullif(p->>'godina', '')::smallint, nullif(trim(p->>'broj'), ''),
          coalesce(trim(p->>'opis'), ''), slika, case when mod then 'odobren' else 'predlog' end, auth.uid())
  returning id into novi;
  return novi;
end $$;

-- Moderator može da zameni ili ukloni sliku pri izmeni (polje „slika“: putanja ili prazno)
create or replace function public.mod_katalog_slika(p_id text, p_slika text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  update public.catalog_items set photo = nullif(p_slika, '') where id = p_id;
end $$;
revoke execute on function public.mod_katalog_slika(text, text) from public, anon;
grant execute on function public.mod_katalog_slika(text, text) to authenticated;
