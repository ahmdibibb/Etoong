-- Phase 3 B1: logical registers and historical-safe attribution.
-- Forward-only and replay-safe. No historical transaction is assigned to a
-- register unless its existing shift proves the attribution.

CREATE TABLE IF NOT EXISTS public.registers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE RESTRICT,
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT registers_code_not_blank CHECK (btrim(code) <> ''),
  CONSTRAINT registers_name_not_blank CHECK (btrim(name) <> '')
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_registers_store_normalized_code
  ON public.registers (store_id, upper(btrim(code)));

CREATE UNIQUE INDEX IF NOT EXISTS idx_registers_store_id_id
  ON public.registers (store_id, id);

CREATE INDEX IF NOT EXISTS idx_registers_store_active
  ON public.registers (store_id, is_active, name);

INSERT INTO public.registers (id, store_id, code, name, is_active, created_by)
SELECT s.id, s.id, 'REG-01', 'Kasir Utama', TRUE, s.owner_id
FROM public.stores s
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.ensure_default_register_for_store()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.registers (
    id, store_id, code, name, is_active, created_by
  ) VALUES (
    NEW.id, NEW.id, 'REG-01', 'Kasir Utama', TRUE, NEW.owner_id
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_default_register ON public.stores;
CREATE TRIGGER trg_ensure_default_register
  AFTER INSERT ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_default_register_for_store();

ALTER TABLE public.cash_shifts
  ADD COLUMN IF NOT EXISTS register_id UUID;

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS register_id UUID;

-- All existing shifts come from the single-register era and therefore map
-- unambiguously to the deterministic default register of their own store.
UPDATE public.cash_shifts cs
SET register_id = cs.store_id
WHERE cs.register_id IS NULL;

-- A historical transaction is attributed only when its existing shift proves
-- the register. Transactions without a shift remain legacy/unattributed.
UPDATE public.transactions t
SET register_id = cs.register_id
FROM public.cash_shifts cs
WHERE t.shift_id = cs.id
  AND t.register_id IS NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_store_register_fkey'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_store_register_fkey
      FOREIGN KEY (store_id, register_id)
      REFERENCES public.registers(store_id, id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_id_register_key'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_id_register_key UNIQUE (id, register_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_store_register_fkey'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_store_register_fkey
      FOREIGN KEY (store_id, register_id)
      REFERENCES public.registers(store_id, id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_shift_register_fkey'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_shift_register_fkey
      FOREIGN KEY (shift_id, register_id)
      REFERENCES public.cash_shifts(id, register_id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_shift_register_pair_check'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_shift_register_pair_check
      CHECK (
        (shift_id IS NULL AND register_id IS NULL)
        OR (shift_id IS NOT NULL AND register_id IS NOT NULL)
      );
  END IF;
END
$$;

-- Transitional compatibility for Foundation and Expand: the existing shift
-- RPC does not accept a register. The separately approved Enforce migration
-- removes this trigger after legacy client rollout is verified.
CREATE OR REPLACE FUNCTION public.assign_default_register_to_legacy_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.register_id IS NULL THEN
    NEW.register_id := NEW.store_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_default_register_to_legacy_shift
  ON public.cash_shifts;
CREATE TRIGGER trg_assign_default_register_to_legacy_shift
  BEFORE INSERT ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.assign_default_register_to_legacy_shift();

CREATE OR REPLACE FUNCTION public.assign_register_from_legacy_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.register_id IS NULL AND NEW.shift_id IS NOT NULL THEN
    SELECT cs.register_id INTO NEW.register_id
    FROM public.cash_shifts cs
    WHERE cs.id = NEW.shift_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_register_from_legacy_shift
  ON public.transactions;
CREATE TRIGGER trg_assign_register_from_legacy_shift
  BEFORE INSERT ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.assign_register_from_legacy_shift();

-- Read-only preflight. The checks below only diagnose; they never close a shift,
-- delete a row, or invent counted cash. Violating data must be reconciled by a
-- human before this migration can apply.
DO $$
DECLARE
  v_problems TEXT[] := ARRAY[]::TEXT[];
  v_samples TEXT;
BEGIN
  SELECT string_agg(register_id::TEXT, ', ' ORDER BY register_id) INTO v_samples
  FROM (
    SELECT register_id
    FROM public.cash_shifts
    WHERE status = 'open'
    GROUP BY register_id
    HAVING count(*) > 1
    LIMIT 5
  ) duplicates;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'dua atau lebih shift open pada register yang sama (register_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(opened_by::TEXT, ', ' ORDER BY opened_by) INTO v_samples
  FROM (
    SELECT opened_by
    FROM public.cash_shifts
    WHERE status = 'open' AND opened_by IS NOT NULL
    GROUP BY opened_by
    HAVING count(*) > 1
    LIMIT 5
  ) duplicates;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'satu kasir memegang lebih dari satu shift open (opened_by: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT cs.id
    FROM public.cash_shifts cs
    LEFT JOIN public.profiles p ON p.id = cs.opened_by
    WHERE cs.status = 'open'
      AND (cs.opened_by IS NULL OR p.id IS NULL)
    LIMIT 5
  ) invalid_cashier;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'shift open tanpa kasir yang valid (shift_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT cs.id
    FROM public.cash_shifts cs
    LEFT JOIN public.registers r
      ON r.id = cs.register_id AND r.store_id = cs.store_id
    WHERE cs.status = 'open' AND r.id IS NULL
    LIMIT 5
  ) invalid_register;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'shift open tanpa register yang dapat dibackfill (shift_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT t.id
    FROM public.transactions t
    JOIN public.cash_shifts cs ON cs.id = t.shift_id
    WHERE t.store_id <> cs.store_id
       OR t.register_id IS DISTINCT FROM cs.register_id
    LIMIT 5
  ) mismatched;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'store/register/shift tidak konsisten pada transaksi (transaction_id: %s)',
      v_samples
    );
  END IF;

  IF array_length(v_problems, 1) > 0 THEN
    RAISE EXCEPTION
      'PREFLIGHT Phase 3 gagal: data shift/register perlu rekonsiliasi manual:%',
      E'\n- ' || array_to_string(v_problems, E'\n- ')
      USING ERRCODE = '23514';
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_one_open_per_register
  ON public.cash_shifts (register_id)
  WHERE status = 'open';

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_one_open_per_cashier
  ON public.cash_shifts (opened_by)
  WHERE status = 'open' AND opened_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_cash_shifts_store_register_opened
  ON public.cash_shifts (store_id, register_id, opened_at DESC);

CREATE INDEX IF NOT EXISTS idx_transactions_store_register_shift
  ON public.transactions (store_id, register_id, shift_id);

-- The new guards are in place before the obsolete store-wide guard is removed,
-- so the migration transaction never exposes an unprotected open-shift state.
DROP INDEX IF EXISTS public.idx_cash_shifts_one_open_per_store;

ALTER TABLE public.registers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authorized users can view registers"
  ON public.registers;
CREATE POLICY "Authorized users can view registers"
  ON public.registers FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.can_access_store(store_id)
  );

REVOKE ALL ON TABLE public.registers FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.registers TO authenticated;

REVOKE ALL ON FUNCTION public.ensure_default_register_for_store()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_default_register_to_legacy_shift()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_register_from_legacy_shift()
  FROM PUBLIC, anon, authenticated;

COMMENT ON TABLE public.registers IS
  'Logical cash drawers per store. Device binding is local UX state, never authorization.';
COMMENT ON COLUMN public.transactions.register_id IS
  'Register attribution. NULL is retained only for legacy transactions without provable shift attribution.';
