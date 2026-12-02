-- Geek Srbija: izdavač oglasa (stripovi i knjige), za filter „Izdavač“ u pretrazi.
-- Spisak izdavača je u data.js (IZDAVACI); baza čuva samo oznaku (npr. 'veseli-cetvrtak').

alter table public.listings add column publisher text check (publisher is null or publisher ~ '^[a-z0-9-]{1,30}$');
grant update (publisher) on public.listings to authenticated;
create index listings_publisher on public.listings (category, publisher) where publisher is not null;

create or replace function public.oznaci_izmenu_oglasa() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.title, new.description, new.condition, new.price, new.city, new.trade, new.shipping, new.photos, new.subcategory, new.publisher)
     is distinct from (old.title, old.description, old.condition, old.price, old.city, old.trade, old.shipping, old.photos, old.subcategory, old.publisher)
     and old.created_at < now() - interval '10 minutes' then
    new.edited_at := now();
  end if;
  if not public.je_podkategorija(new.category, new.subcategory) then new.subcategory := null; end if;
  if new.category not in ('stripovi', 'knjige') then new.publisher := null; end if;
  return new;
end $$;

-- postojeći oglasi: izdavač po naslovu i opisu (okidač je isključen, da se ne upiše kao izmena oglasa)
alter table public.listings disable trigger oznaci_izmenu;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'veseli [čc]etvrtak' then 'veseli-cetvrtak'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mdnevnik\M|lunov magnus|\mlms\M|zlatna serija|stripotek' then 'dnevnik'
  when lower(title || ' ' || coalesce(description, '')) ~ 'de[čc]je novine|eks almanah' then 'decje-novine'
  when lower(title || ' ' || coalesce(description, '')) ~ 'politikin zabavnik|\mpolitika\M' then 'politika'
  when lower(title || ' ' || coalesce(description, '')) ~ 'vjesnik' then 'vjesnik'
  when lower(title || ' ' || coalesce(description, '')) ~ 'market ?print' then 'marketprint'
  when lower(title || ' ' || coalesce(description, '')) ~ 'ludens' then 'ludens'
  when lower(title || ' ' || coalesce(description, '')) ~ 'libellus' then 'libellus'
  when lower(title || ' ' || coalesce(description, '')) ~ 'darkwood' then 'darkwood'
  when lower(title || ' ' || coalesce(description, '')) ~ 'system comics' then 'system-comics'
  when lower(title || ' ' || coalesce(description, '')) ~ '[čc]arobna knjiga' then 'carobna-knjiga'
  when lower(title || ' ' || coalesce(description, '')) ~ 'makondo' then 'makondo'
  when lower(title || ' ' || coalesce(description, '')) ~ 'phoenix press' then 'phoenix'
  when lower(title || ' ' || coalesce(description, '')) ~ 'golconda' then 'golconda'
  when lower(title || ' ' || coalesce(description, '')) ~ 'stripforum' then 'stripforum'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mfibra\M' then 'fibra'
  when lower(title || ' ' || coalesce(description, '')) ~ 'marvel comics|dc comics|image comics|\mviz\M|kodansha|dark horse|sergio bonelli editore|panini comics|dargaud|casterman' then 'strani'
  end
where category = 'stripovi' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ '\mlaguna\M' then 'laguna'
  when lower(title || ' ' || coalesce(description, '')) ~ 'vulkan' then 'vulkan'
  when lower(title || ' ' || coalesce(description, '')) ~ '[čc]arobna knjiga' then 'carobna-knjiga'
  when lower(title || ' ' || coalesce(description, '')) ~ 'prosvet[ae]' then 'prosveta'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mnolit' then 'nolit'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mbigz\M' then 'bigz'
  when lower(title || ' ' || coalesce(description, '')) ~ 'matic[ae] srpsk' then 'matica-srpska'
  when lower(title || ' ' || coalesce(description, '')) ~ 'srpsk[ae] knji[žz]evn[ae] zadrug|\mskz\M' then 'skz'
  when lower(title || ' ' || coalesce(description, '')) ~ 'narodn[ae] knjig' then 'narodna-knjiga'
  when lower(title || ' ' || coalesce(description, '')) ~ 're[čc] i misao|izdava[čc]ko preduze[ćc]e rad' then 'rad'
  when lower(title || ' ' || coalesce(description, '')) ~ 'dereta' then 'dereta'
  when lower(title || ' ' || coalesce(description, '')) ~ 'geopoetik' then 'geopoetika'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mplato\M' then 'plato'
  when lower(title || ' ' || coalesce(description, '')) ~ 'evro[ -]?(book|giunti)' then 'evro-book'
  when lower(title || ' ' || coalesce(description, '')) ~ 'kreativni centar' then 'kreativni-centar'
  when lower(title || ' ' || coalesce(description, '')) ~ '\mbooka\M' then 'booka'
  when lower(title || ' ' || coalesce(description, '')) ~ 'penguin|bloomsbury|harper ?collins|vintage books|tor books|gollancz|orbit books' then 'strani'
  end
where category = 'knjige' and publisher is null;
alter table public.listings enable trigger oznaci_izmenu;
