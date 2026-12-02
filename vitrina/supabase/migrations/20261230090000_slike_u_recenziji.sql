-- Geek Srbija: do 3 fotografije u recenziji (npr. kako je paket stigao). Fotografije su na hostingu (forum-slika.php, /forum-slike/<korisnik>/),
-- kao i na forumu, pa ne troše Supabase skladište.
alter table public.reviews add column photos text[] not null default '{}' check (cardinality(photos) <= 3);

drop policy "recenzija posle kupovine" on public.reviews;
create policy "recenzija posle kupovine" on public.reviews for insert to authenticated
  with check (reviewer_id = auth.uid() and listing_id is not null and public.forum_slike_ok(photos, auth.uid()) and (
    (uloga = 'prodavac' and public.kupio_oglas(listing_id) and seller_id = (select l.seller_id from public.listings l where l.id = listing_id))
    or (uloga = 'kupac' and seller_id <> auth.uid() and exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid())
        and seller_id = public.kupac_oglasa(listing_id))));
