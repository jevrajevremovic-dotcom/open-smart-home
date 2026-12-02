-- Geek Srbija: broj pregleda oglasa (jednom po poseti; vlasnikovi pregledi se ne broje) za uvid prodavcu i prikaz na oglasu.
alter table public.listings add column views integer not null default 0;

create function public.zabelezi_pregled(p_id bigint) returns void
language sql security definer set search_path = '' as $$
  update public.listings set views = views + 1 where id = p_id and status = 'active' and seller_id is distinct from auth.uid()
$$;
grant execute on function public.zabelezi_pregled(bigint) to anon, authenticated;

-- Uvid za prodavca: koliko razgovora je pokrenuto o njegovim oglasima
create function public.razgovori_po_oglasu() returns table (listing_id bigint, razgovora integer)
language sql stable security definer set search_path = '' as $$
  select c.listing_id, count(*)::int from public.conversations c join public.listings l on l.id = c.listing_id
  where l.seller_id = auth.uid() group by c.listing_id
$$;
revoke execute on function public.razgovori_po_oglasu() from public, anon;
grant execute on function public.razgovori_po_oglasu() to authenticated;
