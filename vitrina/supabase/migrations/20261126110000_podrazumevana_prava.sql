-- Klasična Supabase podrazumevana prava za nove tabele u šemi public.
-- Novi projekti mogu da se naprave bez njih („Grant API access to new tables automatically“ isključeno),
-- a ostale migracije računaju na njih i onda ih same sužavaju (revoke + RLS + column grantovi).
alter default privileges for role postgres in schema public grant select, insert, update, delete on tables to anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant usage, select on sequences to anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant execute on functions to anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;
