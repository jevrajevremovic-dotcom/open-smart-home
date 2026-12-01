-- Geek Srbija: ocena za svaku kupovinu (oglas), a ne jednom zauvek po prodavcu.
-- Stare ocene ostaju (bez oglasa); nove moraju da navedu oglas koji je kupac zaista kupio, i svaki oglas se ocenjuje jednom.

alter table public.reviews add column listing_id bigint references public.listings (id) on delete set null;
alter table public.reviews drop constraint reviews_seller_id_reviewer_id_key;
create unique index reviews_jedna_po_kupovini on public.reviews (reviewer_id, listing_id) where listing_id is not null;

-- Da li je korisnik kupio ovaj oglas: pobednik licitacije, prihvaćena ponuda ili potvrđen dogovor (winner_id),
-- ili je oglas označen kao prodat bez kupca, a on je pisao prodavcu o njemu
create function public.kupio_oglas(p_oglas bigint, p_kupac uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.listings l where l.id = p_oglas and l.status = 'sold' and l.seller_id <> p_kupac
    and (l.winner_id = p_kupac or (l.winner_id is null and exists (select 1 from public.conversations c where c.listing_id = l.id and c.buyer_id = p_kupac))))
$$;

drop policy "recenzija posle kupovine" on public.reviews;
create policy "recenzija posle kupovine" on public.reviews for insert to authenticated
  with check (reviewer_id = auth.uid() and listing_id is not null and public.kupio_oglas(listing_id)
    and seller_id = (select l.seller_id from public.listings l where l.id = listing_id));

-- Kupovine od ovog prodavca koje još nisu ocenjene (za izbor u formi)
create function public.kupovine_za_ocenu(p_prodavac uuid) returns table (listing_id bigint, naslov text, kada timestamptz)
language sql stable security definer set search_path = '' as $$
  select l.id, l.title, coalesce(l.ended_at, l.created_at) from public.listings l
  where l.seller_id = p_prodavac and public.kupio_oglas(l.id, auth.uid())
    and not exists (select 1 from public.reviews r where r.reviewer_id = auth.uid() and r.listing_id = l.id)
  order by coalesce(l.ended_at, l.created_at) desc limit 50
$$;
revoke execute on function public.kupovine_za_ocenu(uuid), public.kupio_oglas(bigint, uuid) from public, anon;
grant execute on function public.kupovine_za_ocenu(uuid), public.kupio_oglas(bigint, uuid) to authenticated;

-- Poziv na ocenu posle svake prodaje (ne više „jednom u 30 dana“); ponuda za više oglasa odjednom šalje jedan poziv
create or replace function public.pozovi_na_ocenu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare kupac uuid; prodavac text;
begin
  if new.status <> 'sold' or old.status = 'sold' then return new; end if;
  kupac := new.winner_id;
  if kupac is null then
    select case when count(distinct c.buyer_id) = 1 then min(c.buyer_id::text)::uuid end into kupac
    from public.conversations c where c.listing_id = new.id;
  end if;
  if kupac is null then return new; end if;
  if exists (select 1 from public.notifications n where n.user_id = kupac and n.kind = 'oceni' and n.read_at is null
             and n.payload->>'prodavac_id' = new.seller_id::text and n.created_at > now() - interval '10 minutes') then return new; end if;
  select username into prodavac from public.profiles where id = new.seller_id;
  perform public.obavesti(kupac, 'oceni', new.id, jsonb_build_object('naslov', new.title, 'prodavac', prodavac, 'prodavac_id', new.seller_id), 'oceni:' || new.id);
  return new;
end $$;
