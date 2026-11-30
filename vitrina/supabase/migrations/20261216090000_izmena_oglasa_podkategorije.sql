-- Geek Srbija: izmena oglasa sa datumom izmene i podkategorije stripova.

-- Datum poslednje izmene sadržaja oglasa (naslov, opis, stanje, cena, grad, razmena, preuzimanje, fotografije, vrsta stripa).
-- Promena statusa (prodato, uklonjeno) i interna polja ne menjaju datum.
alter table public.listings add column edited_at timestamptz;

-- Vrsta stripa (samo za kategoriju stripovi)
alter table public.listings add column subcategory text
  check (subcategory is null or subcategory in ('manga', 'bonelli', 'americki', 'evropski', 'ostalo'));
grant update (subcategory) on public.listings to authenticated;

-- Postojeći stripovi: vrsta po naslovu (prodavac može da promeni u izmeni oglasa)
update public.listings set subcategory = case
  when lower(title) ~ '(manga|one piece|naruto|dragon ball|berserk|attack on titan|death note|bleach|jojo|chainsaw|demon slayer|my hero|tokyo ghoul|vagabond)' then 'manga'
  when lower(title) ~ '(zagor|tex|dylan dog|dilan dog|mister no|martin myst|nathan never|julia|dampyr|ken parker|komandant mark|kapetan mark|bonelli|magični vetar|magicni vetar)' then 'bonelli'
  when lower(title) ~ '(batman|superman|spider|spajder|x-men|marvel|avengers|osvetnici|flash|hulk|wolverine|daredevil|wonder woman|watchmen|walking dead|sandman|saga|hellboy|deadpool|justice league|dc comics|image comics)' then 'americki'
  when lower(title) ~ '(asterix|asteriks|tintin|lucky luke|talični tom|talicni tom|blueberry|thorgal|alan ford|corto maltese|spirou|largo winch|smurf|štrumpf|strumpf|valerian|blek|mirko i slavko|diabolik|kiki)' then 'evropski'
  else null end
where category = 'stripovi' and subcategory is null;

create function public.oznaci_izmenu_oglasa() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.title, new.description, new.condition, new.price, new.city, new.trade, new.shipping, new.photos, new.subcategory)
     is distinct from (old.title, old.description, old.condition, old.price, old.city, old.trade, old.shipping, old.photos, old.subcategory)
     -- fotografije se upisuju odmah posle objave: to nije izmena
     and old.created_at < now() - interval '10 minutes' then
    new.edited_at := now();
  end if;
  if new.category <> 'stripovi' then new.subcategory := null; end if;
  return new;
end $$;
create trigger oznaci_izmenu before update on public.listings for each row execute function public.oznaci_izmenu_oglasa();

