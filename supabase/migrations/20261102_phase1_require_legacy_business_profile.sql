-- Correct legacy stores that were marked ready from operational data alone.
-- Products and transactions keep their existing store_id values.

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS business_profile_confirmed_at TIMESTAMPTZ;

COMMENT ON COLUMN public.stores.business_profile_confirmed_at IS
  'Set only after the owner explicitly completes business onboarding';

-- Existing stores with actual business details do not need to repeat the
-- wizard. A non-default type also proves an explicit selection was made.
UPDATE public.stores
SET business_profile_confirmed_at = COALESCE(
      business_profile_confirmed_at,
      onboarding_completed_at,
      NOW()
    )
WHERE onboarding_state = 'ready'
  AND business_profile_confirmed_at IS NULL
  AND (
    business_type IS DISTINCT FROM 'other'
    OR NULLIF(btrim(COALESCE(address, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(phone, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(years_in_business, '')), '') IS NOT NULL
  );

-- The previous backfill used products or transactions as proof that business
-- onboarding was complete. Those rows prove the store is active, but do not
-- prove that the owner supplied the new business profile.
UPDATE public.stores s
SET business_type = NULL,
    onboarding_state = 'needs_business_type',
    onboarding_completed_at = NULL,
    updated_at = NOW()
WHERE s.onboarding_state = 'ready'
  AND s.business_profile_confirmed_at IS NULL
  AND s.business_type = 'other'
  AND NULLIF(btrim(COALESCE(s.address, '')), '') IS NULL
  AND NULLIF(btrim(COALESCE(s.phone, '')), '') IS NULL
  AND NULLIF(btrim(COALESCE(s.years_in_business, '')), '') IS NULL
  AND (
    EXISTS (SELECT 1 FROM public.products p WHERE p.store_id = s.id)
    OR EXISTS (SELECT 1 FROM public.transactions t WHERE t.store_id = s.id)
  );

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
      business_profile_confirmed_at = COALESCE(
        business_profile_confirmed_at,
        NOW()
      ),
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

REVOKE ALL ON FUNCTION public.complete_business_onboarding() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_business_onboarding() TO authenticated;
