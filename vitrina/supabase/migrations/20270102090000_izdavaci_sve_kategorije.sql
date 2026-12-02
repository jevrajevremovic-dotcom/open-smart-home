-- Geek Srbija: izdavač, proizvođač ili brend za sve kategorije osim LEGO-a i tablica (spisak je u data.js, IZDAVACI).

create or replace function public.oznaci_izmenu_oglasa() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.title, new.description, new.condition, new.price, new.city, new.trade, new.shipping, new.photos, new.subcategory, new.publisher)
     is distinct from (old.title, old.description, old.condition, old.price, old.city, old.trade, old.shipping, old.photos, old.subcategory, old.publisher)
     and old.created_at < now() - interval '10 minutes' then
    new.edited_at := now();
  end if;
  if not public.je_podkategorija(new.category, new.subcategory) then new.subcategory := null; end if;
  if new.category in ('lego', 'tablice') then new.publisher := null; end if;
  return new;
end $$;

-- postojeći oglasi: izdavač po naslovu i opisu (okidač je isključen, da se ne upiše kao izmena oglasa)
alter table public.listings disable trigger oznaci_izmenu;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'asmodee' then 'asmodee'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ykosmos\y' then 'kosmos'
  when lower(title || ' ' || coalesce(description, '')) ~ 'days of wonder|ticket to ride' then 'days-of-wonder'
  when lower(title || ' ' || coalesce(description, '')) ~ 'z-?man' then 'z-man'
  when lower(title || ' ' || coalesce(description, '')) ~ 'fantasy flight|\yffg\y' then 'fantasy-flight'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ycmon\y|cool mini or not' then 'cmon'
  when lower(title || ' ' || coalesce(description, '')) ~ 'stonemaier|wingspan|scythe' then 'stonemaier'
  when lower(title || ' ' || coalesce(description, '')) ~ 'czech games|\ycge\y|codenames' then 'czech-games'
  when lower(title || ' ' || coalesce(description, '')) ~ 'ravensburger' then 'ravensburger'
  when lower(title || ' ' || coalesce(description, '')) ~ 'hasbro|monopoly|monopol\y' then 'hasbro'
  end
where category = 'drustvene' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'pok[eé]mon' then 'pokemon-company'
  when lower(title || ' ' || coalesce(description, '')) ~ 'wizards of the coast|magic|\ymtg\y' then 'wizards'
  when lower(title || ' ' || coalesce(description, '')) ~ 'konami|yu-?gi' then 'konami'
  when lower(title || ' ' || coalesce(description, '')) ~ 'bandai|one piece (tcg|card)|dragon ball (super )?card' then 'bandai'
  when lower(title || ' ' || coalesce(description, '')) ~ 'ravensburger|lorcana' then 'ravensburger'
  when lower(title || ' ' || coalesce(description, '')) ~ 'topps' then 'topps'
  when lower(title || ' ' || coalesce(description, '')) ~ 'panini' then 'panini'
  when lower(title || ' ' || coalesce(description, '')) ~ 'upper deck' then 'upper-deck'
  end
where category = 'kartice' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'funko' then 'funko'
  when lower(title || ' ' || coalesce(description, '')) ~ 'hasbro|marvel legends|black series' then 'hasbro'
  when lower(title || ' ' || coalesce(description, '')) ~ 'mattel|masters of the universe' then 'mattel'
  when lower(title || ' ' || coalesce(description, '')) ~ 'mcfarlane' then 'mcfarlane'
  when lower(title || ' ' || coalesce(description, '')) ~ '\yneca\y' then 'neca'
  when lower(title || ' ' || coalesce(description, '')) ~ 'hot toys' then 'hot-toys'
  when lower(title || ' ' || coalesce(description, '')) ~ 'bandai|banpresto|figuarts|tamashii|ichiban' then 'bandai'
  when lower(title || ' ' || coalesce(description, '')) ~ 'good smile|nendoroid|figma|max factory' then 'good-smile'
  when lower(title || ' ' || coalesce(description, '')) ~ 'kotobukiya' then 'kotobukiya'
  when lower(title || ' ' || coalesce(description, '')) ~ 'sideshow' then 'sideshow'
  when lower(title || ' ' || coalesce(description, '')) ~ 'iron studios' then 'iron-studios'
  when lower(title || ' ' || coalesce(description, '')) ~ 'mezco' then 'mezco'
  end
