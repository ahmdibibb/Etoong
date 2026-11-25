-- H1: menutup grant default Supabase untuk anon yang terlewat di
-- phase2_20_default_pin.sql. `ensure_owner_default_pin()` dibuat tanpa
-- `REVOKE ALL ... FROM PUBLIC, anon`, jadi `anon` memegang EXECUTE dari dua
-- jalur: grant default Supabase (anon=X eksplisit di proacl hosted) dan
-- grant default PostgreSQL ke PUBLIC. Fungsi tetap SECURITY DEFINER yang
-- menolak uid NULL dengan 42501; migration ini hanya menyempitkan permukaan
-- panggilan agar sesuai kontrak review (hanya `authenticated`; `service_role`
-- tidak dicabut).
REVOKE ALL ON FUNCTION public.ensure_owner_default_pin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_owner_default_pin() TO authenticated;
