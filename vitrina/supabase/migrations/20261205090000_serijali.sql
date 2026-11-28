-- Geek Srbija: „serije“ se na sajtu zovu „serijali“ (samo tekst poruke)
create or replace function public.predlozi_seriju(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare novi text; mod boolean := public.je_moderator(); stavke text[];
begin
  if auth.uid() is null then raise exception 'Prijavi se' using errcode = '28000'; end if;
  if public.je_blokiran() then raise exception 'Nalog je blokiran' using errcode = '42501'; end if;
  if not mod and (select count(*) from public.series where created_by = auth.uid() and status = 'predlog') >= 5 then
    raise exception 'Već imaš 5 serijala koji čekaju odobrenje' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p->'stavke') = 'array' then
    select array_agg(left(trim(x), 80)) into stavke from jsonb_array_elements_text(p->'stavke') x where trim(x) <> '';
  end if;
  insert into public.series (name, category, description, keyword, num_from, num_to, items, status, created_by)
  values (trim(p->>'naziv'), p->>'kat', coalesce(trim(p->>'opis'), ''), lower(trim(p->>'kljuc')),
          case when stavke is null then (p->>'od')::int end, case when stavke is null then (p->>'do')::int end, stavke,
          case when mod then 'odobren' else 'predlog' end, auth.uid())
  returning id into novi;
  return novi;
end $$;