where category = 'figure' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'playstation|\yps[1-5]\y|\ypsp\y|ps vita|\ysony\y' then 'sony'
  when lower(title || ' ' || coalesce(description, '')) ~ 'nintendo|switch|\ywii\y|\yds\y|3ds|game ?boy|\ynes\y|snes|gamecube' then 'nintendo'
  when lower(title || ' ' || coalesce(description, '')) ~ 'xbox|microsoft' then 'microsoft'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ysega\y|mega ?drive|dreamcast|saturn' then 'sega'
  when lower(title || ' ' || coalesce(description, '')) ~ 'atari' then 'atari'
  when lower(title || ' ' || coalesce(description, '')) ~ 'commodore|\yc64\y|amiga' then 'commodore'
  when lower(title || ' ' || coalesce(description, '')) ~ 'steam deck|valve' then 'valve'
  end
where category = 'videoigre' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ '\ypgp\y|rtb|\yrts\y' then 'pgp-rtb'
  when lower(title || ' ' || coalesce(description, '')) ~ 'jugoton' then 'jugoton'
  when lower(title || ' ' || coalesce(description, '')) ~ 'zkp|rtlj' then 'zkp-rtlj'
  when lower(title || ' ' || coalesce(description, '')) ~ 'diskoton' then 'diskoton'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ysuzy\y' then 'suzy'
  when lower(title || ' ' || coalesce(description, '')) ~ 'beograd ?disk' then 'beograd-disk'
  when lower(title || ' ' || coalesce(description, '')) ~ 'croatia records' then 'croatia-records'
  when lower(title || ' ' || coalesce(description, '')) ~ 'city records' then 'city-records'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ykomuna\y' then 'komuna'
  when lower(title || ' ' || coalesce(description, '')) ~ '\yemi\y|columbia|warner|universal|polydor|atlantic records|capitol|\ycbs\y|\yrca\y|sony music|virgin|island records|decca|parlophone' then 'strani'
  end
where category = 'muzika' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'kraljevin|\yshs\y|kralj' then 'kraljevina'
  when lower(title || ' ' || coalesce(description, '')) ~ 'sfrj|\ysrj\y|\yfnrj\y|narodna banka jugoslavije|\ynbj\y' then 'nbj'
  when lower(title || ' ' || coalesce(description, '')) ~ 'narodna banka srbije|\ynbs\y|republika srbija' then 'nbs'
  when lower(title || ' ' || coalesce(description, '')) ~ '\yptt\y|po[šs]ta srbije|\yfdc\y|dopisnic' then 'ptt'
  when lower(title || ' ' || coalesce(description, '')) ~ 'nema[čc]k|austrij|italij|\yusa\y|\ysad\y|rusij|engleska|britanij|francusk|turs?k' then 'strani'
  end
where category = 'numizmatika' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'panini' then 'panini'
  when lower(title || ' ' || coalesce(description, '')) ~ 'topps' then 'topps'
  when lower(title || ' ' || coalesce(description, '')) ~ 'merlin' then 'merlin'
  end
where category = 'slicice' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'hot wheels' then 'hot-wheels'
  when lower(title || ' ' || coalesce(description, '')) ~ 'matchbox' then 'matchbox'
  when lower(title || ' ' || coalesce(description, '')) ~ 'majorette' then 'majorette'
  when lower(title || ' ' || coalesce(description, '')) ~ 'bburago|burago' then 'bburago'
  when lower(title || ' ' || coalesce(description, '')) ~ 'maisto' then 'maisto'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ywelly\y' then 'welly'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ysiku\y' then 'siku'
  when lower(title || ' ' || coalesce(description, '')) ~ 'minichamps' then 'minichamps'
  when lower(title || ' ' || coalesce(description, '')) ~ 'auto ?art' then 'autoart'
  when lower(title || ' ' || coalesce(description, '')) ~ 'revell' then 'revell'
  when lower(title || ' ' || coalesce(description, '')) ~ 'tamiya' then 'tamiya'
  when lower(title || ' ' || coalesce(description, '')) ~ 'airfix' then 'airfix'
  when lower(title || ' ' || coalesce(description, '')) ~ 'italeri' then 'italeri'
  when lower(title || ' ' || coalesce(description, '')) ~ 'm[äa]rklin' then 'marklin'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ypiko\y' then 'piko'
  end
