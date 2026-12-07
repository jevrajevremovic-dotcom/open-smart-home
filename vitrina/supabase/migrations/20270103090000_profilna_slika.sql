-- Geek Srbija: profilna slika korisnika. Fajl je u bucketu „oglasi“, u korisnikovoj fascikli: <id>/avatar/<vreme>.jpg
alter table public.profiles add column avatar text
  check (avatar is null or (avatar ~ '^[0-9a-f-]{36}/avatar/[0-9]{10,16}\.jpg$' and split_part(avatar, '/', 1) = id::text));
grant select (avatar) on public.profiles to anon, authenticated;
grant update (avatar) on public.profiles to authenticated;
