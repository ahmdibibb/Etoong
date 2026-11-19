-- PK-06b Fase A: Karyawan Tanpa Email â€” Employee Accounts
-- Menutup: P-05, P-06, S-05, S-13, D-05
-- Bergantung pada: phase2_12_pin_server_side, phase2_14_role_enforcement
--
-- Satu file, idempoten: seluruh DDL memakai CREATE OR REPLACE / ADD COLUMN IF NOT EXISTS /
-- ON CONFLICT DO NOTHING. Preflight menolak jika prasyarat tidak terpenuhi.

-- 1. Preflight
DO $$
BEGIN
  IF to_regprocedure('public.private_has_store_permission(uuid,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_has_store_permission tidak ada (prasyarat phase2_07)';
  END IF;

  IF to_regprocedure('public.private_store_role_of(uuid,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_store_role_of tidak ada (prasyarat phase2_07)';
  END IF;

  IF to_regprocedure('public.private_check_pin(text,uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_check_pin tidak ada (prasyarat phase2_12)';
  END IF;

  IF to_regprocedure('public.private_consume_pin_proof(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_consume_pin_proof tidak ada (prasyarat phase2_12)';
  END IF;

  IF to_regprocedure('public.employee_clock_in(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: employee_clock_in tidak ada (prasyarat phase2_12)';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'employees'
      AND column_name = 'pin_hash'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: employees.pin_hash tidak ada (prasyarat phase5_employees)';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'user_pins'
      AND column_name = 'must_change'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: user_pins.must_change tidak ada (prasyarat phase2_12)';
  END IF;
END;
$$;

-- 2. Kolom baru pada employees

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS user_id UUID
    UNIQUE
    REFERENCES auth.users(id) ON DELETE SET NULL;

-- Karyawan yang sudah ditautkan ke akun tidak lagi memakai employees.pin_hash
ALTER TABLE public.employees
  ALTER COLUMN pin_hash DROP NOT NULL;

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS deactivated_branch_snapshot JSONB;

-- 3. S-05: Keamanan email profiles
-- Phase0 memberi: GRANT UPDATE (full_name, email) ON public.profiles TO authenticated.
-- S-05 mencabut akses UPDATE kolom email: authenticated hanya boleh UPDATE full_name.
REVOKE UPDATE (email) ON public.profiles FROM authenticated;

-- Indeks unik partial lower(email): mencegah duplikat case-insensitive.
CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_email_unique
  ON public.profiles (lower(btrim(email)))
  WHERE email IS NOT NULL AND email <> '';

-- 4. handle_new_user: AND bukan OR
-- Akun internal harus memenuhi DUA syarat (AND):
--   - raw_user_meta_data->>'etoong_internal' = 'true' (penanda meta)
--   - email berakhiran @etoong.internal (domain dikontrol server)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
BEGIN
  -- Selalu buat profil (upsert).
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.email, '')
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
        email     = COALESCE(EXCLUDED.email, profiles.email);

  -- Akun internal: lewati bootstrap toko.
  -- WAJIB keduanya terpenuhi (AND): penanda meta DAN domain @etoong.internal.
  IF lower(COALESCE(NEW.raw_user_meta_data->>'etoong_internal', 'false')) = 'true'
     AND lower(COALESCE(NEW.email, '')) LIKE '%@etoong.internal'
  THEN
    RETURN NEW;
  END IF;

  -- Bootstrap toko untuk akun biasa (tidak berubah).
  INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
  VALUES (NEW.id, 'Toko baru', NEW.id, FALSE, 'needs_business_type')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id AND store_id IS NULL;

  RETURN NEW;
END;
$$;

-- 5. upsert_store_member: pesan error seragam (S-13 Opsi B)
-- Fungsi tetap aktif untuk akun email yang sudah ada. Pensiun di PK-06c.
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

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1
    FROM public.store_members sm
    WHERE sm.user_id = v_user
      AND sm.store_id <> v_store
      AND sm.role = 'cashier'
      AND sm.is_active
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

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

-- 6. employee_clock_in/out: routing PIN via user_id (Â§9.1)
-- Routing:
--   - user_id IS NULL: karyawan lama â†’ private_check_pin('employee', employees.id, pin)
--   - user_id IS NOT NULL: karyawan ditautkan â†’ private_check_pin('account', user_id, pin)
-- must_change_pin = user_pins.must_change OR employees.pin_must_change

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
  v_user_id UUID;
  v_pin_must_change BOOLEAN;
  v_account_must_change BOOLEAN;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.user_id, e.user_id IS NULL AND e.pin_must_change
  INTO v_user_id, v_pin_must_change
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND e.organization_id = v_org
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    v_check := public.private_check_pin('account', v_user_id, p_pin);
  ELSE
    v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  END IF;

  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  IF v_user_id IS NOT NULL THEN
    SELECT up.must_change INTO v_account_must_change
    FROM public.user_pins up
    WHERE up.user_id = v_user_id;
  ELSE
    v_account_must_change := FALSE;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing
      || jsonb_build_object(
           'ok', TRUE,
           'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
         );
  END IF;

  INSERT INTO public.attendance_records
    (employee_id, store_id, organization_id, clock_in, date, status)
  VALUES (p_employee_id, v_store, v_org, now(), v_today, 'Hadir')
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result
    || jsonb_build_object(
         'ok', TRUE,
         'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
       );
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_result JSONB;
  v_user_id UUID;
  v_pin_must_change BOOLEAN;
  v_account_must_change BOOLEAN;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.user_id, e.user_id IS NULL AND e.pin_must_change
  INTO v_user_id, v_pin_must_change
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND e.organization_id = v_org
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    v_check := public.private_check_pin('account', v_user_id, p_pin);
  ELSE
    v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  END IF;

  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Belum absen masuk, bukan cabang ini, atau sudah clock out'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    SELECT up.must_change INTO v_account_must_change
    FROM public.user_pins up
    WHERE up.user_id = v_user_id;
  ELSE
    v_account_must_change := FALSE;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  RETURN v_result
    || jsonb_build_object(
         'ok', TRUE,
         'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
       );
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_in(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID, TEXT) TO authenticated;

-- 7. RPC khusus service_role
-- Semua fungsi di bagian ini: REVOKE dari PUBLIC/anon/authenticated,
-- GRANT hanya ke service_role. auth.uid() selalu NULL saat service role
-- memanggil, sehingga izin diperiksa via private_has_store_permission(p_actor).

-- â”€â”€â”€ 7.0 guard bersama izin staf + batas D-08 â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Mengembalikan peran actor. Dipakai create/deactivate/activate/link/ubah akses
-- supaya pesan galat dan batas peran tidak berbeda antar jalur.
CREATE OR REPLACE FUNCTION public.private_employee_admin_guard(
  p_store_id    UUID,
  p_actor       UUID,
  p_target_role TEXT DEFAULT NULL,
  p_new_role    TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  IF NOT public.private_has_store_permission(p_store_id, 'staff.manage', p_actor) THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  v_actor_role := public.private_store_role_of(p_store_id, p_actor);

  IF v_actor_role = 'manager'
     AND (p_target_role IN ('manager', 'owner') OR p_new_role IN ('manager', 'owner')) THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola akun Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_actor_role;
END;
$$;

REVOKE ALL ON FUNCTION public.private_employee_admin_guard(UUID, UUID, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.authorize_employee_creation(
  p_actor UUID, p_store_id UUID, p_role TEXT
)
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  PERFORM public.private_employee_admin_guard(
    p_store_id, p_actor, NULL, lower(btrim(p_role))
  );
END;
$$;

REVOKE ALL ON FUNCTION public.authorize_employee_creation(UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.authorize_employee_creation(UUID, UUID, TEXT)
  TO service_role;

-- â”€â”€â”€ 7a. check_employee_exists â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Helper idempotensi untuk EF: cek apakah employees.user_id sudah terisi.
CREATE OR REPLACE FUNCTION public.check_employee_exists(
  p_employee_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.employees
    WHERE id = p_employee_id AND user_id IS NOT NULL
  );
$$;

REVOKE ALL ON FUNCTION public.check_employee_exists(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_employee_exists(UUID) TO service_role;

-- â”€â”€â”€ 7b. find_internal_user_by_email â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Helper idempotensi: cari auth user orphan berdasarkan email sintetis.
-- Verifikasi penanda internal (app_metadata->>'etoong_internal' = 'true').
CREATE OR REPLACE FUNCTION public.find_internal_user_by_email(
  p_email TEXT
)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT jsonb_build_object(
    'user_id', u.id,
    'is_internal', (u.raw_app_meta_data->>'etoong_internal')::text = 'true'
  )
  FROM auth.users u
  WHERE lower(btrim(u.email)) = lower(btrim(p_email))
    AND (u.raw_app_meta_data->>'etoong_internal')::text = 'true'
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.find_internal_user_by_email(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.find_internal_user_by_email(TEXT) TO service_role;

-- â”€â”€â”€ 7c. create_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Dipanggil oleh EF create-employee setelah admin.createUser berhasil.
-- Satu transaksi: validasi â†’ konsumsi bukti PIN â†’ data.
CREATE OR REPLACE FUNCTION public.create_employee_account(
  p_actor          UUID,     -- auth.uid() pemanggil dari EF
  p_store_id       UUID,
  p_name           TEXT,
  p_role           TEXT,
  p_employee_id    UUID,     -- kunci idempotensi; digenerate EF sebelum createUser
  p_auth_user_id   UUID,     -- user_id dari admin.createUser
  p_initial_pin_hash TEXT    -- bcrypt hash PIN awal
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
  v_actor_role   TEXT;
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

  -- Idempotensi: cek apakah employee_id sudah ada
  SELECT e.user_id INTO v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    -- Replay sukses: kembalikan data yang ada tanpa mengonsumsi bukti PIN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', true,
      'idempotent', true
    );
  END IF;

  -- Guard Kasir satu cabang (D-08)
  IF v_role = 'cashier' AND EXISTS (
    SELECT 1 FROM public.store_members sm
    WHERE sm.user_id = p_auth_user_id
      AND sm.role = 'cashier'
      AND sm.is_active
      AND sm.store_id <> p_store_id
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  -- Konsumsi bukti reset_pin SETELAH semua validasi yang bisa menolak,
  -- SEBELUM perubahan data, dalam transaksi yang sama.
  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  -- Update profil (handle_new_user sudah INSERT saat createUser)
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

  INSERT INTO public.employees (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, TRUE, NULL)
  ON CONFLICT (id) DO UPDATE
    SET user_id       = p_auth_user_id,
        name          = v_name,
        pin_must_change = TRUE,
        pin_hash      = NULL;

  -- PIN awal dengan must_change=true
  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (p_auth_user_id, p_initial_pin_hash, TRUE)
  ON CONFLICT (user_id) DO NOTHING;

  -- Branch assignment awal (cabang utama)
  INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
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
    'must_change_pin', true
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT)
  TO service_role;

-- â”€â”€â”€ 7d. deactivate_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
CREATE OR REPLACE FUNCTION public.deactivate_employee_account(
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
BEGIN
  -- Ambil user_id target dulu (diperlukan untuk cek diri sendiri)
  SELECT e.user_id INTO v_target_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  -- Cek diri sendiri SEBELUM cek izin (agar pesan lebih spesifik)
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

  -- Owner tidak bisa dinonaktifkan
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik tidak dapat dinonaktifkan'
      USING ERRCODE = '42501';
  END IF;

  -- Ambil snapshot branch aktif sebelum nonaktif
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
    UPDATE public.store_members
    SET is_active = FALSE,
        updated_at = now()
    WHERE user_id = v_target_uid
      AND store_id = p_store_id;
  END IF;

  UPDATE public.employee_branch_assignments
  SET is_active = FALSE
  WHERE employee_id = p_employee_id;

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

-- â”€â”€â”€ 7e. activate_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
CREATE OR REPLACE FUNCTION public.activate_employee_account(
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

  -- Ambil data target
  SELECT e.user_id, e.deactivated_branch_snapshot
  INTO v_target_uid, v_snapshot
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  -- Ambil role target dari store_members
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

  -- Pulihkan branch assignments dari snapshot
  -- Hanya yang ada di snapshot; cek aturan Kasir satu cabang
  IF v_snapshot IS NOT NULL AND jsonb_array_length(v_snapshot) > 0 THEN
    FOR v_entry IN SELECT jsonb_array_elements(v_snapshot) LOOP
      v_entry_store := (v_entry->>'store_id')::UUID;

      -- Aturan Kasir satu cabang: skip jika sudah aktif di cabang lain
      IF v_target_role = 'cashier' AND EXISTS (
        SELECT 1 FROM public.store_members sm2
        WHERE sm2.user_id = v_target_uid
          AND sm2.role = 'cashier'
          AND sm2.is_active
          AND sm2.store_id <> v_entry_store
      ) THEN
        CONTINUE;
      END IF;

      UPDATE public.employee_branch_assignments
      SET is_active = TRUE
      WHERE employee_id = p_employee_id
        AND store_id = v_entry_store;
    END LOOP;
  END IF;

  UPDATE public.employees
  SET deactivated_branch_snapshot = NULL
  WHERE id = p_employee_id;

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

-- â”€â”€â”€ 7f. link_employee_account (migrate-employee) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Tautkan karyawan lama ke akun Auth baru.
-- Konsumsi bukti reset_pin, NULL-kan pin_hash lama, insert user_pins.
-- Izin diperiksa SEBELUM baris employees dibaca atau status tautan dikembalikan.
DROP FUNCTION IF EXISTS public.link_employee_account(UUID, UUID, UUID, TEXT);

CREATE OR REPLACE FUNCTION public.link_employee_account(
  p_actor        UUID,
  p_employee_id  UUID,
  p_auth_user_id UUID,
  p_pin_hash     TEXT,   -- bcrypt hash PIN baru dari aktor
  p_store_id     UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_emp_name   TEXT;
  v_store_id   UUID;
  v_org        UUID;
  v_existing_uid UUID;
  v_actor_role TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.organization_id, e.user_id
  INTO v_emp_name, v_store_id, v_org, v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_store_id IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_existing_uid IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_existing_uid),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_existing_uid)
      )
    );
    RETURN jsonb_build_object('already_linked', TRUE, 'employee_id', p_employee_id);
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_emp_name
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store_id, p_auth_user_id, 'staff', TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  -- Tautkan user_id, NULL-kan pin_hash lama
  UPDATE public.employees
  SET user_id       = p_auth_user_id,
      pin_hash      = NULL,
      pin_must_change = FALSE
  WHERE id = p_employee_id;

  -- PIN baru dengan must_change=true
  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (p_auth_user_id, p_pin_hash, TRUE)
  ON CONFLICT (user_id) DO UPDATE
    SET pin_hash    = EXCLUDED.pin_hash,
        must_change = TRUE,
        updated_at  = now();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    v_store_id, p_actor, 'employee.linked', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role, 'auth_user_id', p_auth_user_id)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'linked', TRUE,
    'must_change_pin', TRUE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.link_employee_account(UUID, UUID, UUID, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_employee_account(UUID, UUID, UUID, TEXT, UUID)
  TO service_role;

-- â”€â”€â”€ 7g. employee_link_state â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Satu RPC untuk migrate-employee: izin diperiksa dulu, baru membaca karyawan.
CREATE OR REPLACE FUNCTION public.employee_link_state(
  p_actor       UUID,
  p_store_id    UUID,
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name    TEXT;
  v_store   UUID;
  v_user_id UUID;
BEGIN
  PERFORM public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.user_id
  INTO v_name, v_store, v_user_id
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF NOT FOUND OR v_store IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_user_id),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_user_id)
      )
    );
  END IF;

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'already_linked', v_user_id IS NOT NULL
  );
END;
$$;

REVOKE ALL ON FUNCTION public.employee_link_state(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_link_state(UUID, UUID, UUID)
  TO service_role;

-- â”€â”€â”€ 7h. update_employee_access â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- RPC authenticated: ubah peran + cabang aktif akun internal dalam satu
-- transaksi. Cabang memakai assign_employee_branch; peran ditulis langsung
-- karena assign_employee_branch tidak menyentuh store_members.
CREATE OR REPLACE FUNCTION public.update_employee_access(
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

  IF COALESCE(v_new_role, v_target_role) = 'cashier' AND (
    SELECT count(*)
    FROM (
      SELECT unnest(v_active) AS store_id
      UNION
      SELECT sm.store_id
      FROM public.store_members sm
      WHERE sm.user_id = v_target_uid AND sm.role = 'cashier' AND sm.is_active
    ) AS cashier_branches
  ) > 1 THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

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

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, v_actor, 'employee.access_updated', p_employee_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'target_role', v_target_role,
      'role', COALESCE(v_new_role, v_target_role),
      'branch_ids', COALESCE(to_jsonb(v_active), '[]'::jsonb)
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

-- 8. RPC authenticated: list_team_members, list_employees_for_attendance

-- â”€â”€â”€ 8a. list_team_members â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Menggabungkan tiga sumber:
--   (a) store_members dengan employees row yang sudah ditautkan
--   (b) store_members tanpa employees row (akun email lama yang belum di-migrate)
--   (c) employees dengan user_id IS NULL (karyawan lama belum ditautkan)
-- Nama selalu dari employees.name jika ada, atau profiles.full_name untuk akun email.
-- Email sintetis tidak pernah dikembalikan.
CREATE OR REPLACE FUNCTION public.list_team_members(p_store_id UUID)
RETURNS TABLE (
  employee_id  UUID,
  user_id      UUID,
  name         TEXT,
  role         TEXT,
  branch_names TEXT[],
  branch_ids   UUID[],
  is_active    BOOLEAN,
  status       TEXT,
  is_internal  BOOLEAN,
  has_account  BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.has_store_permission(p_store_id, 'staff.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  -- Sumber (a): store_members yang punya employees row (akun internal/ditautkan)
  SELECT
    e.id                                    AS employee_id,
    e.user_id                               AS user_id,
    e.name                                  AS name,
    sm.role                                 AS role,
    ARRAY(
      SELECT s.name
      FROM public.employee_branch_assignments eba
      JOIN public.stores s ON s.id = eba.store_id
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_names,
    ARRAY(
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_ids,
    e.is_active                             AS is_active,
    CASE
      WHEN NOT e.is_active                              THEN 'inactive'
      WHEN up.locked_until > now()                       THEN 'locked'
      WHEN up.must_change                               THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    -- is_internal: email berakhiran @etoong.internal
    lower(COALESCE(p.email, '')) LIKE '%@etoong.internal' AS is_internal,
    TRUE                                    AS has_account
  FROM public.store_members sm
  JOIN public.employees e ON e.user_id = sm.user_id
  JOIN public.profiles p ON p.id = sm.user_id
  LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
  WHERE sm.store_id = p_store_id
    AND e.user_id IS NOT NULL

  UNION ALL

  -- Sumber (b): store_members tanpa employees row (akun email belum di-migrate)
  SELECT
    NULL::UUID                              AS employee_id,
    sm.user_id                              AS user_id,
    p.full_name                             AS name,
    sm.role                                 AS role,
    ARRAY[]::TEXT[]                         AS branch_names,
    ARRAY[]::UUID[]                         AS branch_ids,
    sm.is_active                            AS is_active,
    CASE
      WHEN NOT sm.is_active                             THEN 'inactive'
      WHEN up.locked_until IS NOT NULL AND up.locked_until > now() THEN 'locked'
      WHEN COALESCE(up.must_change, FALSE)              THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    FALSE                                   AS is_internal,
    TRUE                                    AS has_account
  FROM public.store_members sm
  JOIN public.profiles p ON p.id = sm.user_id
  LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
  WHERE sm.store_id = p_store_id
    AND NOT EXISTS (
      SELECT 1 FROM public.employees e2
      WHERE e2.user_id = sm.user_id
    )

  UNION ALL

  -- Sumber (c): karyawan lama belum ditautkan (user_id IS NULL)
  SELECT
    e.id                                    AS employee_id,
    NULL::UUID                              AS user_id,
    e.name                                  AS name,
    NULL::TEXT                              AS role,
    ARRAY(
      SELECT s.name
      FROM public.employee_branch_assignments eba
      JOIN public.stores s ON s.id = eba.store_id
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_names,
    ARRAY(
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_ids,
    e.is_active                             AS is_active,
    CASE
      WHEN NOT e.is_active                                  THEN 'inactive'
      WHEN e.pin_locked_until IS NOT NULL AND e.pin_locked_until > now() THEN 'locked'
      WHEN e.pin_must_change                                THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    FALSE                                   AS is_internal,
    FALSE                                   AS has_account
  FROM public.employees e
  WHERE e.user_id IS NULL
    AND (e.store_id = p_store_id OR EXISTS (
      SELECT 1 FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.store_id = p_store_id
    ))

  ORDER BY name;
END;
$$;

REVOKE ALL ON FUNCTION public.list_team_members(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_team_members(UUID) TO authenticated;

-- â”€â”€â”€ 8b. list_employees_for_attendance â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Dipakai layar absensi. Izin: attendance.view atau attendance.clock.
CREATE OR REPLACE FUNCTION public.list_employees_for_attendance(
  p_store_id UUID DEFAULT public.current_store_id()
)
RETURNS TABLE (
  employee_id    UUID,
  name           TEXT,
  is_active      BOOLEAN,
  has_account    BOOLEAN,
  pin_locked_until TIMESTAMPTZ,
  created_at     TIMESTAMPTZ,
  store_id       UUID,
  organization_id UUID
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT (
    public.has_store_permission(p_store_id, 'attendance.view')
    OR public.has_store_permission(p_store_id, 'attendance.clock')
  ) THEN
    RAISE EXCEPTION 'Akses ditolak'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    e.id          AS employee_id,
    e.name        AS name,
    e.is_active   AS is_active,
    (e.user_id IS NOT NULL) AS has_account,
    CASE
      WHEN e.user_id IS NOT NULL THEN
        (SELECT up.locked_until FROM public.user_pins up WHERE up.user_id = e.user_id)
      ELSE
        e.pin_locked_until
    END           AS pin_locked_until,
    e.created_at  AS created_at,
    e.store_id    AS store_id,
    e.organization_id AS organization_id
  FROM public.employees e
  WHERE e.is_active
    AND (
      e.store_id = p_store_id
      OR EXISTS (
        SELECT 1 FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.store_id = p_store_id AND eba.is_active
      )
    )
  ORDER BY e.name;
END;
$$;

REVOKE ALL ON FUNCTION public.list_employees_for_attendance(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_employees_for_attendance(UUID) TO authenticated;
