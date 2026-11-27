-- ─── H6a: Kasir di beberapa cabang (D15, K22–K26) ─────────────────────────
-- Menghapus guard "Kasir hanya boleh satu cabang" dari semua fungsi yang
-- mencantumkannya, menambah sinkronisasi akses antar cabang lewat
-- store_members, dan mencabut sesi perangkat saat cabang dicabut (K25)
-- atau saat masuk di perangkat cabang lain (K24).
--
-- Fungsi yang didefinisikan ulang (dari versi terakhir masing-masing):
--   upsert_store_member        – phase2_15:140
--   create_employee_account    – phase2_26:147
--   activate_employee_account  – phase2_15:793
--   deactivate_employee_account – phase2_15:694
--   update_employee_access     – phase2_15:1047
--   private_device_bind_session – phase2_16:465
--
-- Fungsi privat baru:
--   private_sync_employee_branch_access(UUID)
--   private_revoke_user_device_sessions(UUID, UUID[], UUID)

-- ── 1. private_sync_employee_branch_access ─────────────────────────────────
-- Untuk karyawan internal aktif: buat/aktifkan store_members di setiap eba
-- aktif dengan peran = peran cabang asal. Nonaktifkan store_members di cabang
-- yang eba-nya tidak lagi aktif (kecuali cabang asal). Tidak menyentuh Pemilik
-- atau akun non-internal. Mengembalikan array UUID cabang yang aksesnya dicabut
-- (untuk K25).
CREATE OR REPLACE FUNCTION public.private_sync_employee_branch_access(
  p_employee_id UUID
)
RETURNS UUID[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user_id    UUID;
  v_home_store UUID;
  v_home_role  TEXT;
  v_is_active  BOOLEAN;
  v_org        UUID;
  v_branch     UUID;
  v_revoked    UUID[] := '{}';
BEGIN
  -- Ambil data karyawan; hanya proses yang aktif dan punya user_id.
  SELECT e.user_id, e.store_id, e.organization_id, e.is_active
  INTO v_user_id, v_home_store, v_org, v_is_active
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF NOT FOUND OR v_user_id IS NULL OR NOT v_is_active THEN
    RETURN '{}';
  END IF;

  -- Pastikan bukan Pemilik.
  IF EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = v_home_store AND s.owner_id = v_user_id
  ) THEN
    RETURN '{}';
  END IF;

  -- Pastikan akun internal.
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_user_id
      AND lower(btrim(u.email)) LIKE '%@etoong.internal'
      AND u.raw_app_meta_data->>'etoong_internal' = 'true'
  ) THEN
    RETURN '{}';
  END IF;

  -- Peran di cabang asal (single source of truth untuk semua cabang tugas).
  SELECT sm.role INTO v_home_role
  FROM public.store_members sm
  WHERE sm.store_id = v_home_store AND sm.user_id = v_user_id;

  IF v_home_role IS NULL OR v_home_role = 'owner' THEN
    RETURN '{}';
  END IF;

  -- Aktifkan store_members di setiap eba aktif (kecuali cabang asal; sudah ada).
  FOR v_branch IN
    SELECT eba.store_id
    FROM public.employee_branch_assignments eba
    WHERE eba.employee_id = p_employee_id
      AND eba.is_active
      AND eba.store_id <> v_home_store
      AND eba.organization_id = v_org
  LOOP
    -- Jangan sentuh baris Pemilik di cabang lain.
    CONTINUE WHEN EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.id = v_branch AND s.owner_id = v_user_id
    );

    INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
    VALUES (v_branch, v_user_id, v_home_role, TRUE, NULL)
    ON CONFLICT (store_id, user_id) DO UPDATE
      SET role      = EXCLUDED.role,
          is_active = TRUE,
          updated_at = now()
    WHERE store_members.role <> 'owner';
  END LOOP;

  -- Nonaktifkan store_members di cabang organisasi yang eba-nya tidak lagi aktif.
  FOR v_branch IN
    SELECT sm.store_id
    FROM public.store_members sm
    JOIN public.stores s ON s.id = sm.store_id
    WHERE sm.user_id = v_user_id
      AND sm.is_active
      AND sm.store_id <> v_home_store
      AND s.organization_id = v_org
      AND s.owner_id IS DISTINCT FROM v_user_id
      AND sm.role <> 'owner'
      AND NOT EXISTS (
        SELECT 1 FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = p_employee_id
          AND eba.store_id = sm.store_id
          AND eba.is_active
      )
  LOOP
    UPDATE public.store_members
    SET is_active = FALSE,
        updated_at = now()
    WHERE store_id = v_branch
      AND user_id = v_user_id
      AND role <> 'owner';

    v_revoked := v_revoked || v_branch;
  END LOOP;

  RETURN v_revoked;
