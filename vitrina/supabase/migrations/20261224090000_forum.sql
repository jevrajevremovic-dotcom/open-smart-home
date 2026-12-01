-- Geek Srbija: forum. Tekst tema i odgovora je ovde (nalozi, blokiranje, prijave, moderacija i obaveštenja rade kao za oglase);
-- strane foruma čitaju se preko sajta (forum-api.php, Cloudflare keš), a fotografije iz objava čuvaju se na hostingu (forum-slika.php).

-- Kategorije foruma: kategorije sajta + opšte teme
create function public.je_forum_kategorija(k text) returns boolean
language sql immutable set search_path = '' as $$
  select public.je_kategorija(k) or k in ('pomoc', 'procena', 'exyu', 'susreti', 'caskanje')
$$;

create table public.forum_threads (
  id bigint generated always as identity primary key,
  category text not null check (public.je_forum_kategorija(category)),
  title text not null check (char_length(title) between 5 and 120),
  author_id uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  last_post_at timestamptz not null default now(),
  last_author_id uuid references public.profiles (id) on delete set null,
  replies integer not null default 0,
  locked boolean not null default false,
  pinned boolean not null default false,
  removed boolean not null default false
);
create index forum_threads_kat on public.forum_threads (category, pinned desc, last_post_at desc) where not removed;
create index forum_threads_sveze on public.forum_threads (last_post_at desc) where not removed;

create table public.forum_posts (
  id bigint generated always as identity primary key,
  thread_id bigint not null references public.forum_threads (id) on delete cascade,
  author_id uuid references public.profiles (id) on delete set null,
  body text not null check (char_length(body) between 1 and 5000),
  photos text[] not null default '{}' check (cardinality(photos) <= 4),
  quote_id bigint references public.forum_posts (id) on delete set null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  removed boolean not null default false,
  likes integer not null default 0
);
create index forum_posts_tema on public.forum_posts (thread_id, id);
create index forum_posts_autor on public.forum_posts (author_id, created_at desc);

