-- Vitrina: završetak licitacija i obaveštenja (u aplikaciji i e-mailom).
-- pg_cron svakog minuta završava istekle licitacije i budi funkciju za slanje e-mailova.

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

-- ---------------------------------------------------------------- oglasi: ishod licitacije
alter table public.listings drop constraint listings_status_check;
alter table public.listings add constraint listings_status_check check (status in ('active','sold','ended','removed'));
alter table public.listings
  add column winner_id uuid references public.profiles (id) on delete set null,
  add column final_price integer,
  add column ended_at timestamptz;

-- ---------------------------------------------------------------- sistemske poruke u razgovoru
alter table public.messages alter column sender_id drop not null;
alter table public.messages drop constraint messages_kind_check;
alter table public.messages add constraint messages_kind_check check (kind in ('text','trade','system'));
alter table public.messages add constraint sistemska_bez_posiljaoca check ((kind = 'system') = (sender_id is null));
-- Sistemsku poruku (bez pošiljaoca) primalac takođe označava kao pročitanu
drop policy "primalac označava pročitano" on public.messages;
create policy "primalac označava pročitano" on public.messages for update to authenticated
  using (sender_id is distinct from auth.uid()
         and exists (select 1 from public.conversations c where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));

-- ---------------------------------------------------------------- podešavanja e-maila
alter table public.profiles add column email_notifications boolean not null default true;
grant update (email_notifications) on public.profiles to authenticated;
drop function public.moj_status();
create function public.moj_status() returns table (role text, banned_until timestamptz, ban_reason text, email_notifications boolean)
language sql stable security definer set search_path = '' as $$
  select role, banned_until, ban_reason, email_notifications from public.profiles where id = auth.uid()
$$;
grant execute on function public.moj_status() to authenticated;

-- ---------------------------------------------------------------- obaveštenja
create table public.notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim')),
  listing_id bigint references public.listings (id) on delete cascade,
  payload jsonb not null default '{}',
  dedup text,                                        -- isto obaveštenje se ne pravi dvaput (npr. „ističe“ za isti oglas)
  read_at timestamptz,
  emailed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index notifications_dedup on public.notifications (user_id, dedup) where dedup is not null;
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create index notifications_za_slanje on public.notifications (created_at) where emailed_at is null and read_at is null;
alter table public.notifications enable row level security;
create policy "moja obaveštenja" on public.notifications for select to authenticated using (user_id = auth.uid());
create policy "označavam pročitano" on public.notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke insert, update, delete on public.notifications from anon, authenticated;
grant update (read_at) on public.notifications to authenticated;

create function public.obavesti(p_user uuid, p_kind text, p_listing bigint, p_payload jsonb, p_dedup text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, kind, listing_id, payload, dedup)
  values (p_user, p_kind, p_listing, coalesce(p_payload, '{}'), p_dedup)
  on conflict (user_id, dedup) where dedup is not null do nothing;
end $$;

create function public.iznos(n integer) returns text language sql immutable as $$
  select replace(to_char(n, 'FM999,999,999'), ',', '.') || ' RSD'
$$;

-- Nova ponuda: obavesti prethodnog vodećeg (nadmašen je) i prodavca
create function public.posle_ponude() returns trigger
language plpgsql security definer set search_path = '' as $$
declare o record; preth uuid;
begin
  select id, title, seller_id into o from public.listings where id = new.listing_id;
  select bidder_id into preth from public.bids
    where listing_id = new.listing_id and id <> new.id order by amount desc, created_at limit 1;
  if preth is not null and preth <> new.bidder_id then
    perform public.obavesti(preth, 'nadmasen', o.id, jsonb_build_object('naslov', o.title, 'iznos', new.amount));
  end if;
  perform public.obavesti(o.seller_id, 'nova_ponuda', o.id, jsonb_build_object('naslov', o.title, 'iznos', new.amount));
  return null;
end $$;
create trigger posle_ponude after insert on public.bids for each row execute function public.posle_ponude();

