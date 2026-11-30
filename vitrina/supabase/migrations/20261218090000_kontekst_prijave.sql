-- Geek Srbija: moderator uz prijavljenu poruku vidi i deo razgovora oko nje (do 10 poruka pre i 10 posle).
-- Radi samo za prijave poruka; svako otvaranje se upisuje u dnevnik administracije.

alter table public.moderation_log drop constraint moderation_log_target_type_check;
alter table public.moderation_log add constraint moderation_log_target_type_check
  check (target_type in ('listing', 'user', 'report', 'term', 'event', 'catalog', 'series', 'conversation'));

create function public.razgovor_uz_prijavu(p_prijava bigint)
returns table (id bigint, posiljalac text, tekst text, vrsta text, poslato timestamptz, prijavljena boolean)
language plpgsql security definer set search_path = '' as $$
declare
  poruka_id bigint; razgovor bigint; trenutak timestamptz;
begin
  if not public.je_moderator() then raise exception 'Samo za moderatore'; end if;
  select r.message_id into poruka_id from public.reports r where r.id = p_prijava;
  if poruka_id is null then raise exception 'Prijava nije za poruku'; end if;
  select m.conversation_id, m.created_at into razgovor, trenutak from public.messages m where m.id = poruka_id;
  if razgovor is null then return; end if;

  insert into public.moderation_log (moderator_id, action, target_type, target_id, reason)
  values (auth.uid(), 'pregled_razgovora', 'conversation', razgovor::text, 'prijava #' || p_prijava);

  return query
  select x.id, p.username, x.body, x.kind, x.created_at, x.id = poruka_id from (
    (select m.* from public.messages m where m.conversation_id = razgovor and (m.created_at, m.id) < (trenutak, poruka_id) order by m.created_at desc, m.id desc limit 10)
    union all
    (select m.* from public.messages m where m.id = poruka_id)
    union all
    (select m.* from public.messages m where m.conversation_id = razgovor and (m.created_at, m.id) > (trenutak, poruka_id) order by m.created_at, m.id limit 10)
  ) x left join public.profiles p on p.id = x.sender_id
  order by x.created_at, x.id;
end $$;
revoke execute on function public.razgovor_uz_prijavu(bigint) from public, anon;
grant execute on function public.razgovor_uz_prijavu(bigint) to authenticated;
