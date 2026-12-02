-- Geek Srbija: automatsko licitiranje (najviša ponuda). Kupac upiše do koliko ide, a sajt umesto njega licitira po korak,
-- samo koliko treba da vodi. Najviša ponuda je tajna (vidi je samo vlasnik); javno se vide samo ponude koje je sajt upisao.
-- Kod jednakih najviših ponuda pobeđuje ona koja je ranije postavljena.

alter table public.bids add column automatski boolean not null default false;

create table public.bid_max (
  listing_id bigint not null references public.listings (id) on delete cascade,
  bidder_id uuid not null references public.profiles (id) on delete cascade,
  max_amount integer not null check (max_amount > 0),
  created_at timestamptz not null default clock_timestamp(),   -- stvarno vreme (prednost kod jednakih najviših ponuda)
  primary key (listing_id, bidder_id)
);
alter table public.bid_max enable row level security;
create policy "svoju najvišu ponudu vidim" on public.bid_max for select to authenticated using (bidder_id = auth.uid());
grant select on public.bid_max to authenticated;

-- Posle svake ponude ili nove najviše ponude: ko vodi i po kojoj ceni
create function public.razresi_licitaciju(p_listing bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.listings; p integer; vodi uuid; w record; r record; cena integer;
begin
  select * into o from public.listings where id = p_listing;
  if not found or not o.is_auction or o.status <> 'active' or o.ends_at <= now() then return; end if;
  select amount, bidder_id into p, vodi from public.bids where listing_id = p_listing order by amount desc, created_at limit 1;

  -- učesnici: svako sa najvišom ponudom, plus onaj ko trenutno vodi (njegova granica je bar trenutna cena)
  create temp table if not exists _ucesnici (bidder uuid, granica integer, od timestamptz) on commit drop;
  truncate _ucesnici;
  insert into _ucesnici select m.bidder_id, m.max_amount, m.created_at from public.bid_max m where m.listing_id = p_listing and m.bidder_id <> o.seller_id;
  if vodi is not null then
    if exists (select 1 from _ucesnici where bidder = vodi) then
      update _ucesnici set granica = greatest(granica, p) where bidder = vodi;
    else
      insert into _ucesnici values (vodi, p, '-infinity');
    end if;
  end if;
  -- ko ne može ni da dostigne najmanju sledeću ponudu, ne učestvuje (osim onog ko već vodi)
  delete from _ucesnici where bidder is distinct from vodi and granica < coalesce(p + public.korak_licitacije(p), o.price);

  select * into w from _ucesnici order by granica desc, od limit 1;
  if not found then return; end if;
  select * into r from _ucesnici where bidder <> w.bidder order by granica desc, od limit 1;

  if r.bidder is null then
    if w.bidder = vodi then return; end if;                -- vodi i nema izazivača
    cena := least(w.granica, coalesce(p + public.korak_licitacije(p), o.price));
  else
    cena := case when w.granica = r.granica then r.granica else least(w.granica, r.granica + public.korak_licitacije(r.granica)) end;
    -- izazivač „iskoristi“ svoju granicu: vidi se njegova ponuda (osim kod jednakih granica, gde pobednik drži taj iznos)
    if r.granica > coalesce(p, 0) and r.granica < cena then
      insert into public.bids (listing_id, bidder_id, amount, automatski) values (p_listing, r.bidder, r.granica, true);
    end if;
  end if;

  -- pobednik drži cenu: upisuje se njegova ponuda ako je viša od trenutno najviše
  if cena > coalesce((select max(amount) from public.bids where listing_id = p_listing), 0) then
    insert into public.bids (listing_id, bidder_id, amount, automatski) values (p_listing, w.bidder, cena, true);
  end if;
  if o.ends_at - now() < interval '2 minutes' then update public.listings set ends_at = now() + interval '2 minutes' where id = p_listing; end if;
end $$;
revoke execute on function public.razresi_licitaciju(bigint) from public, anon, authenticated;

-- Ručna ponuda: kao do sada, a posle nje se odmah javljaju automatske ponude drugih
create or replace function public.licitiraj(p_listing bigint, p_amount integer)
returns table (najvisa integer, kraj timestamptz, broj_ponuda integer)
language plpgsql security definer set search_path = '' as $$
declare o public.listings%rowtype; trenutna integer; minimum integer;
begin
  if auth.uid() is null then raise exception 'Prijavi se da bi licitirao' using errcode = '28000'; end if;
  select * into o from public.listings where id = p_listing for update;
  if not found or not o.is_auction or o.status <> 'active' then raise exception 'Licitacija ne postoji' using errcode = 'P0002'; end if;
  if o.seller_id = auth.uid() then raise exception 'Ne možeš licitirati na svom oglasu' using errcode = '42501'; end if;
  if o.ends_at <= now() then raise exception 'Licitacija je završena' using errcode = 'P0001'; end if;
  select max(amount) into trenutna from public.bids where listing_id = p_listing;
  minimum := case when trenutna is null then o.price else trenutna + public.korak_licitacije(trenutna) end;
  if p_amount < minimum then raise exception 'Najmanja ponuda je % RSD', minimum using errcode = 'P0001'; end if;
  insert into public.bids (listing_id, bidder_id, amount) values (p_listing, auth.uid(), p_amount);
  if o.ends_at - now() < interval '2 minutes' then
    update public.listings set ends_at = now() + interval '2 minutes' where id = p_listing;
  end if;
  perform public.razresi_licitaciju(p_listing);
  return query select (select max(amount) from public.bids where listing_id = p_listing), (select ends_at from public.listings where id = p_listing),
    (select count(*)::int from public.bids where listing_id = p_listing);
end $$;

-- Najviša ponuda: do koliko kupac ide. Može samo da se poveća.
create function public.postavi_najvisu_ponudu(p_listing bigint, p_max integer)
returns table (najvisa integer, vodim boolean, kraj timestamptz)
language plpgsql security definer set search_path = '' as $$
declare o public.listings; trenutna integer; vodi uuid; minimum integer; stara integer;
begin
  if auth.uid() is null then raise exception 'Prijavi se da bi licitirao' using errcode = '28000'; end if;
  select * into o from public.listings where id = p_listing for update;
  if not found or not o.is_auction or o.status <> 'active' then raise exception 'Licitacija ne postoji' using errcode = 'P0002'; end if;
  if o.seller_id = auth.uid() then raise exception 'Ne možeš licitirati na svom oglasu' using errcode = '42501'; end if;
  if o.ends_at <= now() then raise exception 'Licitacija je završena' using errcode = 'P0001'; end if;
  if public.je_blokiran(auth.uid()) then raise exception 'Nalog je privremeno blokiran' using errcode = '42501'; end if;
  select amount, bidder_id into trenutna, vodi from public.bids where listing_id = p_listing order by amount desc, created_at limit 1;
  select max_amount into stara from public.bid_max where listing_id = p_listing and bidder_id = auth.uid();
  minimum := case when trenutna is null then o.price when vodi = auth.uid() then trenutna + 1 else trenutna + public.korak_licitacije(trenutna) end;
  if p_max < minimum then raise exception 'Najviša ponuda mora biti bar % RSD', minimum using errcode = 'P0001'; end if;
  if stara is not null and p_max <= stara then raise exception 'Najviša ponuda može samo da se poveća (sada je % RSD)', stara using errcode = 'P0001'; end if;
  if p_max > 100000000 then raise exception 'Prevelik iznos' using errcode = 'P0001'; end if;
  insert into public.bid_max (listing_id, bidder_id, max_amount) values (p_listing, auth.uid(), p_max)
  on conflict (listing_id, bidder_id) do update set max_amount = excluded.max_amount;  -- vreme (created_at) ostaje: prednost kod jednakih
  perform public.razresi_licitaciju(p_listing);
  select amount, bidder_id into trenutna, vodi from public.bids where listing_id = p_listing order by amount desc, created_at limit 1;
  return query select trenutna, vodi = auth.uid(), (select ends_at from public.listings where id = p_listing);
end $$;
revoke execute on function public.postavi_najvisu_ponudu(bigint, integer) from public, anon;
grant execute on function public.postavi_najvisu_ponudu(bigint, integer) to authenticated;