END;
$$;

REVOKE ALL ON FUNCTION public.private_sync_employee_branch_access(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 2. private_revoke_user_device_sessions ─────────────────────────────────
-- Polanya sama dengan private_revoke_device_sessions, tetapi beroperasi pada
-- semua perangkat milik cabang-cabang yang diberikan untuk pengguna tertentu.
-- p_keep_session: sesi perangkat yang baru saja dipakai (tidak dicabut).
CREATE OR REPLACE FUNCTION public.private_revoke_user_device_sessions(
  p_user_id     UUID,
  p_store_ids   UUID[],
  p_keep_session UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted BOOLEAN := TRUE;
  v_session UUID;
BEGIN
  IF p_store_ids IS NULL OR array_length(p_store_ids, 1) IS NULL THEN
    RETURN TRUE;
  END IF;

  FOR v_session IN
    SELECT rds.session_id
    FROM public.registered_device_sessions rds
    JOIN public.registered_devices d ON d.id = rds.device_id
    WHERE rds.user_id = p_user_id
      AND d.store_id = ANY(p_store_ids)
      AND rds.revoked_at IS NULL
      AND rds.session_id IS DISTINCT FROM p_keep_session
  LOOP
    BEGIN
      DELETE FROM auth.sessions s WHERE s.id = v_session;
    EXCEPTION WHEN OTHERS THEN
      v_deleted := FALSE;
    END;
  END LOOP;

  UPDATE public.registered_device_sessions rds
  SET revoked_at = now()
  FROM public.registered_devices d
  WHERE rds.device_id = d.id
    AND rds.user_id = p_user_id
    AND d.store_id = ANY(p_store_ids)
    AND rds.revoked_at IS NULL
    AND rds.session_id IS DISTINCT FROM p_keep_session;

  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.private_revoke_user_device_sessions(UUID, UUID[], UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 3. update_employee_access ───────────────────────────────────────────────
-- Versi terakhir: phase2_15:1047. Perubahan:
--   - Hapus guard Kasir satu cabang (1168–1180).
--   - Setelah eba diperbarui dan peran diubah, panggil sinkronisasi akses.
--   - Cabang yang dicabut → cabut sesi perangkat (K25).
--   - Semua guard izin yang ada tetap sama.
--   - Audit: tambahkan branches_granted dan branches_revoked ke detail.
DROP FUNCTION IF EXISTS public.update_employee_access(UUID, UUID, TEXT, UUID[]);

CREATE FUNCTION public.update_employee_access(
  p_employee_id UUID,
  p_store_id    UUID,
  p_role        TEXT,
  p_branch_ids  UUID[] DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor        UUID := auth.uid();
  v_actor_role   TEXT;
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_home_store   UUID;
  v_org          UUID;
  v_new_role     TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_active       UUID[];
  v_branch       UUID;
  v_revoked_stores UUID[];
  v_prev_active  UUID[];
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, v_actor);

  SELECT e.user_id, e.store_id, e.organization_id
  INTO v_target_uid, v_home_store, v_org
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_home_store IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_target_uid IS NOT NULL AND v_target_uid = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengelola akun diri sendiri'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  IF v_target_role = 'owner' OR EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = v_home_store AND s.owner_id = v_target_uid
  ) THEN
    RAISE EXCEPTION 'Peran pemilik tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_target_uid
      AND lower(btrim(u.email)) LIKE '%@etoong.internal'
      AND u.raw_app_meta_data->>'etoong_internal' = 'true'
  ) THEN
    RAISE EXCEPTION 'Akses hanya dapat diubah untuk karyawan internal'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_employee_admin_guard(
    p_store_id, v_actor, v_target_role, v_new_role
  );

  IF v_new_role IS NOT NULL AND v_new_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', v_new_role
      USING ERRCODE = '23514';
  END IF;

  -- Snapshot cabang aktif sebelum perubahan (untuk melaporkan diff).
  SELECT array_agg(eba.store_id ORDER BY eba.store_id) INTO v_prev_active
  FROM public.employee_branch_assignments eba
  WHERE eba.employee_id = p_employee_id AND eba.is_active;

  SELECT array_agg(branch_id ORDER BY branch_id) INTO v_active
  FROM (
    SELECT v_home_store AS branch_id
    UNION
    SELECT b FROM unnest(p_branch_ids) AS branches(b) WHERE b IS NOT NULL
    UNION
    SELECT eba.store_id
    FROM public.employee_branch_assignments eba
    WHERE p_branch_ids IS NULL AND eba.employee_id = p_employee_id AND eba.is_active
  ) AS active_branches;

  IF p_branch_ids IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM unnest(v_active) AS b
      WHERE NOT EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = b AND s.organization_id = v_org
      )
    ) THEN
      RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini'
        USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
      SELECT 1 FROM unnest(v_active) AS branches(b)
      WHERE NOT public.private_has_store_permission(b, 'staff.manage', v_actor)
    ) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang tujuan'
        USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = p_employee_id
        AND eba.is_active
        AND eba.store_id <> v_home_store
        AND NOT (eba.store_id = ANY(v_active))
        AND NOT public.private_has_store_permission(eba.store_id, 'staff.manage', v_actor)
    ) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang yang dicabut'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  -- K27: Mengubah peran wajib punya staff.manage di seluruh cabang terkait,
  -- termasuk saat p_branch_ids NULL.
  IF v_new_role IS NOT NULL AND v_new_role IS DISTINCT FROM v_target_role THEN
    IF EXISTS (
      SELECT 1
      FROM (
        SELECT v_home_store AS branch_id
        UNION
        SELECT eba.store_id AS branch_id
        FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = p_employee_id
          AND eba.is_active
        UNION
        SELECT b AS branch_id
        FROM unnest(COALESCE(v_active, '{}'::UUID[])) AS branches(b)
      ) AS role_scope
      WHERE NOT public.private_has_store_permission(role_scope.branch_id, 'staff.manage', v_actor)
    ) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang tujuan'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Guard Manajer tetap: tidak boleh mengubah ke peran manager/owner.
  -- Sudah ditangani oleh private_employee_admin_guard di atas.

  IF p_branch_ids IS NOT NULL THEN
    FOREACH v_branch IN ARRAY v_active LOOP
      PERFORM public.assign_employee_branch(p_employee_id, v_branch, TRUE);
    END LOOP;

    FOR v_branch IN
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = p_employee_id
        AND eba.is_active
        AND eba.store_id <> v_home_store
        AND NOT (eba.store_id = ANY(v_active))
    LOOP
      PERFORM public.assign_employee_branch(p_employee_id, v_branch, FALSE);
    END LOOP;
  END IF;

  IF v_new_role IS NOT NULL AND v_target_uid IS NOT NULL THEN
    UPDATE public.store_members
    SET role = v_new_role,
        updated_at = now()
    WHERE store_id = p_store_id AND user_id = v_target_uid;
  END IF;

  -- Sinkronisasi akses ke semua cabang tugas (K22).
  v_revoked_stores := public.private_sync_employee_branch_access(p_employee_id);

  -- K25: Cabut sesi perangkat di cabang yang aksesnya baru dicabut.
  IF v_target_uid IS NOT NULL AND array_length(v_revoked_stores, 1) > 0 THEN
    PERFORM public.private_revoke_user_device_sessions(v_target_uid, v_revoked_stores);
  END IF;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, v_actor, 'employee.access_updated', p_employee_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'target_role', v_target_role,
      'role', COALESCE(v_new_role, v_target_role),
      'branch_ids', COALESCE(to_jsonb(v_active), '[]'::jsonb),
      'branches_granted', COALESCE(
        to_jsonb(
          ARRAY(SELECT b FROM unnest(v_active) AS b
                WHERE NOT (b = ANY(COALESCE(v_prev_active, '{}'::UUID[]))))
        ), '[]'::jsonb
      ),
      'branches_revoked', COALESCE(to_jsonb(v_revoked_stores), '[]'::jsonb)
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'role', COALESCE(v_new_role, v_target_role),
    'branch_ids', COALESCE(to_jsonb(v_active), '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_employee_access(UUID, UUID, TEXT, UUID[])
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_employee_access(UUID, UUID, TEXT, UUID[])
  TO authenticated;

-- ── 4. create_employee_account (12-arg) ────────────────────────────────────
-- Versi terakhir: phase2_26:147. Perubahan: hapus guard Kasir (222–231).
DROP FUNCTION IF EXISTS public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
);

