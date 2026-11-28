-- Geek Srbija: spajanje sličnih kategorija (17 → 13).
--   retro            → videoigre  („Video igre i konzole“)
--   vinil, cd        → muzika     („Muzika: ploče, CD, kasete“)
--   manga            → stripovi   („Stripovi i manga“)
--   marke            → numizmatika („Novac, marke i razglednice“)

-- Prvo nova lista (postojeći redovi se ne proveravaju ponovo), pa prebacivanje podataka
create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k in ('drustvene','kartice','figure','stripovi','videoigre','muzika','numizmatika','lego',
               'slicice','modeli','minijature','igracke','film')
$$;

create function pg_temp.nova_kategorija(k text) returns text language sql immutable as $$
  select case k when 'retro' then 'videoigre' when 'vinil' then 'muzika' when 'cd' then 'muzika'
                when 'manga' then 'stripovi' when 'marke' then 'numizmatika' else k end
$$;

update public.listings         set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
update public.collection_items set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
update public.catalog_items    set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
update public.series           set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
update public.saved_searches   set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
update public.products         set category = pg_temp.nova_kategorija(category) where category in ('retro','vinil','cd','manga','marke');
