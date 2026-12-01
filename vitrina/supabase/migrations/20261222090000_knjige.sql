-- Geek Srbija: nova kategorija „Knjige“ (knjige) i njene vrste
create or replace function public.je_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select k in ('drustvene','kartice','figure','stripovi','videoigre','muzika','numizmatika','lego',
               'slicice','modeli','minijature','igracke','film','odeca','tablice','knjige')
$$;

create or replace function public.je_podkategorija(k text, p text) returns boolean
language sql immutable set search_path = '' as $$
  select p is null or (k, p) in (values
    ('stripovi','manga'), ('stripovi','bonelli'), ('stripovi','americki'), ('stripovi','evropski'), ('stripovi','ostalo'),
    ('drustvene','strateske'), ('drustvene','porodicne'), ('drustvene','kooperativne'), ('drustvene','party'), ('drustvene','ostalo'),
    ('kartice','pokemon'), ('kartice','magic'), ('kartice','yugioh'), ('kartice','sportske'), ('kartice','ostalo'),
    ('figure','funko'), ('figure','akcione'), ('figure','anime'), ('figure','statue'), ('figure','ostalo'),
    ('videoigre','konzole'), ('videoigre','playstation'), ('videoigre','nintendo'), ('videoigre','xbox'), ('videoigre','pc'), ('videoigre','retro'), ('videoigre','oprema'),
    ('muzika','ploce'), ('muzika','cd'), ('muzika','kasete'), ('muzika','ostalo'),
    ('numizmatika','kovanice'), ('numizmatika','novcanice'), ('numizmatika','marke'), ('numizmatika','razglednice'), ('numizmatika','medalje'), ('numizmatika','ostalo'),
    ('lego','starwars'), ('lego','technic'), ('lego','city'), ('lego','ideas'), ('lego','harrypotter'), ('lego','ostalo'),
    ('slicice','fudbal'), ('slicice','crtani'), ('slicice','anime'), ('slicice','albumi'), ('slicice','ostalo'),
    ('modeli','autici'), ('modeli','modeli'), ('modeli','makete'), ('modeli','vozici'), ('modeli','ostalo'),
    ('minijature','warhammer40k'), ('minijature','sigmar'), ('minijature','rpg'), ('minijature','boje'), ('minijature','ostalo'),
    ('igracke','retro'), ('igracke','lutke'), ('igracke','plisane'), ('igracke','kinder'), ('igracke','ostalo'),
    ('film','dvd'), ('film','bluray'), ('film','vhs'), ('film','posteri'), ('film','ostalo'),
    ('odeca','majice'), ('odeca','duksevi'), ('odeca','jakne'), ('odeca','kape'), ('odeca','cosplay'), ('odeca','ostalo'),
    ('tablice','jugoslovenske'), ('tablice','srpske'), ('tablice','strane'), ('tablice','ostalo'),
    ('knjige','fantastika'), ('knjige','artbook'), ('knjige','prva'), ('knjige','edicije'), ('knjige','strane'), ('knjige','decje'), ('knjige','ostalo'))
$$;