CREATE FUNCTION public.create_employee_account(
  p_actor            UUID,
  p_store_id         UUID,
  p_name             TEXT,
  p_role             TEXT,
  p_employee_id      UUID,
  p_auth_user_id     UUID,
  p_initial_pin_hash TEXT,
  p_is_default       BOOLEAN DEFAULT FALSE,
  p_position         TEXT DEFAULT NULL,
  p_phone            TEXT DEFAULT NULL,
  p_employee_number  TEXT DEFAULT NULL,
  p_contact_email    TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name         TEXT := btrim(COALESCE(p_name, ''));
  v_role         TEXT := btrim(lower(COALESCE(p_role, '')));
  v_org          UUID;
  v_existing_uid UUID;
  v_existing_store UUID;
  v_existing_org UUID;
  v_actor_role   TEXT;
  v_detail       RECORD;
  v_constraint   TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor, NULL, v_role);

  IF char_length(v_name) = 0 THEN
    RAISE EXCEPTION 'Nama karyawan tidak boleh kosong'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_name) > 100 THEN
    RAISE EXCEPTION 'Nama karyawan maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  IF v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '23514';
  END IF;

  SELECT * INTO STRICT v_detail
  FROM public.private_normalize_employee_profile(p_position, p_phone, p_employee_number, p_contact_email);

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  SELECT e.user_id, e.store_id, e.organization_id INTO v_existing_uid, v_existing_store, v_existing_org
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF FOUND AND (v_existing_store IS DISTINCT FROM p_store_id
                OR v_existing_org IS DISTINCT FROM v_org) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', FALSE,
      'idempotent', TRUE
    );
  END IF;

  -- Guard Kasir satu cabang dihapus (D15, K22).

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_name,
      store_id  = p_store_id
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (p_store_id, p_auth_user_id, v_role, TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role       = EXCLUDED.role,
        is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  INSERT INTO public.employees
    (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash,
     position, phone, employee_number, contact_email)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, FALSE, NULL,
          v_detail.position, v_detail.phone, v_detail.employee_number, v_detail.contact_email)
  ON CONFLICT (id) DO UPDATE
    SET user_id         = p_auth_user_id,
        name            = v_name,
        pin_must_change = FALSE,
        pin_hash        = NULL,
        position        = COALESCE(EXCLUDED.position, employees.position),
        phone           = COALESCE(EXCLUDED.phone, employees.phone),
        employee_number = COALESCE(v_detail.employee_number, employees.employee_number, EXCLUDED.employee_number),
        contact_email   = COALESCE(EXCLUDED.contact_email, employees.contact_email);

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_initial_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, TRUE)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = TRUE;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.created', p_employee_id,
    jsonb_build_object(
      'name', v_name,
      'role', v_role,
      'actor_role', v_actor_role
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'role', v_role,
    'store_id', p_store_id,
    'must_change_pin', FALSE
  );
EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
  IF v_constraint = 'employees_organization_number_unique' THEN
    RAISE EXCEPTION 'NIP sudah dipakai karyawan lain.' USING ERRCODE = '23514';
  END IF;
  RAISE;
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) TO service_role;

-- ── 5. upsert_store_member ─────────────────────────────────────────────────
-- Versi terakhir: phase2_15:117.
-- Perubahan: hapus guard Kasir satu cabang (phase2_15:178–188).
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
  v_actor_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN (
    'manager', 'cashier', 'warehouse', 'staff'
  ) THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    -- S-13: pesan seragam (tidak membocorkan apakah email ada atau tidak)
    RAISE EXCEPTION 'Penambahan anggota gagal. Periksa kembali informasi yang diberikan.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT sm.role INTO v_existing
  FROM public.store_members sm
  WHERE sm.store_id = v_store AND sm.user_id = v_user
  FOR UPDATE;

  v_actor_role := public.private_store_role_of(v_store, auth.uid());
  IF v_actor_role = 'manager'
     AND (v_existing IN ('manager', 'owner') OR v_role IN ('manager', 'owner')) THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola peran Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik branch tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  -- Guard Kasir satu cabang dihapus (D15, K22).

  INSERT INTO public.store_members (
    store_id, user_id, role, is_active, invited_by
  )
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
      invited_by = auth.uid(),
      updated_at = timezone('utc'::text, now());

  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = v_user
    AND (
      p.store_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.stores current_branch
        WHERE current_branch.id = p.store_id
          AND current_branch.onboarding_state <> 'ready'
      )
    );

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_id, detail
  )
  VALUES (
    v_store, auth.uid(), 'member.role_set', v_user,
    jsonb_build_object(
      'role', v_role,
      'actor_role', v_actor_role,
      'previous_role', v_existing
    )
  );

  RETURN jsonb_build_object(
    'user_id', v_user,
    'role', v_role,
    'store_id', v_store
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_store_member(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_store_member(TEXT, TEXT) TO authenticated;

-- ── 6. activate_employee_account ───────────────────────────────────────────
-- Versi terakhir: phase2_15:793. Perubahan:
--   - Hapus pengecualian Kasir di pemulihan snapshot (856–864).
--   - Panggil private_sync_employee_branch_access setelah eba dipulihkan.
DROP FUNCTION IF EXISTS public.activate_employee_account(UUID, UUID, UUID);

CREATE FUNCTION public.activate_employee_account(
  p_actor       UUID,
  p_employee_id UUID,
  p_store_id    UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_actor_role   TEXT;
  v_snapshot     JSONB;
  v_entry        JSONB;
  v_entry_store  UUID;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.user_id, e.deactivated_branch_snapshot
  INTO v_target_uid, v_snapshot
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  v_actor_role := public.private_employee_admin_guard(
    p_store_id, p_actor, v_target_role
  );

  UPDATE public.employees
  SET is_active = TRUE
  WHERE id = p_employee_id;

  IF v_target_uid IS NOT NULL THEN
    UPDATE public.store_members
    SET is_active = TRUE,
        updated_at = now()
    WHERE user_id = v_target_uid
      AND store_id = p_store_id;
  END IF;

  -- Pulihkan branch assignments dari snapshot; hapus pengecualian Kasir (K22).
  IF v_snapshot IS NOT NULL AND jsonb_array_length(v_snapshot) > 0 THEN
    FOR v_entry IN SELECT jsonb_array_elements(v_snapshot) LOOP
      v_entry_store := (v_entry->>'store_id')::UUID;
      UPDATE public.employee_branch_assignments
      SET is_active = TRUE
      WHERE employee_id = p_employee_id
        AND store_id = v_entry_store;
    END LOOP;
  END IF;

  UPDATE public.employees
  SET deactivated_branch_snapshot = NULL
  WHERE id = p_employee_id;

  -- Sinkronisasi akses ke semua cabang tugas setelah pemulihan (K22).
  PERFORM public.private_sync_employee_branch_access(p_employee_id);

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.activated', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'is_active', TRUE,
    'user_id', v_target_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.activate_employee_account(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.activate_employee_account(UUID, UUID, UUID)
  TO service_role;

-- ── 7. deactivate_employee_account ─────────────────────────────────────────
-- Versi terakhir: phase2_15:694. Perubahan:
--   - Nonaktifkan store_members di SEMUA cabang (kecuali baris Pemilik).
--   - Cabut sesi perangkat di semua cabang.
DROP FUNCTION IF EXISTS public.deactivate_employee_account(UUID, UUID, UUID);

CREATE FUNCTION public.deactivate_employee_account(
  p_actor       UUID,
  p_employee_id UUID,
  p_store_id    UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_actor_role   TEXT;
  v_snapshot     JSONB;
  v_all_stores   UUID[];
BEGIN
  SELECT e.user_id INTO v_target_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_target_uid IS NOT NULL AND v_target_uid = p_actor THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun diri sendiri'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  v_actor_role := public.private_employee_admin_guard(
    p_store_id, p_actor, v_target_role
  );

  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik tidak dapat dinonaktifkan'
      USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_agg(
    jsonb_build_object('store_id', eba.store_id, 'is_active', eba.is_active)
  ) INTO v_snapshot
  FROM public.employee_branch_assignments eba
  WHERE eba.employee_id = p_employee_id
    AND eba.is_active;

  UPDATE public.employees
  SET is_active = FALSE,
      deactivated_branch_snapshot = COALESCE(v_snapshot, '[]'::jsonb)
  WHERE id = p_employee_id;

  IF v_target_uid IS NOT NULL THEN
    -- Kumpulkan semua cabang yang pernah diberi membership/penugasan (kecuali baris Pemilik).
    SELECT array_agg(DISTINCT store_id) INTO v_all_stores
    FROM (
      SELECT sm.store_id
      FROM public.store_members sm
      WHERE sm.user_id = v_target_uid
        AND sm.role <> 'owner'
        AND NOT EXISTS (
          SELECT 1 FROM public.stores s
          WHERE s.id = sm.store_id AND s.owner_id = v_target_uid
        )
      UNION
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = p_employee_id
        AND NOT EXISTS (
          SELECT 1 FROM public.stores s
          WHERE s.id = eba.store_id AND s.owner_id = v_target_uid
        )
    ) AS target_stores;

    -- Nonaktifkan store_members di SEMUA cabang (kecuali baris Pemilik).
    UPDATE public.store_members sm
    SET is_active = FALSE,
        updated_at = now()
    WHERE sm.user_id = v_target_uid
      AND sm.is_active
      AND sm.role <> 'owner'
      AND NOT EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = sm.store_id AND s.owner_id = v_target_uid
      );
  END IF;

  UPDATE public.employee_branch_assignments
  SET is_active = FALSE
  WHERE employee_id = p_employee_id;

  -- Cabut sesi perangkat di semua cabang.
  IF v_target_uid IS NOT NULL AND array_length(v_all_stores, 1) > 0 THEN
    PERFORM public.private_revoke_user_device_sessions(v_target_uid, v_all_stores);
  END IF;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.deactivated', p_employee_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'target_role', v_target_role,
      'snapshot', v_snapshot
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'is_active', FALSE,
    'user_id', v_target_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.deactivate_employee_account(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_employee_account(UUID, UUID, UUID)
  TO service_role;

-- ── 8. private_device_bind_session ─────────────────────────────────────────
-- Versi terakhir: phase2_16:465. Perubahan: setelah binding sukses, cabut
-- sesi perangkat orang ini di perangkat milik cabang LAIN (K24). Perangkat
-- lain di cabang yang sama tidak disentuh. Respons dan sessions_deleted tetap.
DROP FUNCTION IF EXISTS public.private_device_bind_session(UUID, UUID, UUID);

CREATE FUNCTION public.private_device_bind_session(
  p_device_id  UUID,
  p_user_id    UUID,
  p_session_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted   BOOLEAN;
  v_store_id  UUID;
  v_other_stores UUID[];
BEGIN
  IF p_device_id IS NULL OR p_user_id IS NULL OR p_session_id IS NULL THEN
    RAISE EXCEPTION 'Parameter sesi tidak valid' USING ERRCODE = '23514';
  END IF;

  PERFORM 1 FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF NOT (public.private_device_login_subject(p_device_id, p_user_id)->>'eligible')::BOOLEAN THEN
    RAISE EXCEPTION 'Akun tidak dapat masuk di perangkat ini' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
  VALUES (p_device_id, p_user_id, p_session_id)
  ON CONFLICT (session_id) DO NOTHING;

  IF NOT EXISTS (
    SELECT 1 FROM public.registered_device_sessions rds
    WHERE rds.session_id = p_session_id
      AND rds.device_id = p_device_id
      AND rds.user_id = p_user_id
      AND rds.revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Sesi perangkat tidak valid' USING ERRCODE = '42501';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id, p_session_id);

  UPDATE public.registered_devices
  SET last_used_at = now()
  WHERE id = p_device_id;

  -- K24: Cabut sesi pengguna ini di perangkat milik cabang LAIN.
  SELECT d.store_id INTO v_store_id
  FROM public.registered_devices d
  WHERE d.id = p_device_id;

  SELECT array_agg(DISTINCT d.store_id) INTO v_other_stores
  FROM public.registered_device_sessions rds
  JOIN public.registered_devices d ON d.id = rds.device_id
  WHERE rds.user_id = p_user_id
    AND rds.revoked_at IS NULL
    AND d.revoked_at IS NULL
    AND d.store_id <> v_store_id;

  IF array_length(v_other_stores, 1) > 0 THEN
    v_deleted := v_deleted AND public.private_revoke_user_device_sessions(
      p_user_id, v_other_stores, p_session_id
    );
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

REVOKE ALL ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  TO service_role;

-- ── 9. Backfill K23 ─────────────────────────────────────────────────────────
-- Untuk setiap karyawan internal aktif yang punya eba aktif di cabang selain
-- cabang asal, jalankan sinkronisasi akses. Idempoten. Mencatat jumlah baris
-- store_members yang dibuat/diaktifkan per peran serta baris yang peran
-- sebelumnya berbeda dan ditimpa ke peran cabang asal.
DO $$
DECLARE
  v_emp_id UUID;
  v_summary JSONB;
BEGIN
  SELECT COALESCE(jsonb_agg(row_to_json(s)), '[]'::jsonb)
  INTO v_summary
  FROM (
    WITH home AS (
      SELECT
        e.id AS employee_id,
        e.user_id,
        e.store_id AS home_store_id,
        e.organization_id,
        home_sm.role AS home_role
      FROM public.employees e
      JOIN public.store_members home_sm
        ON home_sm.store_id = e.store_id
       AND home_sm.user_id = e.user_id
      WHERE e.is_active
        AND e.user_id IS NOT NULL
        AND home_sm.role <> 'owner'
        AND NOT EXISTS (
          SELECT 1 FROM public.stores st
          WHERE st.id = e.store_id AND st.owner_id = e.user_id
        )
        AND EXISTS (
          SELECT 1 FROM auth.users u
          WHERE u.id = e.user_id
            AND lower(btrim(u.email)) LIKE '%@etoong.internal'
            AND u.raw_app_meta_data->>'etoong_internal' = 'true'
        )
    ),
    targets AS (
      SELECT
        h.home_role,
        sm.role AS existing_role,
        sm.is_active AS existing_active
      FROM home h
      JOIN public.employee_branch_assignments eba
        ON eba.employee_id = h.employee_id
       AND eba.is_active
       AND eba.store_id <> h.home_store_id
       AND eba.organization_id = h.organization_id
      LEFT JOIN public.store_members sm
        ON sm.store_id = eba.store_id
       AND sm.user_id = h.user_id
      WHERE NOT EXISTS (
        SELECT 1 FROM public.stores st
        WHERE st.id = eba.store_id AND st.owner_id = h.user_id
      )
        AND (sm.role IS NULL OR sm.role <> 'owner')
    )
    SELECT
      home_role AS role,
      count(*) FILTER (
        WHERE existing_role IS NULL OR existing_active IS DISTINCT FROM TRUE
      ) AS created_or_activated,
      count(*) FILTER (
        WHERE existing_role IS NOT NULL AND existing_role IS DISTINCT FROM home_role
      ) AS role_overwritten
    FROM targets
    GROUP BY home_role
    ORDER BY home_role
  ) AS s;

  FOR v_emp_id IN
    SELECT DISTINCT eba.employee_id
    FROM public.employee_branch_assignments eba
    JOIN public.employees e ON e.id = eba.employee_id
    WHERE eba.is_active
      AND e.is_active
      AND e.user_id IS NOT NULL
      AND eba.store_id <> e.store_id
      AND EXISTS (
        SELECT 1 FROM auth.users u
        WHERE u.id = e.user_id
          AND lower(btrim(u.email)) LIKE '%@etoong.internal'
          AND u.raw_app_meta_data->>'etoong_internal' = 'true'
      )
  LOOP
    PERFORM public.private_sync_employee_branch_access(v_emp_id);
  END LOOP;

  RAISE NOTICE 'Backfill K23 per peran: %', v_summary;
END;
$$;
