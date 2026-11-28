-- Geek Srbija: nova kategorija „CD i audio kasete“ (id: cd). „Vinil ploče“ se u aplikaciji zovu „Gramofonske ploče“ (id ostaje vinil).
create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k in ('drustvene','kartice','figure','stripovi','retro','vinil','cd','numizmatika','lego',
               'videoigre','manga','slicice','modeli','minijature','igracke','film','marke')
$$;
