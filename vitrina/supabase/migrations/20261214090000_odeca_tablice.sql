-- Geek Srbija: nove kategorije „Odeća“ (odeca) i „Stare tablice“ (tablice)
create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k in ('drustvene','kartice','figure','stripovi','videoigre','muzika','numizmatika','lego',
               'slicice','modeli','minijature','igracke','film','odeca','tablice')
$$;
