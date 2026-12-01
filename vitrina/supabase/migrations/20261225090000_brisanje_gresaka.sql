-- Geek Srbija: administrator briše zabeležene greške (npr. one iz starih verzija sajta koje su ispravljene)
create policy "administrator briše greške" on public.client_errors for delete to authenticated using (public.je_admin());
grant delete on public.client_errors to authenticated;
