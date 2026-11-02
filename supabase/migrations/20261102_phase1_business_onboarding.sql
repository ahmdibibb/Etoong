-- Phase 1: business onboarding state machine and safe legacy backfill.
-- Additive migration. Test on staging before applying to production.

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS business_type TEXT,
  ADD COLUMN IF NOT EXISTS years_in_business TEXT,
  ADD COLUMN IF NOT EXISTS onboarding_state TEXT NOT NULL DEFAULT 'needs_business_type',
  ADD COLUMN IF NOT EXISTS onboarding_completed_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_business_type_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_business_type_check
      CHECK (business_type IS NULL OR business_type IN (
        'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
      ));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_onboarding_state_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_onboarding_state_check
      CHECK (onboarding_state IN (
        'needs_business_type',
        'needs_business_profile',
        'needs_initial_sync',
        'ready'
      ));
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_stores_onboarding_state
  ON public.stores(onboarding_state);

-- Keep unresolved legacy accounts visible to administrators without exposing
-- repair metadata through the public API.
CREATE TABLE IF NOT EXISTS public.legacy_account_repair_issues (
  auth_user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  profile_store_id UUID,
  candidate_store_ids UUID[] NOT NULL DEFAULT ARRAY[]::UUID[],
  operational_store_ids UUID[] NOT NULL DEFAULT ARRAY[]::UUID[],
  operational_row_count BIGINT NOT NULL DEFAULT 0,
  detected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.legacy_account_repair_issues ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.legacy_account_repair_issues FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.legacy_account_repair_issues TO service_role;

-- Repair legacy account ownership before deciding whether the onboarding
-- wizard is complete. Existing operational rows are never moved here.
DO $$
DECLARE
  v_user RECORD;
  v_profile_store UUID;
  v_linked_owner UUID;
  v_owned_store_ids UUID[];
  v_operational_store_ids UUID[];
  v_operational_row_count BIGINT;
  v_target_store UUID;
BEGIN
  FOR v_user IN
    SELECT id, email, raw_user_meta_data
    FROM auth.users
    ORDER BY id
  LOOP
    INSERT INTO public.profiles (id, full_name, email)
    VALUES (
      v_user.id,
      COALESCE(v_user.raw_user_meta_data->>'full_name', ''),
      COALESCE(v_user.email, '')
    )
    ON CONFLICT (id) DO UPDATE
    SET full_name = CASE
          WHEN NULLIF(btrim(public.profiles.full_name), '') IS NULL
            THEN EXCLUDED.full_name
          ELSE public.profiles.full_name
        END,
        email = CASE
          WHEN NULLIF(btrim(public.profiles.email), '') IS NULL
            THEN EXCLUDED.email
          ELSE public.profiles.email
        END;

    v_target_store := NULL;
    v_linked_owner := NULL;
    v_owned_store_ids := ARRAY[]::UUID[];
    v_operational_store_ids := ARRAY[]::UUID[];
    v_operational_row_count := 0;

    SELECT p.store_id
    INTO v_profile_store
    FROM public.profiles p
    WHERE p.id = v_user.id;

    IF v_profile_store IS NOT NULL THEN
      SELECT s.owner_id
      INTO v_linked_owner
      FROM public.stores s
      WHERE s.id = v_profile_store;

      IF NOT FOUND THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'profile_store_missing', v_profile_store,
          ARRAY[]::UUID[], ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      ELSIF v_linked_owner IS NULL OR v_linked_owner = v_user.id THEN
        UPDATE public.stores
        SET owner_id = v_user.id
        WHERE id = v_profile_store AND owner_id IS NULL;
        v_target_store := v_profile_store;
      ELSE
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'profile_store_owned_by_another', v_profile_store,
          ARRAY[v_profile_store], ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      END IF;
    END IF;

    IF v_target_store IS NULL THEN
      SELECT COALESCE(array_agg(s.id ORDER BY s.id), ARRAY[]::UUID[])
      INTO v_owned_store_ids
      FROM public.stores s
      WHERE s.owner_id = v_user.id;

      IF cardinality(v_owned_store_ids) = 1 THEN
        v_target_store := v_owned_store_ids[1];
      ELSIF cardinality(v_owned_store_ids) > 1 THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'multiple_owned_stores', v_profile_store,
          v_owned_store_ids, ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      ELSE
        SELECT s.owner_id
        INTO v_linked_owner
        FROM public.stores s
        WHERE s.id = v_user.id;

        IF FOUND THEN
          IF v_linked_owner IS NULL THEN
            UPDATE public.stores
            SET owner_id = v_user.id
            WHERE id = v_user.id AND owner_id IS NULL;
            v_target_store := v_user.id;
          ELSE
            INSERT INTO public.legacy_account_repair_issues (
              auth_user_id, reason, profile_store_id, candidate_store_ids,
              operational_store_ids, operational_row_count, last_seen_at
            )
            VALUES (
              v_user.id, 'legacy_store_owned_by_another', v_profile_store,
              ARRAY[v_user.id], ARRAY[]::UUID[], 0, NOW()
            )
            ON CONFLICT (auth_user_id) DO UPDATE
            SET reason = EXCLUDED.reason,
                profile_store_id = EXCLUDED.profile_store_id,
                candidate_store_ids = EXCLUDED.candidate_store_ids,
                operational_store_ids = EXCLUDED.operational_store_ids,
                operational_row_count = EXCLUDED.operational_row_count,
                last_seen_at = NOW();
            CONTINUE;
          END IF;
        END IF;
      END IF;
    END IF;

    IF v_target_store IS NULL THEN
      SELECT
        COALESCE(
          array_agg(DISTINCT rows.store_id ORDER BY rows.store_id)
            FILTER (WHERE rows.store_id IS NOT NULL),
          ARRAY[]::UUID[]
        ),
        count(*)
      INTO v_operational_store_ids, v_operational_row_count
      FROM (
        SELECT p.store_id
        FROM public.products p
        WHERE p.created_by = v_user.id
        UNION ALL
        SELECT t.store_id
        FROM public.transactions t
        WHERE t.cashier_id = v_user.id
      ) AS rows;

      IF v_operational_row_count > 0 THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'operational_data_without_owned_store', v_profile_store,
          ARRAY[]::UUID[], v_operational_store_ids,
          v_operational_row_count, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      END IF;

      INSERT INTO public.stores (
        id, name, owner_id, inventory_enabled, onboarding_state
      )
      VALUES (
        v_user.id, 'Toko baru', v_user.id, FALSE, 'needs_business_type'
      );
      v_target_store := v_user.id;
    END IF;

    UPDATE public.profiles
    SET store_id = v_target_store
    WHERE id = v_user.id
      AND store_id IS DISTINCT FROM v_target_store;

    DELETE FROM public.legacy_account_repair_issues
    WHERE auth_user_id = v_user.id;
  END LOOP;
END
$$;

-- Preserve active legacy stores. A store is considered established only when
-- it has operational data or business contact details. Empty accounts resume
-- the new wizard instead of being marked ready from the old owner-name value.
UPDATE public.stores s
SET business_type = COALESCE(s.business_type, 'other'),
    onboarding_state = 'ready',
    onboarding_completed_at = COALESCE(s.onboarding_completed_at, NOW())
WHERE s.onboarding_state <> 'ready'
  AND (
    NULLIF(btrim(COALESCE(s.address, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(s.phone, '')), '') IS NOT NULL
    OR EXISTS (SELECT 1 FROM public.products p WHERE p.store_id = s.id)
    OR EXISTS (SELECT 1 FROM public.transactions t WHERE t.store_id = s.id)
  );

-- New accounts keep personal and business identity separate.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.email, '')
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
        email = COALESCE(EXCLUDED.email, profiles.email);

  INSERT INTO public.stores (
    id, name, owner_id, inventory_enabled, onboarding_state
  )
  VALUES (NEW.id, 'Toko baru', NEW.id, FALSE, 'needs_business_type')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id AND store_id IS NULL;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

CREATE OR REPLACE FUNCTION public.assert_verified_owner()
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_store UUID;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_uid AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi';
  END IF;
  SELECT p.store_id INTO v_store
  FROM public.profiles p
  WHERE p.id = v_uid;
  IF v_store IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = v_store AND s.owner_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Toko tidak ditemukan';
  END IF;
  RETURN v_store;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_result JSONB;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Tidak terautentikasi'; END IF;
  PERFORM public.assert_verified_owner();
  SELECT jsonb_build_object(
    'profile_id', p.id,
    'full_name', p.full_name,
    'email', p.email,
    'store_id', s.id,
    'store_name', s.name,
    'business_type', s.business_type,
    'address', s.address,
    'phone', s.phone,
    'years_in_business', s.years_in_business,
    'onboarding_state', s.onboarding_state,
    'onboarding_completed_at', s.onboarding_completed_at
  ) INTO v_result
  FROM public.profiles p
  JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid AND s.owner_id = v_uid;
  IF v_result IS NULL THEN RAISE EXCEPTION 'Profil usaha tidak ditemukan'; END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_business_type(p_business_type TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN RAISE EXCEPTION 'Jenis usaha tidak valid'; END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai';
  END IF;
  UPDATE public.stores
  SET business_type = p_business_type,
      onboarding_state = 'needs_business_profile',
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

CREATE OR REPLACE FUNCTION public.save_business_profile(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_years_in_business TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama usaha wajib diisi';
  END IF;
  IF (SELECT business_type FROM public.stores WHERE id = v_store) IS NULL THEN
    RAISE EXCEPTION 'Pilih jenis usaha terlebih dahulu';
  END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai';
  END IF;
  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      years_in_business = NULLIF(btrim(COALESCE(p_years_in_business, '')), ''),
      onboarding_state = 'needs_initial_sync',
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.stores
    WHERE id = v_store
      AND business_type IS NOT NULL
      AND NULLIF(btrim(name), '') IS NOT NULL
      AND onboarding_state IN ('needs_initial_sync', 'ready')
  ) THEN RAISE EXCEPTION 'Profil usaha belum lengkap'; END IF;
  UPDATE public.stores
  SET onboarding_state = 'ready',
      onboarding_completed_at = COALESCE(onboarding_completed_at, NOW()),
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

REVOKE ALL ON FUNCTION public.assert_verified_owner() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_business_onboarding() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_business_type(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_business_profile(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_business_onboarding() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_business_onboarding() TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_business_type(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_business_profile(TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_business_onboarding() TO authenticated;

-- Onboarding fields can only change through the validated RPC functions.
REVOKE UPDATE ON public.stores FROM authenticated;
GRANT UPDATE (
  name, address, phone, tax_enabled, tax_rate, inventory_enabled, updated_at
) ON public.stores TO authenticated;

