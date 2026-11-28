-- Geek Srbija: korisnik može da obriše svoje fotografije (npr. pri brisanju naloga).
-- Storage briše fajl samo ako korisnik sme i da ga „vidi“ kroz API; bez ove dozvole brisanje tiho ne radi ništa.
create policy "vidim svoje slike" on storage.objects for select to authenticated
  using (bucket_id = 'oglasi' and (storage.foldername(name))[1] = (auth.uid())::text);
