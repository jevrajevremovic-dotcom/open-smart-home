-- Geek Srbija: moderacija foruma (moderatori i administratori): premeštanje i preimenovanje tema, vraćanje uklonjenih objava,
-- čišćenje svih objava jednog korisnika (spam). Svaka radnja ide u dnevnik administracije.

create function public.forum_premesti(p_tema bigint, p_kategorija text) returns void
language plpgsql security definer set search_path = '' as $$
declare stara text;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if not public.je_forum_kategorija(p_kategorija) then raise exception 'Nepoznata kategorija' using errcode = 'P0001'; end if;
  update public.forum_threads set category = p_kategorija where id = p_tema returning category into stara;
  if not found then raise exception 'Tema ne postoji' using errcode = 'P0002'; end if;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), 'forum_premesti', 'forum', p_tema::text, 'u kategoriju ' || p_kategorija);
end $$;

create function public.forum_preimenuj(p_tema bigint, p_naslov text) returns void
language plpgsql security definer set search_path = '' as $$
declare staro text;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  select title into staro from public.forum_threads where id = p_tema;
  if not found then raise exception 'Tema ne postoji' using errcode = 'P0002'; end if;
  update public.forum_threads set title = trim(p_naslov) where id = p_tema;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), 'forum_preimenuj', 'forum', p_tema::text, 'bilo: ' || staro);
end $$;

-- Broj odgovora posle vraćanja ili čišćenja
create function public.forum_prebroj(p_tema bigint) returns void
language sql security definer set search_path = '' as $$
  update public.forum_threads t set replies = greatest((select count(*) from public.forum_posts p where p.thread_id = t.id and not p.removed) - 1, 0),
    last_post_at = coalesce((select max(created_at) from public.forum_posts p where p.thread_id = t.id and not p.removed), t.last_post_at)
  where t.id = p_tema
$$;

-- Vraćanje uklonjene objave (prva objava vraća celu temu). Fotografije uklonjene objave su već obrisane sa hostinga.
create function public.forum_vrati_objavu(p_objava bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.forum_posts; prvi bigint;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  select * into p from public.forum_posts where id = p_objava;
  if not found then raise exception 'Objava ne postoji' using errcode = 'P0002'; end if;
  select min(id) into prvi from public.forum_posts where thread_id = p.thread_id;
  if prvi = p_objava then
    update public.forum_threads set removed = false where id = p.thread_id;
    update public.forum_posts set removed = false where thread_id = p.thread_id;
  else
    update public.forum_threads set removed = false where id = p.thread_id;
    update public.forum_posts set removed = false where id = p_objava;
  end if;
  perform public.forum_prebroj(p.thread_id);
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason) values (auth.uid(), 'forum_vrati', 'forum', p_objava::text, null);
end $$;

-- Spam: uklanja sve objave (i teme) korisnika iz poslednjih N dana; vraća fotografije za brisanje sa hostinga
create function public.forum_ocisti_korisnika(p_korisnik uuid, p_dana integer, p_razlog text) returns text[]
language plpgsql security definer set search_path = '' as $$
declare slike text[]; teme bigint[]; n integer;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore' using errcode = '42501'; end if;
  if p_korisnik = auth.uid() then raise exception 'Ne može na sebi' using errcode = 'P0001'; end if;
  select coalesce(array_agg(distinct thread_id), '{}'), coalesce(array_agg(s) filter (where s is not null), '{}')
    into teme, slike
  from public.forum_posts left join lateral unnest(photos) s on true
  where author_id = p_korisnik and not removed and created_at > now() - make_interval(days => greatest(coalesce(p_dana, 30), 1));
  update public.forum_posts set removed = true, photos = '{}' where author_id = p_korisnik and not removed and created_at > now() - make_interval(days => greatest(coalesce(p_dana, 30), 1));
  get diagnostics n = row_count;
  -- teme koje je on otvorio u tom periodu se uklanjaju cele
  update public.forum_threads set removed = true where author_id = p_korisnik and id = any (teme);
  update public.forum_posts set removed = true where thread_id in (select id from public.forum_threads where author_id = p_korisnik and id = any (teme));
  perform public.forum_prebroj(x) from unnest(teme) x;
  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
  values (auth.uid(), 'forum_ocisti', 'user', p_korisnik::text, n || ' objava · ' || coalesce(p_razlog, ''));
  return slike;
end $$;

revoke execute on function public.forum_premesti(bigint, text), public.forum_preimenuj(bigint, text), public.forum_vrati_objavu(bigint),
  public.forum_ocisti_korisnika(uuid, integer, text), public.forum_prebroj(bigint) from public, anon;
grant execute on function public.forum_premesti(bigint, text), public.forum_preimenuj(bigint, text), public.forum_vrati_objavu(bigint),
  public.forum_ocisti_korisnika(uuid, integer, text) to authenticated;
revoke execute on function public.forum_prebroj(bigint) from authenticated;
