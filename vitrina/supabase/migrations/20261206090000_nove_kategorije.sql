-- Geek Srbija: 8 novih kategorija (video igre, manga i anime, sličice i albumi, modeli i autići,
-- minijature i wargaming, igračke, filmovi i serije, marke i razglednice). Jedna funkcija za sve provere.
create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k in ('drustvene','kartice','figure','stripovi','retro','vinil','numizmatika','lego',
               'videoigre','manga','slicice','modeli','minijature','igracke','film','marke')
$$;

alter table public.listings drop constraint listings_category_check;
alter table public.listings add constraint listings_category_check check (public.je_kategorija(category));
alter table public.collection_items drop constraint collection_items_category_check;
alter table public.collection_items add constraint collection_items_category_check check (public.je_kategorija(category));
