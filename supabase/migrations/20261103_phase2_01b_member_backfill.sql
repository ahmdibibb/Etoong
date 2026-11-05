-- ============================================================================
-- PHASE 2 — backfill keanggotaan minimal untuk akun operasional lama.
--
-- Prinsip: default deny. User yang profilnya menunjuk toko milik orang lain
-- (skenario tim lama) diberi peran minimum `staff` agar tidak kehilangan
-- akses baca sama sekali. Promosi peran dilakukan pemilik lewat RPC
-- `upsert_store_member`, bukan otomatis di migrasi ini.
-- Idempoten: hanya menambah baris yang belum ada.
-- ============================================================================

INSERT INTO public.store_members (store_id, user_id, role, is_active)
SELECT p.store_id, p.id, 'staff', TRUE
FROM public.profiles p
JOIN public.stores s ON s.id = p.store_id
WHERE p.store_id IS NOT NULL
  AND s.owner_id IS DISTINCT FROM p.id
ON CONFLICT (store_id, user_id) DO NOTHING;

COMMENT ON TABLE public.store_members IS
  'Keanggotaan user pada toko. Pemilik toko otomatis berperan owner; akun lama tanpa peran eksplisit dicatat sebagai staff oleh migration Phase 2.';
