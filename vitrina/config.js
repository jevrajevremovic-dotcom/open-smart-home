// Povezivanje sa Supabase-om. Anon ključ je javan po dizajnu: šta sme da se radi određuju RLS pravila u bazi.
// Za demo bez servera postavi: window.VITRINA_SUPABASE = null;
// Ove vrednosti su za lokalni server (npx supabase start u fascikli vitrina/). Za pravi projekat upiši URL i anon ključ iz Supabase podešavanja.
window.VITRINA_SUPABASE = {
  url: "http://127.0.0.1:55421",
  vapidPublicKey: "BOKlbfpcG39QUjvLNwbS5tcOTAxNv8_6PgWr-DsGObD-yh8gaGUUwwO14vewCkouW4bLT0RaGYobtf03ifMi_ak",
  anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0",
};
