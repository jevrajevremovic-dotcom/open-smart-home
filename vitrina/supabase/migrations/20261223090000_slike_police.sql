-- Geek Srbija: slika predmeta na polici (pronađena automatski ili otpremljena) i izvor slike.
-- photo_source 'nema' znači da je pretraga već rađena i nije našla sliku (da se ne ponavlja).
alter table public.collection_items
  add column photo text check (photo is null or (char_length(photo) <= 600 and photo ~ '^https?://')),
  add column photo_source text check (photo_source is null or char_length(photo_source) <= 30);

drop function public.javna_polica(uuid);
create function public.javna_polica(p_user uuid)
returns table (id text, name text, category text, condition text, photo text, photo_source text)
language sql stable security definer set search_path = '' as $$
  select id, name, category, condition, photo, photo_source from public.collection_items where user_id = p_user and public order by created_at
$$;
grant execute on function public.javna_polica(uuid) to anon, authenticated;