-- Nova poruka: obavesti drugu stranu (sistemske poruke prate posebna obaveštenja)
create function public.posle_poruke() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record; primalac uuid; od text;
begin
  if new.kind = 'system' then return null; end if;
  select cv.*, l.title into c from public.conversations cv join public.listings l on l.id = cv.listing_id where cv.id = new.conversation_id;
  primalac := case when new.sender_id = c.buyer_id then c.seller_id else c.buyer_id end;
  select username into od from public.profiles where id = new.sender_id;
  perform public.obavesti(primalac, 'nova_poruka', c.listing_id,
    jsonb_build_object('naslov', c.title, 'od', od, 'razgovor', new.conversation_id, 'isecak', left(new.body, 140), 'razmena', new.kind = 'trade'));
  return null;
end $$;
create trigger posle_poruke after insert on public.messages for each row execute function public.posle_poruke();

-- Novi oglas: proveri sačuvane potrage drugih korisnika
create function public.posle_oglasa() returns trigger
language plpgsql security definer set search_path = '' as $$
declare s record; naslov text := public.normalizuj(new.title);
begin
  if new.status <> 'active' then return null; end if;
  for s in select * from public.saved_searches
           where user_id <> new.seller_id
             and (category is null or category = new.category)
             and (max_price is null or new.price <= max_price) loop
    -- svaka reč iz potrage mora da postoji u naslovu
    if not exists (select 1 from regexp_split_to_table(lower(s.term), '\s+') rec
                   where public.normalizuj(rec) <> '' and position(public.normalizuj(rec) in naslov) = 0) then
      perform public.obavesti(s.user_id, 'trazim', new.id, jsonb_build_object('naslov', new.title, 'iznos', new.price, 'pojam', s.term), 'trazim:' || s.id || ':' || new.id);
    end if;
  end loop;
  return null;
end $$;
create trigger posle_oglasa after insert on public.listings for each row execute function public.posle_oglasa();

-- ---------------------------------------------------------------- završetak licitacija
create function public.zavrsi_licitacije() returns integer
language plpgsql security definer set search_path = '' as $$
declare o record; pob record; conv bigint; kupac text; n integer := 0;
begin
  for o in select * from public.listings where is_auction and status = 'active' and ends_at <= now() for update skip locked loop
    select b.bidder_id, b.amount into pob from public.bids b where b.listing_id = o.id order by b.amount desc, b.created_at limit 1;
    if found then
      update public.listings set status = 'sold', winner_id = pob.bidder_id, final_price = pob.amount, ended_at = now() where id = o.id;
      insert into public.conversations (listing_id, buyer_id, seller_id) values (o.id, pob.bidder_id, o.seller_id)
        on conflict (listing_id, buyer_id) do nothing;
      select id into conv from public.conversations where listing_id = o.id and buyer_id = pob.bidder_id;
      insert into public.messages (conversation_id, sender_id, kind, body)
        values (conv, null, 'system', 'Licitacija je završena. Pobednička ponuda: ' || public.iznos(pob.amount) || '. Ovde se dogovorite oko plaćanja i preuzimanja.');
      select username into kupac from public.profiles where id = pob.bidder_id;
      perform public.obavesti(pob.bidder_id, 'pobeda', o.id, jsonb_build_object('naslov', o.title, 'iznos', pob.amount, 'razgovor', conv), 'pobeda:' || o.id);
      perform public.obavesti(o.seller_id, 'prodato', o.id, jsonb_build_object('naslov', o.title, 'iznos', pob.amount, 'razgovor', conv, 'kupac', kupac), 'prodato:' || o.id);
    else
      update public.listings set status = 'ended', ended_at = now() where id = o.id;
      perform public.obavesti(o.seller_id, 'bez_ponuda', o.id, jsonb_build_object('naslov', o.title), 'bez_ponuda:' || o.id || ':' || o.ends_at);
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- Sat pre kraja: javi onima koji su licitirali ili sačuvali oglas
create function public.obavesti_istice() returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in
    select distinct l.id, l.title, l.ends_at, u.user_id,
           (select max(amount) from public.bids where listing_id = l.id) as trenutna
    from public.listings l
    join lateral (select bidder_id as user_id from public.bids where listing_id = l.id
                  union select user_id from public.favorites where listing_id = l.id) u on true
    where l.is_auction and l.status = 'active' and l.ends_at between now() and now() + interval '1 hour' and u.user_id <> l.seller_id
  loop
    perform public.obavesti(r.user_id, 'istice', r.id, jsonb_build_object('naslov', r.title, 'iznos', r.trenutna, 'kraj', r.ends_at), 'istice:' || r.id || ':' || r.ends_at);
  end loop;
