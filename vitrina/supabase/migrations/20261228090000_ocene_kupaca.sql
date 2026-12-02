-- Geek Srbija: ocene u oba smera. Kupac ocenjuje prodavca (kao do sada), a prodavac ocenjuje kupca (novo), za svaku kupovinu.
-- Kolona seller_id ostaje „ocenjeni korisnik“, a uloga kaže u kojoj ulozi je ocenjen: 'prodavac' ili 'kupac'.
-- Uz zvezdice idu brze oznake (npr. „Brzo poslato“, „Platio odmah“). Usput: obaveštenja starija od 90 dana se brišu (kako piše u pravilima privatnosti).

alter table public.reviews add column uloga text not null default 'prodavac' check (uloga in ('prodavac', 'kupac'));
alter table public.reviews add column oznake text[] not null default '{}';

create function public.oznake_ocene_ok(p_uloga text, p_oznake text[]) returns boolean
language sql immutable set search_path = '' as $$
  select cardinality(coalesce(p_oznake, '{}')) <= 6 and coalesce(p_oznake, '{}') <@ case p_uloga
    when 'prodavac' then array['brzo_poslato', 'kao_u_opisu', 'dobro_upakovano', 'ljubazan', 'kasnio', 'ne_odgovara_opisu']
    else array['platio_odmah', 'lako_dogovaranje', 'ispostovao_dogovor', 'ljubazan', 'odustao', 'nije_se_javio'] end
$$;
alter table public.reviews add constraint reviews_oznake_check check (public.oznake_ocene_ok(uloga, oznake));

drop index public.reviews_jedna_po_kupovini;
create unique index reviews_jedna_po_kupovini on public.reviews (reviewer_id, listing_id, uloga) where listing_id is not null;

-- Kupac ovog oglasa: pobednik (licitacija, ponuda, dogovor) ili jedini kupac koji je pisao o oglasu
create function public.kupac_oglasa(p_oglas bigint) returns uuid
language sql stable security definer set search_path = '' as $$
  select coalesce(l.winner_id, (select case when count(distinct c.buyer_id) = 1 then min(c.buyer_id::text)::uuid end
                                from public.conversations c where c.listing_id = l.id))
  from public.listings l where l.id = p_oglas and l.status = 'sold'
$$;

drop policy "recenzija posle kupovine" on public.reviews;
create policy "recenzija posle kupovine" on public.reviews for insert to authenticated
  with check (reviewer_id = auth.uid() and listing_id is not null and (
    -- kupac ocenjuje prodavca
    (uloga = 'prodavac' and public.kupio_oglas(listing_id) and seller_id = (select l.seller_id from public.listings l where l.id = listing_id))
    -- prodavac ocenjuje kupca
    or (uloga = 'kupac' and seller_id <> auth.uid() and exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid())
        and seller_id = public.kupac_oglasa(listing_id))));

-- Kupovine koje mogu da ocenim kod ovog korisnika: kupio sam od njega (ocena kao prodavca) ili sam mu prodao (ocena kao kupca)
drop function public.kupovine_za_ocenu(uuid);
create function public.kupovine_za_ocenu(p_korisnik uuid) returns table (listing_id bigint, naslov text, kada timestamptz, uloga text)
language sql stable security definer set search_path = '' as $$
  select l.id, l.title, coalesce(l.ended_at, l.created_at), 'prodavac' from public.listings l
  where l.seller_id = p_korisnik and public.kupio_oglas(l.id, auth.uid())
    and not exists (select 1 from public.reviews r where r.reviewer_id = auth.uid() and r.listing_id = l.id and r.uloga = 'prodavac')
  union all
  select l.id, l.title, coalesce(l.ended_at, l.created_at), 'kupac' from public.listings l
  where l.seller_id = auth.uid() and l.status = 'sold' and public.kupac_oglasa(l.id) = p_korisnik
    and not exists (select 1 from public.reviews r where r.reviewer_id = auth.uid() and r.listing_id = l.id and r.uloga = 'kupac')
  order by 3 desc limit 50
$$;
revoke execute on function public.kupovine_za_ocenu(uuid), public.kupac_oglasa(bigint) from public, anon;
grant execute on function public.kupovine_za_ocenu(uuid), public.kupac_oglasa(bigint) to authenticated;

-- Statistika: ocena i broj ocena posebno kao prodavac i kao kupac
create or replace view public.seller_stats with (security_invoker = true) as
select p.id, p.username,
  (select round(avg(r.rating), 1) from public.reviews r where r.seller_id = p.id and r.uloga = 'prodavac') as rating,
  (select count(*) from public.reviews r where r.seller_id = p.id and r.uloga = 'prodavac')::integer as review_count,
  (p.imported_sales + (select count(*) from public.listings l where l.seller_id = p.id and l.status = 'sold')::integer) as sold_count,
  (select count(*) from public.listings l where l.winner_id = p.id and l.status = 'sold')::integer as bought_count,
  (select round(avg(r.rating), 1) from public.reviews r where r.seller_id = p.id and r.uloga = 'kupac') as buyer_rating,
  (select count(*) from public.reviews r where r.seller_id = p.id and r.uloga = 'kupac')::integer as buyer_review_count
from public.profiles p;

-- Poziv na ocenu posle prodaje: kupcu (oceni prodavca) i prodavcu (oceni kupca)
alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik','proba','prijava','istek','oceni',
   'rezervisano','rezervacija_istekla','dogovor','odmor','forum_odgovor','forum_pominjanje','oceni_kupca'));

create or replace function public.pozovi_na_ocenu() returns trigger
language plpgsql security definer set search_path = '' as $$
declare kupac uuid; prodavac text; kupac_ime text;
begin
  if new.status <> 'sold' or old.status = 'sold' then return new; end if;
  kupac := new.winner_id;
  if kupac is null then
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

-- Čišćenje: obaveštenja starija od 90 dana, dnevnik moderacije stariji od 2 godine (kako piše u pravilima privatnosti)
select cron.schedule('vitrina-ciscenje', '45 4 * * *',
  $$delete from public.notifications where created_at < now() - interval '90 days'; delete from public.moderation_log where created_at < now() - interval '2 years';$$);
