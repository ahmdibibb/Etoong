-- ============================================================================
-- PHASE 2 / SPRINT 4 — P2-01: RBAC SERVER (peran, izin, keanggotaan toko)
--
-- Additive & idempotent. Tidak mengubah tabel/kolom Phase 1.
-- Default deny: izin hanya diberikan lewat matriks store_role_permissions.
-- Menu di Flutter hanya UX; otorisasi sebenarnya ada di sini (RLS + RPC).
-- ============================================================================

-- ── 1. Keanggotaan toko ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.store_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'staff',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  invited_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'store_members_role_check'
      AND conrelid = 'public.store_members'::regclass
  ) THEN
    ALTER TABLE public.store_members ADD CONSTRAINT store_members_role_check
      CHECK (role IN ('owner', 'manager', 'cashier', 'warehouse', 'staff'));
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_store_members_store_user
  ON public.store_members (store_id, user_id);
CREATE INDEX IF NOT EXISTS idx_store_members_user
  ON public.store_members (user_id) WHERE is_active;

-- ── 2. Matriks izin per peran (sumber kebenaran) ────────────────────────────
CREATE TABLE IF NOT EXISTS public.store_role_permissions (
  role TEXT NOT NULL,
  permission TEXT NOT NULL,
  PRIMARY KEY (role, permission)
);

INSERT INTO public.store_role_permissions (role, permission) VALUES
  -- Owner: seluruh izin
  ('owner', 'store.settings'), ('owner', 'store.tax'),
  ('owner', 'staff.manage'),
  ('owner', 'pos.sell'), ('owner', 'pos.void'), ('owner', 'pos.discount'),
  ('owner', 'reports.view'),
  ('owner', 'products.manage'), ('owner', 'products.price.edit'),
  ('owner', 'purchasing.manage'), ('owner', 'purchasing.receive'),
  ('owner', 'inventory.view'), ('owner', 'inventory.adjust'),
  ('owner', 'opname.count'), ('owner', 'opname.review'),
  ('owner', 'opname.approve'), ('owner', 'opname.post'),
  ('owner', 'opname.exception'),
  ('owner', 'shift.open'), ('owner', 'shift.close'),
  ('owner', 'shift.manage'), ('owner', 'shift.cash_movement'),
  -- Manager: operasi harian, tanpa pengaturan toko/pajak/kelola staf
  ('manager', 'pos.sell'), ('manager', 'pos.void'), ('manager', 'pos.discount'),
  ('manager', 'reports.view'),
  ('manager', 'products.manage'), ('manager', 'products.price.edit'),
  ('manager', 'purchasing.manage'), ('manager', 'purchasing.receive'),
  ('manager', 'inventory.view'), ('manager', 'inventory.adjust'),
  ('manager', 'opname.count'), ('manager', 'opname.review'),
  ('manager', 'opname.approve'), ('manager', 'opname.post'),
  ('manager', 'opname.exception'),
  ('manager', 'shift.open'), ('manager', 'shift.close'),
  ('manager', 'shift.manage'), ('manager', 'shift.cash_movement'),
  -- Kasir: POS + shift miliknya sendiri
  ('cashier', 'pos.sell'), ('cashier', 'pos.discount'),
  ('cashier', 'inventory.view'),
  ('cashier', 'shift.open'), ('cashier', 'shift.close'),
  ('cashier', 'shift.cash_movement'),
  -- Gudang: produk, stok, penerimaan, hitung opname
  ('warehouse', 'products.manage'),
  ('warehouse', 'purchasing.manage'), ('warehouse', 'purchasing.receive'),
  ('warehouse', 'inventory.view'), ('warehouse', 'inventory.adjust'),
  ('warehouse', 'opname.count'), ('warehouse', 'opname.review'),
  -- Staf: baca stok + bantu hitung
  ('staff', 'inventory.view'), ('staff', 'opname.count')
ON CONFLICT (role, permission) DO NOTHING;

-- ── 3. Helper otorisasi ─────────────────────────────────────────────────────

-- Peran efektif user pada sebuah toko (owner menang atas membership).
CREATE OR REPLACE FUNCTION public.store_role_of(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT CASE
    WHEN a.uid IS NULL OR p_store_id IS NULL THEN NULL
    WHEN EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.id = p_store_id AND s.owner_id = a.uid
    ) THEN 'owner'
    ELSE (
      SELECT m.role
      FROM public.store_members m
      WHERE m.store_id = p_store_id
        AND m.user_id = a.uid
        AND m.is_active
      LIMIT 1
    )
  END
  FROM actor a;
$$;

CREATE OR REPLACE FUNCTION public.has_store_permission(
  p_store_id UUID,
  p_permission TEXT,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid),
       r AS (
         SELECT public.store_role_of(p_store_id, (SELECT uid FROM actor)) AS role
       )
  SELECT COALESCE(
    (SELECT role FROM r) = 'owner'
    OR EXISTS (
      SELECT 1
      FROM r
      JOIN public.store_role_permissions rp ON rp.role = r.role
      WHERE rp.permission = p_permission
    ),
    FALSE
  );
$$;

-- Dipakai di dalam SECURITY DEFINER RPC: menolak dengan pesan yang tidak
-- membocorkan detail internal.
CREATE OR REPLACE FUNCTION public.require_store_permission(
  p_store_id UUID,
  p_permission TEXT
)
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF p_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF NOT public.has_store_permission(p_store_id, p_permission) THEN
    RAISE EXCEPTION 'Akses ditolak: izin % diperlukan', p_permission
      USING ERRCODE = '42501';
  END IF;