end $$;

-- Prodavac ponovo pokreće licitaciju koja se završila bez ponuda
create function public.ponovo_licitacija(p_listing bigint, p_dana integer default 7) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_dana not between 1 and 14 then raise exception 'Trajanje: 1 do 14 dana' using errcode = '22023'; end if;
  update public.listings set status = 'active', ends_at = now() + make_interval(days => p_dana), ended_at = null
    where id = p_listing and seller_id = auth.uid() and status = 'ended';
  if not found then raise exception 'Ponovo se može pokrenuti samo tvoja licitacija završena bez ponuda' using errcode = '42501'; end if;
end $$;
grant execute on function public.ponovo_licitacija(bigint, integer) to authenticated;

-- ---------------------------------------------------------------- slanje e-mailova (Edge funkcija)
-- Funkcija preuzima neposlata i nepročitana obaveštenja starija od minut (da se poruke u nizu spoje u jedan e-mail)
create function public.obavestenja_za_slanje() returns table (
  id bigint, user_id uuid, email text, username text, kind text, listing_id bigint, payload jsonb, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select n.id, n.user_id, u.email::text, p.username, n.kind, n.listing_id, n.payload, n.created_at
  from public.notifications n
  join public.profiles p on p.id = n.user_id
  join auth.users u on u.id = n.user_id
  where n.emailed_at is null and n.read_at is null and n.created_at < now() - interval '1 minute'
    and p.email_notifications and (p.banned_until is null or p.banned_until < now())
  order by n.user_id, n.created_at
  limit 500
$$;
create function public.oznaci_poslato(p_ids bigint[]) returns void
language sql security definer set search_path = '' as $$
  update public.notifications set emailed_at = now() where id = any (p_ids)
$$;

-- Adresa funkcije i tajni ključ su u Vault-u (vitrina_funkcije_url, vitrina_cron_tajna); bez njih se ne šalje ništa
create function public.pokreni_slanje() returns void
language plpgsql security definer set search_path = '' as $$
declare adresa text; tajna text;
begin
  select decrypted_secret into adresa from vault.decrypted_secrets where name = 'vitrina_funkcije_url';
  select decrypted_secret into tajna from vault.decrypted_secrets where name = 'vitrina_cron_tajna';
  if adresa is null or tajna is null then return; end if;
  if not exists (select 1 from public.notifications where emailed_at is null and read_at is null and created_at < now() - interval '1 minute') then return; end if;
  perform net.http_post(url := adresa || '/posalji-obavestenja',
                        headers := jsonb_build_object('Authorization', 'Bearer ' || tajna, 'Content-Type', 'application/json'),
                        body := '{}'::jsonb, timeout_milliseconds := 30000);
end $$;

revoke execute on function public.obavesti(uuid, text, bigint, jsonb, text), public.zavrsi_licitacije(), public.obavesti_istice(),
  public.obavestenja_za_slanje(), public.oznaci_poslato(bigint[]), public.pokreni_slanje() from public, anon, authenticated;
grant execute on function public.obavestenja_za_slanje(), public.oznaci_poslato(bigint[]) to service_role;

select cron.schedule('vitrina-licitacije', '* * * * *', $$select public.zavrsi_licitacije(); select public.obavesti_istice();$$);
select cron.schedule('vitrina-email', '* * * * *', $$select public.pokreni_slanje();$$);

alter publication supabase_realtime add table public.notifications;
