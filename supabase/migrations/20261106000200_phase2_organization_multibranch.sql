-- Phase 2: organization layer above existing stores (stores remain branches).
-- Additive and forward-only. No operational store_id is rewritten.

CREATE TABLE IF NOT EXISTS public.organizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  created_by UUID REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT organizations_name_not_blank CHECK (btrim(name) <> '')
);

CREATE TABLE IF NOT EXISTS public.organization_members (
  organization_id UUID NOT NULL
    REFERENCES public.organizations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  PRIMARY KEY (organization_id, user_id),
  CONSTRAINT organization_members_role_check
    CHECK (role IN ('owner', 'admin', 'member'))
);

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS public.organization_backfill_issues (
  store_id UUID PRIMARY KEY REFERENCES public.stores(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  detected_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_stores_organization_active
  ON public.stores (organization_id, is_active, name);
CREATE INDEX IF NOT EXISTS idx_organization_members_user_active
  ON public.organization_members (user_id, organization_id)
  WHERE is_active;

-- Deterministic legacy mapping: one default organization per store owner.
-- The earliest branch supplies the initial organization display name.
INSERT INTO public.organizations (id, name, created_by)
SELECT DISTINCT ON (s.owner_id)
  s.owner_id,
  COALESCE(NULLIF(btrim(s.name), ''), 'Organisasi'),
  s.owner_id
FROM public.stores s
JOIN public.profiles p ON p.id = s.owner_id
WHERE s.owner_id IS NOT NULL
ORDER BY s.owner_id, s.created_at, s.id
ON CONFLICT (id) DO NOTHING;

UPDATE public.stores s
SET organization_id = s.owner_id
WHERE s.organization_id IS NULL
  AND s.owner_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.organizations o WHERE o.id = s.owner_id
  );

INSERT INTO public.organization_members (
  organization_id,
  user_id,
  role,
  is_active
)
SELECT DISTINCT s.organization_id, s.owner_id, 'owner', TRUE
FROM public.stores s
WHERE s.organization_id IS NOT NULL
  AND s.owner_id IS NOT NULL
ON CONFLICT (organization_id, user_id) DO UPDATE
SET role = 'owner',
    is_active = TRUE,
    updated_at = timezone('utc'::text, now());

INSERT INTO public.organization_backfill_issues (store_id, reason)
SELECT s.id, 'missing_owner'
FROM public.stores s
WHERE s.owner_id IS NULL
  AND s.organization_id IS NULL
ON CONFLICT (store_id) DO UPDATE
SET reason = EXCLUDED.reason,
    last_seen_at = timezone('utc'::text, now());

-- Organization and branch authorization helpers. Client identifiers are
-- lookup inputs only; authenticated membership remains the proof of access.
CREATE OR REPLACE FUNCTION public.organization_role_of(
  p_organization_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT om.role
  FROM public.organization_members om
  WHERE om.organization_id = p_organization_id
    AND om.user_id = COALESCE(p_user_id, auth.uid())
    AND om.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.can_access_store(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.stores s
    CROSS JOIN actor a
    WHERE s.id = p_store_id
      AND s.is_active
      AND a.uid IS NOT NULL
      AND (
        s.owner_id = a.uid
        OR EXISTS (
          SELECT 1
          FROM public.organization_members om
          WHERE om.organization_id = s.organization_id
            AND om.user_id = a.uid
            AND om.is_active
            AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1
          FROM public.store_members sm
          WHERE sm.store_id = s.id
            AND sm.user_id = a.uid
            AND sm.is_active
        )
      )
  ), FALSE);
$$;

-- Every existing store-scoped policy now rejects stale, revoked, or inactive
-- profile pointers without requiring a rewrite of every operational table.
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT p.store_id
  FROM public.profiles p
  WHERE p.id = auth.uid()
    AND public.can_access_store(p.store_id, p.id);
$$;

CREATE OR REPLACE FUNCTION public.store_role_of(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT CASE
    WHEN a.uid IS NULL OR NOT s.is_active THEN NULL
    WHEN s.owner_id = a.uid THEN 'owner'
    WHEN EXISTS (
      SELECT 1 FROM public.organization_members om
      WHERE om.organization_id = s.organization_id
        AND om.user_id = a.uid
        AND om.is_active
        AND om.role IN ('owner', 'admin')
    ) THEN 'owner'
    ELSE (
      SELECT sm.role
      FROM public.store_members sm
      WHERE sm.store_id = s.id
        AND sm.user_id = a.uid
        AND sm.is_active
      LIMIT 1
    )
  END
  FROM public.stores s
  CROSS JOIN actor a
  WHERE s.id = p_store_id;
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
SET search_path = pg_catalog, public
AS $$
  WITH effective_role AS (
    SELECT public.store_role_of(p_store_id, COALESCE(p_user_id, auth.uid())) AS role
  )
  SELECT COALESCE(
    (SELECT role FROM effective_role) = 'owner'
    OR EXISTS (
      SELECT 1
      FROM effective_role er
      JOIN public.store_role_permissions rp ON rp.role = er.role
      WHERE rp.permission = p_permission
    ),
    FALSE
  );
$$;

CREATE OR REPLACE FUNCTION public.ensure_store_organization()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.organization_id IS NULL AND NEW.owner_id IS NOT NULL THEN
    INSERT INTO public.organizations (id, name, created_by)
    VALUES (
      NEW.owner_id,
      COALESCE(NULLIF(btrim(NEW.name), ''), 'Organisasi'),
      NEW.owner_id
    )
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.organization_members (
      organization_id, user_id, role, is_active
    )
    VALUES (NEW.owner_id, NEW.owner_id, 'owner', TRUE)
    ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = 'owner',
        is_active = TRUE,
        updated_at = timezone('utc'::text, now());

    NEW.organization_id := NEW.owner_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_store_organization ON public.stores;
CREATE TRIGGER trg_ensure_store_organization
  BEFORE INSERT OR UPDATE OF owner_id, organization_id ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_store_organization();

CREATE OR REPLACE FUNCTION public.list_authorized_branches()
RETURNS TABLE (
  id UUID,
  organization_id UUID,
  organization_name TEXT,
  name TEXT,
  address TEXT,
  phone TEXT,
  business_type TEXT,
  inventory_enabled BOOLEAN,
  is_active BOOLEAN,
  role TEXT,
  is_current BOOLEAN,
  can_manage BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT
    s.id,
    s.organization_id,
    o.name,
    s.name,
    s.address,
    s.phone,
    s.business_type,
    s.inventory_enabled,
    s.is_active,
    public.store_role_of(s.id, auth.uid()),
    s.id = public.current_store_id(),
    public.organization_role_of(s.organization_id, auth.uid()) IN ('owner', 'admin')
  FROM public.stores s
  LEFT JOIN public.organizations o ON o.id = s.organization_id
  WHERE auth.uid() IS NOT NULL
    AND public.can_access_store(s.id, auth.uid())
  ORDER BY (s.id = public.current_store_id()) DESC, s.name, s.id;
$$;

CREATE OR REPLACE FUNCTION public.create_branch(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_current UUID := public.current_store_id();
  v_organization UUID;
  v_owner UUID;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = v_current;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT om.user_id INTO v_owner
  FROM public.organization_members om
  WHERE om.organization_id = v_organization
    AND om.role = 'owner'
    AND om.is_active
  ORDER BY om.created_at, om.user_id
  LIMIT 1;

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'Owner organisasi tidak ditemukan' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.stores (
    name, owner_id, organization_id, address, phone, business_type,
    inventory_enabled, onboarding_state, onboarding_completed_at, is_active
  )
  VALUES (
    btrim(p_name), v_owner, v_organization,
    NULLIF(btrim(COALESCE(p_address, '')), ''),
    NULLIF(btrim(COALESCE(p_phone, '')), ''),
    p_business_type, COALESCE(p_inventory_enabled, FALSE),
    'ready', timezone('utc'::text, now()), TRUE
  )
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_branch.id, v_actor, 'branch.created', 'store', v_branch.id,
    jsonb_build_object('organization_id', v_organization)
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.switch_active_branch(p_store_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_store_id IS NULL OR NOT public.can_access_store(p_store_id, v_actor) THEN
    RAISE EXCEPTION 'Akses branch ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_branch
  FROM public.stores s
  WHERE s.id = p_store_id AND s.is_active
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch tidak aktif atau tidak ditemukan' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles
  SET store_id = v_branch.id
  WHERE id = v_actor;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id
  ) VALUES (
    v_branch.id, v_actor, 'branch.switched', 'store', v_branch.id
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_organization_profile(
  p_organization_id UUID,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF COALESCE(public.organization_role_of(p_organization_id, v_actor), '')
     NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Nama organisasi wajib diisi' USING ERRCODE = '22023';
  END IF;

  UPDATE public.organizations
  SET name = v_name,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_organization_id;

  RETURN jsonb_build_object('id', p_organization_id, 'name', v_name);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_branch_profile(
  p_store_id UUID,
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      business_type = p_business_type,
      inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id
  RETURNING * INTO v_branch;

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'address', v_branch.address,
    'phone', v_branch.phone,
    'business_type', v_branch.business_type,
    'inventory_enabled', v_branch.inventory_enabled,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_branch_active(
  p_store_id UUID,
  p_is_active BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_name TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id, s.name INTO v_organization, v_name
  FROM public.stores s
  WHERE s.id = p_store_id
  FOR UPDATE;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF p_store_id = public.current_store_id() THEN
      RAISE EXCEPTION 'Branch aktif saat ini tidak dapat dinonaktifkan'
        USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.id <> p_store_id
        AND s.is_active
    ) THEN
      RAISE EXCEPTION 'Organisasi harus memiliki minimal satu branch aktif'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  UPDATE public.stores
  SET is_active = COALESCE(p_is_active, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    UPDATE public.profiles p
    SET store_id = (
      SELECT s.id
      FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.is_active
        AND public.can_access_store(s.id, p.id)
      ORDER BY s.created_at, s.id
      LIMIT 1
    )
    WHERE p.store_id = p_store_id;
  END IF;

  RETURN jsonb_build_object(
    'id', p_store_id,
    'name', v_name,
    'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

-- Existing registered-account staff workflow, hardened for branch policy.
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
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar'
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

  -- Registered staff accounts historically own an empty onboarding placeholder.
  -- Move only a null/unready pointer; never replace an established active business.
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
    jsonb_build_object('role', v_role)
  );

  RETURN jsonb_build_object(
    'user_id', v_user,
    'role', v_role,
    'store_id', v_store
  );
END;
$$;

-- App bootstrap must work for an authorized staff member on a ready branch;
-- mutation RPCs for onboarding remain owner-only.
CREATE OR REPLACE FUNCTION public.get_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi' USING ERRCODE = '42501';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch aktif tidak tersedia' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'profile_id', p.id,
    'full_name', p.full_name,
    'email', p.email,
    'store_id', s.id,
    'store_name', s.name,
    'organization_id', s.organization_id,
    'business_type', s.business_type,
    'address', s.address,
    'phone', s.phone,
    'years_in_business', s.years_in_business,
    'onboarding_state', s.onboarding_state,
    'onboarding_completed_at', s.onboarding_completed_at
  ) INTO v_result
  FROM public.profiles p
  JOIN public.stores s ON s.id = v_store
  WHERE p.id = v_actor;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'Profil branch tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_organization_member(
  p_organization_id UUID,
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_user UUID;
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF public.organization_role_of(p_organization_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya owner organisasi yang dapat mengelola anggota organisasi'
      USING ERRCODE = '42501';
  END IF;
  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'Peran organisasi tidak valid' USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran organisasi akun sendiri'
      USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.organization_members om
    WHERE om.organization_id = p_organization_id
      AND om.user_id = v_user
      AND om.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Peran owner organisasi tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.organization_members (
    organization_id, user_id, role, is_active
  )
  VALUES (p_organization_id, v_user, v_role, TRUE)
  ON CONFLICT (organization_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
      updated_at = timezone('utc'::text, now());

  RETURN jsonb_build_object(
    'organization_id', p_organization_id,
    'user_id', v_user,
    'role', v_role,
    'is_active', TRUE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.deactivate_organization_member(
  p_organization_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF public.organization_role_of(p_organization_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya owner organisasi yang dapat mengelola anggota organisasi'
      USING ERRCODE = '42501';
  END IF;
  IF p_user_id = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT om.role INTO v_role
  FROM public.organization_members om
  WHERE om.organization_id = p_organization_id
    AND om.user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Anggota organisasi tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner organisasi tidak dapat dinonaktifkan'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.organization_members
  SET is_active = FALSE,
      updated_at = timezone('utc'::text, now())
  WHERE organization_id = p_organization_id
    AND user_id = p_user_id;

  RETURN jsonb_build_object(
    'organization_id', p_organization_id,
    'user_id', p_user_id,
    'is_active', FALSE
  );
END;
$$;

ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_backfill_issues ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view organizations" ON public.organizations;
CREATE POLICY "Members can view organizations"
  ON public.organizations FOR SELECT TO authenticated
  USING (
    public.organization_role_of(id, auth.uid()) IS NOT NULL
  );

DROP POLICY IF EXISTS "Members can view own organization membership"
  ON public.organization_members;
CREATE POLICY "Members can view own organization membership"
  ON public.organization_members FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Authorized users can view stores" ON public.stores;
DROP POLICY IF EXISTS "Store can view own store" ON public.stores;
CREATE POLICY "Authorized users can view stores"
  ON public.stores FOR SELECT TO authenticated
  USING (public.can_access_store(id, auth.uid()));

DROP POLICY IF EXISTS "Authorized owners can update stores" ON public.stores;
DROP POLICY IF EXISTS "Store can own store" ON public.stores;
CREATE POLICY "Authorized owners can update stores"
  ON public.stores FOR UPDATE TO authenticated
  USING (public.has_store_permission(id, 'store.settings'))
  WITH CHECK (public.has_store_permission(id, 'store.settings'));

REVOKE ALL ON TABLE public.organizations FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.organization_members FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.organization_backfill_issues FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organizations TO authenticated;
GRANT SELECT ON public.organization_members TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.stores FROM authenticated, anon;
GRANT UPDATE (name, address, phone, tax_enabled, tax_rate, inventory_enabled, updated_at)
  ON public.stores TO authenticated;

REVOKE ALL ON FUNCTION public.organization_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_store(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_authorized_branches() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_branch(TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.switch_active_branch(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.organization_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_store(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_authorized_branches() TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_branch(TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.switch_active_branch(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_business_onboarding() TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_organization_member(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  TO authenticated;
