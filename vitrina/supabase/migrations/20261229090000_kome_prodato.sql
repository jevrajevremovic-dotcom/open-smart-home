-- Geek Srbija: „Označi kao prodato“ sa izborom kupca (neko ko je prodavcu pisao o oglasu, ili niko: prodato van sajta).
-- Kad je kupac poznat, oboje dobijaju poziv na ocenu, a kupovina se računa kupcu.
create function public.oznaci_prodato(p_id bigint, p_kupac uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.listings;
begin
  select * into l from public.listings where id = p_id for update;
  if not found or l.seller_id <> auth.uid() then raise exception 'Nije tvoj oglas' using errcode = '42501'; end if;
  if l.status not in ('active', 'paused', 'expired') then raise exception 'Oglas je već prodat ili uklonjen' using errcode = 'P0001'; end if;
  if p_kupac is not null and not exists (select 1 from public.conversations c where c.listing_id = l.id and c.buyer_id = p_kupac and c.seller_id = auth.uid()) then
    raise exception 'Kupac mora biti neko ko ti je pisao o ovom oglasu' using errcode = 'P0001';
  end if;
  update public.listings set status = 'sold', winner_id = coalesce(p_kupac, winner_id), ended_at = now(),
    final_price = coalesce(final_price, price), reserved_for = null, reserved_until = null
  where id = l.id;
end $$;
revoke execute on function public.oznaci_prodato(bigint, uuid) from public, anon;
grant execute on function public.oznaci_prodato(bigint, uuid) to authenticated;

-- „Prodato van sajta“: niko od onih koji su pisali nije kupac (bez poziva na ocenu i bez mogućnosti ocene)
alter table public.listings add column sold_outside boolean not null default false;

create or replace function public.oznaci_prodato(p_id bigint, p_kupac uuid default null) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.listings;
begin
  select * into l from public.listings where id = p_id for update;
  if not found or l.seller_id <> auth.uid() then raise exception 'Nije tvoj oglas' using errcode = '42501'; end if;
  if l.status not in ('active', 'paused', 'expired') then raise exception 'Oglas je već prodat ili uklonjen' using errcode = 'P0001'; end if;
  if p_kupac is not null and not exists (select 1 from public.conversations c where c.listing_id = l.id and c.buyer_id = p_kupac and c.seller_id = auth.uid()) then
    raise exception 'Kupac mora biti neko ko ti je pisao o ovom oglasu' using errcode = 'P0001';
  end if;
  update public.listings set status = 'sold', winner_id = coalesce(p_kupac, winner_id), sold_outside = (p_kupac is null and winner_id is null),
    ended_at = now(), final_price = coalesce(final_price, price), reserved_for = null, reserved_until = null
  where id = l.id;
end $$;

create or replace function public.kupio_oglas(p_oglas bigint, p_kupac uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.listings l where l.id = p_oglas and l.status = 'sold' and l.seller_id <> p_kupac
    and (l.winner_id = p_kupac or (l.winner_id is null and not l.sold_outside and exists (select 1 from public.conversations c where c.listing_id = l.id and c.buyer_id = p_kupac))))
$$;

create or replace function public.kupac_oglasa(p_oglas bigint) returns uuid
language sql stable security definer set search_path = '' as $$
  select coalesce(l.winner_id, case when l.sold_outside then null else (select case when count(distinct c.buyer_id) = 1 then min(c.buyer_id::text)::uuid end
                                from public.conversations c where c.listing_id = l.id) end)
  from public.listings l where l.id = p_oglas and l.status = 'sold'
$$;

create or replace function public.pozovi_na_ocenu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare kupac uuid; prodavac text; kupac_ime text;
begin
  if new.status <> 'sold' or old.status = 'sold' then return new; end if;
  kupac := new.winner_id;
  if kupac is null and not new.sold_outside then
    select case when count(distinct c.buyer_id) = 1 then min(c.buyer_id::text)::uuid end into kupac
    from public.conversations c where c.listing_id = new.id;
  end if;
  if kupac is null then return new; end if;
  select username into prodavac from public.profiles where id = new.seller_id;
  select username into kupac_ime from public.profiles where id = kupac;
  if not exists (select 1 from public.notifications n where n.user_id = kupac and n.kind = 'oceni' and n.read_at is null
                 and n.payload->>'prodavac_id' = new.seller_id::text and n.created_at > now() - interval '10 minutes') then
    perform public.obavesti(kupac, 'oceni', new.id, jsonb_build_object('naslov', new.title, 'prodavac', prodavac, 'prodavac_id', new.seller_id), 'oceni:' || new.id);
  end if;
  if not exists (select 1 from public.notifications n where n.user_id = new.seller_id and n.kind = 'oceni_kupca' and n.read_at is null
                 and n.payload->>'kupac_id' = kupac::text and n.created_at > now() - interval '10 minutes') then
    perform public.obavesti(new.seller_id, 'oceni_kupca', new.id, jsonb_build_object('naslov', new.title, 'kupac', kupac_ime, 'kupac_id', kupac), 'oceni_kupca:' || new.id);
  end if;
  return new;
end $$;
