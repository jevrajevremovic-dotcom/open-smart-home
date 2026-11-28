-- Geek Srbija: svakog minuta osveži keš serverskog SEO-a na hostingu (osvezi-kes.php),
-- da posetioci i Google uvek dobiju stranu odmah, bez čekanja baze.
create function public.osvezi_seo_kes() returns void
language plpgsql security definer set search_path = '' as $$
declare tajna text;
begin
  select decrypted_secret into tajna from vault.decrypted_secrets where name = 'vitrina_cron_tajna';
  if tajna is null then return; end if;
  perform net.http_get(url := 'https://www.geeksrbija.in.rs/osvezi-kes.php',
                       headers := jsonb_build_object('X-Cron-Tajna', tajna),
                       timeout_milliseconds := 50000);
end $$;
revoke execute on function public.osvezi_seo_kes() from public, anon, authenticated;
select cron.schedule('vitrina-seo-kes', '* * * * *', $$select public.osvezi_seo_kes();$$);