END;
$$;

-- Kompatibilitas: `current_store_id()` tetap dari migration Phase 1.
CREATE OR REPLACE FUNCTION public.current_store_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.store_role_of(public.current_store_id(), auth.uid());
$$;

REVOKE ALL ON FUNCTION public.store_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.require_store_permission(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.current_store_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.store_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.require_store_permission(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_store_role() TO authenticated;

-- ── 4. Trigger: pemilik toko selalu menjadi anggota ber-peran owner ─────────
CREATE OR REPLACE FUNCTION public.ensure_store_owner_membership()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.owner_id IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.store_members (store_id, user_id, role, is_active)
  VALUES (NEW.id, NEW.owner_id, 'owner', TRUE)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role = 'owner', is_active = TRUE, updated_at = NOW();

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_store_owner_membership ON public.stores;
CREATE TRIGGER trg_ensure_store_owner_membership
  AFTER INSERT OR UPDATE OF owner_id ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_store_owner_membership();

-- Backfill: pemilik toko existing menjadi anggota owner (tanpa menyentuh data lain).
INSERT INTO public.store_members (store_id, user_id, role, is_active)
SELECT s.id, s.owner_id, 'owner', TRUE
FROM public.stores s
WHERE s.owner_id IS NOT NULL
ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = 'owner', is_active = TRUE, updated_at = NOW();

-- ── 5. RLS ─────────────────────────────────────────────────────────────────
ALTER TABLE public.store_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.store_role_permissions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view own membership" ON public.store_members;
CREATE POLICY "Members can view own membership"
  ON public.store_members FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      user_id = auth.uid()
      OR public.has_store_permission(store_id, 'staff.manage')
      OR public.has_store_permission(store_id, 'reports.view')
    )
  );

-- Tidak ada policy INSERT/UPDATE/DELETE: perubahan peran hanya lewat RPC
-- SECURITY DEFINER di bawah, sehingga user tidak bisa menaikkan perannya
-- sendiri (privilege escalation).
DROP POLICY IF EXISTS "Authenticated can read role permissions" ON public.store_role_permissions;
CREATE POLICY "Authenticated can read role permissions"
  ON public.store_role_permissions FOR SELECT TO authenticated
  USING (TRUE);

REVOKE INSERT, UPDATE, DELETE ON public.store_members FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.store_role_permissions FROM authenticated, anon;
GRANT SELECT ON public.store_members TO authenticated;
GRANT SELECT ON public.store_role_permissions TO authenticated;

-- ── 6. RPC pengelolaan anggota ─────────────────────────────────────────────

-- Tambahkan anggota berdasarkan email (dipakai hanya untuk pencarian saat
-- undangan; setelah tersimpan, relasi selalu memakai user id yang stabil).
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)');
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar';
  END IF;

  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri';
  END IF;

  SELECT m.role INTO v_existing
  FROM public.store_members m
  WHERE m.store_id = v_store AND m.user_id = v_user
  FOR UPDATE;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik toko tidak dapat diubah';
  END IF;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role = EXCLUDED.role,
        is_active = TRUE,
        invited_by = auth.uid(),
        updated_at = NOW();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (v_store, auth.uid(), 'member.role_set', v_user, jsonb_build_object('role', v_role));

  RETURN jsonb_build_object('user_id', v_user, 'role', v_role, 'store_id', v_store);
END;
$$;

CREATE OR REPLACE FUNCTION public.deactivate_store_member(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun sendiri';
  END IF;

  SELECT m.role INTO v_role
  FROM public.store_members m
  WHERE m.store_id = v_store AND m.user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Anggota tidak ditemukan';
  END IF;
  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik toko tidak dapat dinonaktifkan';
  END IF;

  UPDATE public.store_members
  SET is_active = FALSE, updated_at = NOW()
  WHERE store_id = v_store AND user_id = p_user_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id)
  VALUES (v_store, auth.uid(), 'member.deactivated', p_user_id);

  RETURN jsonb_build_object('user_id', p_user_id, 'is_active', FALSE);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_store_member(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deactivate_store_member(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_store_member(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_store_member(UUID) TO authenticated;

-- ── 7. Audit aktivitas toko (dipakai RBAC, pembelian, opname, shift) ───────
CREATE TABLE IF NOT EXISTS public.store_activity_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  target_type TEXT,
  target_id UUID,
  detail JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_store_activity_log_store
  ON public.store_activity_log (store_id, created_at DESC);

ALTER TABLE public.store_activity_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Managers can view store activity" ON public.store_activity_log;
CREATE POLICY "Managers can view store activity"
  ON public.store_activity_log FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'reports.view')
  );

REVOKE INSERT, UPDATE, DELETE ON public.store_activity_log FROM authenticated, anon;
GRANT SELECT ON public.store_activity_log TO authenticated;

-- ── 8. Izin minimum untuk membaca daftar anggota pada layar tim ────────────
-- `staff.manage` (owner) dan `reports.view` (manager) sudah dicakup pada
-- policy di atas; kasir hanya melihat barisnya sendiri.

COMMENT ON TABLE public.store_members IS
  'Keanggotaan user pada toko beserta peran operasional (owner/manager/cashier/warehouse/staff).';
COMMENT ON TABLE public.store_role_permissions IS
  'Matriks izin server-side, default deny. Menambah izin = migration baru.';
COMMENT ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) IS
  'Cek izin efektif user pada toko. Flutter hanya menyalin hasil ini untuk UX.';
