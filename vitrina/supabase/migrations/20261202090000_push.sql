-- Geek Srbija: push obaveštenja na telefon (Web Push). Uređaji korisnika i oznaka da je obaveštenje poslato.

create table public.push_subscriptions (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  endpoint text not null unique check (endpoint ~ '^https://' and char_length(endpoint) <= 1000),
  p256dh text not null check (char_length(p256dh) between 20 and 200),
  auth text not null check (char_length(auth) between 8 and 100),
  user_agent text check (user_agent is null or char_length(user_agent) <= 300),
  created_at timestamptz not null default now(),
  last_used_at timestamptz
);
create index push_subscriptions_user on public.push_subscriptions (user_id);
alter table public.push_subscriptions enable row level security;
create policy "moji uređaji" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy "brišem svoj uređaj" on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
revoke insert, update on public.push_subscriptions from anon, authenticated;

-- Isti uređaj (endpoint) pripada poslednjem korisniku koji se na njemu prijavio
create function public.sacuvaj_push_pretplatu(p_endpoint text, p_p256dh text, p_auth text, p_ua text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if (select count(*) from public.push_subscriptions where user_id = auth.uid()) >= 10 then
    delete from public.push_subscriptions where id = (select id from public.push_subscriptions where user_id = auth.uid() order by coalesce(last_used_at, created_at) limit 1);
  end if;
  insert into public.push_subscriptions (user_id, endpoint, p256dh, auth, user_agent)
  values (auth.uid(), p_endpoint, p_p256dh, p_auth, left(p_ua, 300))
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth, user_agent = excluded.user_agent, created_at = now();
end $$;
revoke execute on function public.sacuvaj_push_pretplatu(text, text, text, text) from public, anon;
grant execute on function public.sacuvaj_push_pretplatu(text, text, text, text) to authenticated;

alter table public.notifications add column pushed_at timestamptz;
create index notifications_za_push on public.notifications (created_at) where pushed_at is null and read_at is null;

-- Za Edge funkciju: nova obaveštenja (do pola sata stara) korisnika koji imaju bar jedan uređaj
create function public.obavestenja_za_push() returns table (
  id bigint, user_id uuid, username text, kind text, listing_id bigint, payload jsonb, created_at timestamptz, uredjaji jsonb)
language sql stable security definer set search_path = '' as $$
  select n.id, n.user_id, p.username, n.kind, n.listing_id, n.payload, n.created_at,
         jsonb_agg(jsonb_build_object('endpoint', s.endpoint, 'keys', jsonb_build_object('p256dh', s.p256dh, 'auth', s.auth)))
  from public.notifications n
  join public.profiles p on p.id = n.user_id
  join public.push_subscriptions s on s.user_id = n.user_id
  where n.pushed_at is null and n.read_at is null and n.created_at > now() - interval '30 minutes'
    and (p.banned_until is null or p.banned_until < now())
  group by n.id, p.username
  order by n.created_at
  limit 200
$$;
create function public.oznaci_pushovano(p_ids bigint[], p_endpoints text[] default '{}') returns void
language sql security definer set search_path = '' as $$
  update public.notifications set pushed_at = now() where id = any (p_ids);
  update public.push_subscriptions set last_used_at = now() where endpoint = any (p_endpoints);
$$;
-- Uređaj koji push servis više ne poznaje (odjavljen, obrisana aplikacija)
create function public.ukloni_push_pretplatu(p_endpoint text) returns void
language sql security definer set search_path = '' as $$
  delete from public.push_subscriptions where endpoint = p_endpoint
$$;
revoke execute on function public.obavestenja_za_push(), public.oznaci_pushovano(bigint[], text[]), public.ukloni_push_pretplatu(text) from public, anon, authenticated;
grant execute on function public.obavestenja_za_push(), public.oznaci_pushovano(bigint[], text[]), public.ukloni_push_pretplatu(text) to service_role;

-- Funkcija za slanje se poziva i kad ima push obaveštenja (odmah), ne samo e-mailova (posle minut)
create or replace function public.pokreni_slanje() returns void
language plpgsql security definer set search_path = '' as $$
declare adresa text; tajna text;
begin
  select decrypted_secret into adresa from vault.decrypted_secrets where name = 'vitrina_funkcije_url';
  select decrypted_secret into tajna from vault.decrypted_secrets where name = 'vitrina_cron_tajna';
  if adresa is null or tajna is null then return; end if;
  if not exists (select 1 from public.notifications where emailed_at is null and read_at is null and created_at < now() - interval '1 minute')
     and not exists (select 1 from public.notifications n join public.push_subscriptions s on s.user_id = n.user_id
                     where n.pushed_at is null and n.read_at is null and n.created_at > now() - interval '30 minutes') then
    return;
  end if;
  perform net.http_post(url := adresa || '/posalji-obavestenja',
                        headers := jsonb_build_object('Authorization', 'Bearer ' || tajna, 'Content-Type', 'application/json'),
                        body := '{}'::jsonb, timeout_milliseconds := 30000);
end $$;