where category = 'modeli' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'games workshop|warhammer|citadel|40k|sigmar|space marine' then 'games-workshop'
  when lower(title || ' ' || coalesce(description, '')) ~ 'wizards of the coast|d&d|dungeons' then 'wizards'
  when lower(title || ' ' || coalesce(description, '')) ~ 'wizkids' then 'wizkids'
  when lower(title || ' ' || coalesce(description, '')) ~ 'reaper' then 'reaper'
  when lower(title || ' ' || coalesce(description, '')) ~ 'mantic' then 'mantic'
  when lower(title || ' ' || coalesce(description, '')) ~ 'corvus belli|infinity' then 'corvus-belli'
  when lower(title || ' ' || coalesce(description, '')) ~ 'vallejo' then 'vallejo'
  when lower(title || ' ' || coalesce(description, '')) ~ 'army painter' then 'army-painter'
  end
where category = 'minijature' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'mattel|barbie|he-man' then 'mattel'
  when lower(title || ' ' || coalesce(description, '')) ~ 'hasbro|transformers|gi joe|g\.i\. joe|my little pony|furby' then 'hasbro'
  when lower(title || ' ' || coalesce(description, '')) ~ 'kenner' then 'kenner'
  when lower(title || ' ' || coalesce(description, '')) ~ 'playmobil' then 'playmobil'
  when lower(title || ' ' || coalesce(description, '')) ~ 'bandai|tamagotchi|power rangers' then 'bandai'
  when lower(title || ' ' || coalesce(description, '')) ~ 'fisher[ -]?price' then 'fisher-price'
  when lower(title || ' ' || coalesce(description, '')) ~ 'beanie|\yty\y' then 'ty'
  when lower(title || ' ' || coalesce(description, '')) ~ 'kinder|ferrero' then 'ferrero'
  end
where category = 'igracke' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'criterion' then 'criterion'
  when lower(title || ' ' || coalesce(description, '')) ~ 'arrow' then 'arrow'
  when lower(title || ' ' || coalesce(description, '')) ~ 'warner' then 'warner'
  when lower(title || ' ' || coalesce(description, '')) ~ 'disney|diznij|pixar|lucasfilm' then 'disney'
  when lower(title || ' ' || coalesce(description, '')) ~ 'universal' then 'universal'
  when lower(title || ' ' || coalesce(description, '')) ~ 'sony|columbia' then 'sony'
  when lower(title || ' ' || coalesce(description, '')) ~ 'paramount' then 'paramount'
  when lower(title || ' ' || coalesce(description, '')) ~ '20th century|\yfox\y' then 'fox'
  end
where category = 'film' and publisher is null;
update public.listings set publisher = case
  when lower(title || ' ' || coalesce(description, '')) ~ 'difuzed' then 'difuzed'
  when lower(title || ' ' || coalesce(description, '')) ~ 'bioworld' then 'bioworld'
  when lower(title || ' ' || coalesce(description, '')) ~ '\yjinx\y' then 'jinx'
  when lower(title || ' ' || coalesce(description, '')) ~ 'musterbrand' then 'musterbrand'
  when lower(title || ' ' || coalesce(description, '')) ~ 'insert coin' then 'insert-coin'
  when lower(title || ' ' || coalesce(description, '')) ~ '\ynike\y' then 'nike'
  when lower(title || ' ' || coalesce(description, '')) ~ 'adidas' then 'adidas'
  end
where category = 'odeca' and publisher is null;
alter table public.listings enable trigger oznaci_izmenu;