create table public.forum_likes (
  post_id bigint not null references public.forum_posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  primary key (post_id, user_id)
);
create table public.forum_follows (
  thread_id bigint not null references public.forum_threads (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  primary key (thread_id, user_id)
);

-- Fotografije: samo sa foruma na sajtu (forum-slika.php ih snima u /forum-slike/<korisnik>/)
create function public.forum_slike_ok(p_slike text[], p_korisnik uuid) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(bool_and(s ~ ('^https://www\.geeksrbija\.in\.rs/forum-slike/' || p_korisnik::text || '/[0-9]{6}-[a-f0-9]{16}\.jpg$')
                         or s ~ ('^http://(localhost|127\.0\.0\.1)(:[0-9]+)?/forum-slike/' || p_korisnik::text || '/[0-9]{6}-[a-f0-9]{16}\.jpg$')), true)
  from unnest(coalesce(p_slike, '{}')) s
$$;

-- Čitanje: javno ono što nije uklonjeno; autor i moderator vide i uklonjeno. Upis samo preko funkcija ispod.
alter table public.forum_threads enable row level security;
alter table public.forum_posts enable row level security;
alter table public.forum_likes enable row level security;
alter table public.forum_follows enable row level security;
create policy "teme su javne" on public.forum_threads for select using (not removed or author_id = auth.uid() or public.je_moderator());
create policy "odgovori su javni" on public.forum_posts for select using (not removed or author_id = auth.uid() or public.je_moderator());
create policy "svoja sviđanja" on public.forum_likes for select to authenticated using (user_id = auth.uid());
create policy "svoja praćenja" on public.forum_follows for select to authenticated using (user_id = auth.uid());
grant select on public.forum_threads, public.forum_posts to anon, authenticated;
grant select on public.forum_likes, public.forum_follows to authenticated;

-- ---------------------------------------------------------------- pisanje
create function public.forum_moze_da_pise() returns void
language plpgsql stable security definer set search_path = '' as $$
declare n integer;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran(auth.uid()) then raise exception 'Nalog je privremeno blokiran' using errcode = '42501'; end if;
  select count(*) into n from public.forum_posts where author_id = auth.uid() and created_at > now() - interval '10 minutes';
  if n >= 15 then raise exception 'Pišeš prebrzo. Sačekaj nekoliko minuta.' using errcode = '54000'; end if;
  select count(*) into n from public.forum_posts where author_id = auth.uid() and created_at > now() - interval '1 day';
  if public.nov_nalog(auth.uid()) and n >= 20 then raise exception 'Novi nalozi mogu da napišu najviše 20 objava dnevno (prvih 7 dana).' using errcode = '54000'; end if;
  if n >= 150 then raise exception 'Najviše 150 objava dnevno.' using errcode = '54000'; end if;
end $$;

-- @pominjanja: korisnička imena iz teksta (najviše 5)
create function public.forum_pomenuti(p_tekst text) returns setof uuid
language sql stable security definer set search_path = '' as $$
  select p.id from public.profiles p
  where p.username in (select lower(m[1]) from regexp_matches(p_tekst, '(?:^|[^a-zA-Z0-9_])@([a-zA-Z0-9_]{3,24})', 'g') m limit 5)
$$;

-- Obaveštenja posle novog odgovora: pratioci teme (jedno nepročitano po temi) i pomenuti
create function public.forum_obavesti(p_post public.forum_posts, p_naslov text, p_kategorija text) returns void
language plpgsql security definer set search_path = '' as $$
declare r record; ime text;
begin
  select username into ime from public.profiles where id = p_post.author_id;
  for r in select f.user_id from public.forum_follows f where f.thread_id = p_post.thread_id and f.user_id <> p_post.author_id
           and not public.blokirao(f.user_id, p_post.author_id)
           and not exists (select 1 from public.notifications n where n.user_id = f.user_id and n.kind = 'forum_odgovor' and n.read_at is null and n.payload->>'tema' = p_post.thread_id::text) loop
    perform public.obavesti(r.user_id, 'forum_odgovor', null, jsonb_build_object('tema', p_post.thread_id, 'naslov', p_naslov, 'od', ime, 'objava', p_post.id, 'isecak', left(p_post.body, 140)));
  end loop;
  for r in select u as user_id from public.forum_pomenuti(p_post.body) u where u <> p_post.author_id and not public.blokirao(u, p_post.author_id) loop
    perform public.obavesti(r.user_id, 'forum_pominjanje', null, jsonb_build_object('tema', p_post.thread_id, 'naslov', p_naslov, 'od', ime, 'objava', p_post.id, 'isecak', left(p_post.body, 140)),
      'forum_pom:' || p_post.id);
  end loop;
end $$;

create function public.forum_nova_tema(p_kategorija text, p_naslov text, p_tekst text, p_slike text[] default '{}') returns bigint
language plpgsql security definer set search_path = '' as $$
declare t bigint; p public.forum_posts; n integer;
begin
  perform public.forum_moze_da_pise();
  select count(*) into n from public.forum_threads where author_id = auth.uid() and created_at > now() - interval '1 day';
  if n >= (case when public.nov_nalog(auth.uid()) then 3 else 10 end) then raise exception 'Previše novih tema danas. Pokušaj sutra.' using errcode = '54000'; end if;
  if not public.je_forum_kategorija(p_kategorija) then raise exception 'Izaberi kategoriju' using errcode = 'P0001'; end if;
  if not public.forum_slike_ok(p_slike, auth.uid()) then raise exception 'Neispravna fotografija' using errcode = 'P0001'; end if;
  insert into public.forum_threads (category, title, author_id, last_author_id) values (p_kategorija, trim(p_naslov), auth.uid(), auth.uid()) returning id into t;
  insert into public.forum_posts (thread_id, author_id, body, photos) values (t, auth.uid(), trim(p_tekst), coalesce(p_slike, '{}')) returning * into p;
  insert into public.forum_follows (thread_id, user_id) values (t, auth.uid()) on conflict do nothing;
  perform public.forum_obavesti(p, trim(p_naslov), p_kategorija);
  return t;
end $$;

create function public.forum_odgovori(p_tema bigint, p_tekst text, p_slike text[] default '{}', p_citat bigint default null) returns bigint
language plpgsql security definer set search_path = '' as $$
declare t public.forum_threads; p public.forum_posts;
begin
  perform public.forum_moze_da_pise();
  select * into t from public.forum_threads where id = p_tema and not removed for update;
  if not found then raise exception 'Tema ne postoji' using errcode = 'P0002'; end if;
  if t.locked and not public.je_moderator() then raise exception 'Tema je zaključana' using errcode = 'P0001'; end if;
  if not public.forum_slike_ok(p_slike, auth.uid()) then raise exception 'Neispravna fotografija' using errcode = 'P0001'; end if;
  if p_citat is not null and not exists (select 1 from public.forum_posts where id = p_citat and thread_id = p_tema and not removed) then p_citat := null; end if;
  insert into public.forum_posts (thread_id, author_id, body, photos, quote_id) values (p_tema, auth.uid(), trim(p_tekst), coalesce(p_slike, '{}'), p_citat) returning * into p;
  update public.forum_threads set replies = replies + 1, last_post_at = now(), last_author_id = auth.uid() where id = p_tema;
  insert into public.forum_follows (thread_id, user_id) values (p_tema, auth.uid()) on conflict do nothing;
  perform public.forum_obavesti(p, t.title, t.category);
  return p.id;
end $$;

-- Izmena: autor (najviše 7 dana posle objave) ili moderator; prvi odgovor menja i naslov teme
create function public.forum_izmeni(p_objava bigint, p_tekst text, p_slike text[] default null, p_naslov text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.forum_posts; prvi bigint;
begin
  select * into p from public.forum_posts where id = p_objava and not removed;
  if not found then raise exception 'Objava ne postoji' using errcode = 'P0002'; end if;
  if not (p.author_id = auth.uid() and p.created_at > now() - interval '7 days') and not public.je_moderator() then
    raise exception 'Objava može da se menja 7 dana posle objavljivanja' using errcode = '42501';
  end if;
  if p_slike is not null and not public.forum_slike_ok(p_slike, p.author_id) then raise exception 'Neispravna fotografija' using errcode = 'P0001'; end if;
  update public.forum_posts set body = trim(p_tekst), photos = coalesce(p_slike, photos), edited_at = now() where id = p_objava;
  select min(id) into prvi from public.forum_posts where thread_id = p.thread_id;
  if p_naslov is not null and prvi = p_objava then update public.forum_threads set title = trim(p_naslov) where id = p.thread_id; end if;
end $$;

-- Brisanje: autor ili moderator. Prvi odgovor briše celu temu (ako nema tuđih odgovora, ili ako briše moderator).
create function public.forum_obrisi(p_objava bigint, p_razlog text default null) returns text[]
language plpgsql security definer set search_path = '' as $$
declare p public.forum_posts; prvi bigint; mod boolean := public.je_moderator(); slike text[];
begin
  select * into p from public.forum_posts where id = p_objava;
  if not found then raise exception 'Objava ne postoji' using errcode = 'P0002'; end if;
  if p.author_id is distinct from auth.uid() and not mod then raise exception 'Nije tvoja objava' using errcode = '42501'; end if;
  select min(id) into prvi from public.forum_posts where thread_id = p.thread_id;
  if prvi = p_objava then
    if not mod and exists (select 1 from public.forum_posts where thread_id = p.thread_id and author_id is distinct from p.author_id and not removed) then
      raise exception 'Tema ima tuđe odgovore: obriši tekst izmenom ili pitaj moderatora' using errcode = 'P0001';
    end if;
    select coalesce(array_agg(s), '{}') into slike from public.forum_posts, unnest(photos) s where thread_id = p.thread_id;
    update public.forum_threads set removed = true where id = p.thread_id;
    update public.forum_posts set removed = true, photos = '{}' where thread_id = p.thread_id;
  else
    slike := p.photos;
    update public.forum_posts set removed = true, photos = '{}' where id = p_objava;
    update public.forum_threads set replies = greatest(replies - 1, 0) where id = p.thread_id;
  end if;
  if mod and p.author_id is distinct from auth.uid() then
    insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
    values (auth.uid(), case when prvi = p_objava then 'ukloni_temu' else 'ukloni_objavu' end, 'forum', p_objava::text, p_razlog);
  end if;
  return slike; -- sajt posle briše fotografije sa hostinga
end $$;

create function public.forum_svidja(p_objava bigint) returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if not exists (select 1 from public.forum_posts where id = p_objava and not removed and author_id is distinct from auth.uid()) then
    raise exception 'Ne može' using errcode = 'P0001';
  end if;
  delete from public.forum_likes where post_id = p_objava and user_id = auth.uid();
  if not found then insert into public.forum_likes (post_id, user_id) values (p_objava, auth.uid()); end if;
  update public.forum_posts set likes = (select count(*) from public.forum_likes where post_id = p_objava) where id = p_objava returning likes into n;
  return n;
end $$;

create function public.forum_prati(p_tema bigint, p_prati boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if p_prati then insert into public.forum_follows (thread_id, user_id) values (p_tema, auth.uid()) on conflict do nothing;
  else delete from public.forum_follows where thread_id = p_tema and user_id = auth.uid(); end if;
end $$;

-- Moderator: zaključaj, zakači, vrati uklonjeno
create function public.forum_mod_tema(p_tema bigint, p_akcija text, p_razlog text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  update public.forum_threads set
    locked = case p_akcija when 'zakljucaj' then true when 'otkljucaj' then false else locked end,
    pinned = case p_akcija when 'zakaci' then true when 'otkaci' then false else pinned end,
    removed = case p_akcija when 'vrati' then false else removed end
  where id = p_tema;
  if p_akcija = 'vrati' then update public.forum_posts set removed = false where thread_id = p_tema; end if;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), 'forum_' || p_akcija, 'forum', p_tema::text, p_razlog);
end $$;

-- Filter reči (isti kao za oglase i poruke) i automatska prijava
create trigger proveri_sadrzaj before insert or update of body on public.forum_posts for each row execute function public.proveri_sadrzaj();
create or replace function public.oznaci_sumnjivo() returns trigger
language plpgsql security definer set search_path = '' as $$
declare tekst text; pogodak text;
begin
  if tg_table_name = 'listings' then tekst := public.normalizuj(new.title || ' ' || new.description);
  else tekst := public.normalizuj(new.body); end if;
  select term into pogodak from public.moderation_terms where action = 'oznaci' and position(public.normalizuj(term) in tekst) > 0 limit 1;
  if pogodak is not null then
    if tg_table_name = 'listings' then
      insert into public.reports (reporter_id, listing_id, reason, details) values (null, new.id, 'automatski', 'Sadrži reč: ' || pogodak);
    elsif tg_table_name = 'forum_posts' then
      insert into public.reports (reporter_id, forum_post_id, reported_user_id, reason, details) values (null, new.id, new.author_id, 'automatski', 'Sadrži reč: ' || pogodak);
    else
      insert into public.reports (reporter_id, message_id, reported_user_id, reason, details) values (null, new.id, new.sender_id, 'automatski', 'Sadrži reč: ' || pogodak);
    end if;
  end if;
  return null;
end $$;
create trigger oznaci_sumnjivo after insert on public.forum_posts for each row execute function public.oznaci_sumnjivo();
create function public.forum_naslov_filter() returns trigger
language plpgsql set search_path = '' as $$
declare r record; tekst text := public.normalizuj(new.title);
begin
  for r in select term from public.moderation_terms where action = 'blokiraj' loop
    if position(public.normalizuj(r.term) in tekst) > 0 then raise exception 'Naslov sadrži nedozvoljen sadržaj („%“).', r.term using errcode = '22023'; end if;
  end loop;
  return new;
end $$;
create trigger forum_naslov_filter before insert or update of title on public.forum_threads for each row execute function public.forum_naslov_filter();

-- ---------------------------------------------------------------- prijave objava i obaveštenja
alter table public.reports add column forum_post_id bigint references public.forum_posts (id) on delete cascade;
alter table public.reports drop constraint reports_check;
alter table public.reports add constraint reports_check check (num_nonnulls(listing_id, reported_user_id, message_id, forum_post_id) >= 1);
alter table public.moderation_log drop constraint moderation_log_target_type_check;
alter table public.moderation_log add constraint moderation_log_target_type_check
  check (target_type in ('listing', 'user', 'report', 'term', 'event', 'catalog', 'series', 'conversation', 'forum'));

alter table public.notifications drop constraint notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('nova_poruka','nadmasen','nova_ponuda','pobeda','prodato','bez_ponuda','istice','trazim','pracenje','pojeftinilo','ponuda','dogadjaj','podsetnik','proba','prijava','istek','oceni',
   'rezervisano','rezervacija_istekla','dogovor','odmor','forum_odgovor','forum_pominjanje'));

revoke execute on function public.forum_nova_tema(text, text, text, text[]), public.forum_odgovori(bigint, text, text[], bigint), public.forum_izmeni(bigint, text, text[], text),
  public.forum_obrisi(bigint, text), public.forum_svidja(bigint), public.forum_prati(bigint, boolean), public.forum_mod_tema(bigint, text, text),
  public.forum_obavesti(public.forum_posts, text, text), public.forum_moze_da_pise(), public.forum_pomenuti(text) from public, anon;
grant execute on function public.forum_nova_tema(text, text, text, text[]), public.forum_odgovori(bigint, text, text[], bigint), public.forum_izmeni(bigint, text, text[], text),
  public.forum_obrisi(bigint, text), public.forum_svidja(bigint), public.forum_prati(bigint, boolean), public.forum_mod_tema(bigint, text, text) to authenticated;
revoke execute on function public.forum_obavesti(public.forum_posts, text, text), public.forum_pomenuti(text) from authenticated;

-- Pregled foruma: broj tema i poslednja aktivnost po kategoriji
create function public.forum_pregled() returns table (category text, teme integer, odgovori integer, poslednja timestamptz)
language sql stable security definer set search_path = '' as $$
  select category, count(*)::int, sum(replies)::int, max(last_post_at) from public.forum_threads where not removed group by category
$$;
grant execute on function public.forum_pregled() to anon, authenticated;
