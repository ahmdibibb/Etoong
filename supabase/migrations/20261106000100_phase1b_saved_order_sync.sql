-- Reliable saved-order operation receipts for foreground offline sync.
-- Additive: historical saved-order RPCs remain available during rollout.

CREATE TABLE IF NOT EXISTS public.saved_order_sync_operations (
  operation_id TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  operation_type TEXT NOT NULL
    CHECK (operation_type IN ('saved_order.upsert', 'saved_order.delete')),
  payload JSONB NOT NULL,
  payload_hash TEXT NOT NULL,
  occurred_at TIMESTAMPTZ NOT NULL,
  client_schema_version INT NOT NULL,
  device_id TEXT,
  dependency_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  outcome TEXT NOT NULL CHECK (outcome IN ('acknowledged', 'conflict')),
  conflict_code TEXT,
  aggregate_id UUID,
  aggregate_version INT,
  server_time TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  PRIMARY KEY (user_id, store_id, operation_id)
);

CREATE INDEX IF NOT EXISTS idx_saved_order_sync_operations_store_time
  ON public.saved_order_sync_operations (store_id, server_time DESC);

ALTER TABLE public.saved_order_sync_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_order_sync_operations FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.saved_order_sync_operations FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_saved_order_operation(
  p_operation_id TEXT,
  p_operation_type TEXT,
  p_payload JSONB,
  p_payload_hash TEXT,
  p_occurred_at TIMESTAMPTZ,
  p_client_schema_version INT,
  p_device_id TEXT,
  p_dependency_ids TEXT[]
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_store_id UUID;
  v_receipt public.saved_order_sync_operations%ROWTYPE;
  v_order public.saved_orders%ROWTYPE;
  v_aggregate_id UUID;
  v_expected_version INT;
  v_aggregate_version INT;
  v_outcome TEXT := 'acknowledged';
  v_conflict_code TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_store_id := public.current_store_id();
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini' USING ERRCODE = '42501';
  END IF;
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  IF p_operation_id IS NULL OR btrim(p_operation_id) = '' THEN
    RAISE EXCEPTION 'operation_id wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_operation_type NOT IN ('saved_order.upsert', 'saved_order.delete') THEN
    RAISE EXCEPTION 'operation_type tidak didukung' USING ERRCODE = '22023';
  END IF;
  IF p_payload IS NULL OR jsonb_typeof(p_payload) != 'object' THEN
    RAISE EXCEPTION 'payload harus berupa object JSON' USING ERRCODE = '22023';
  END IF;
  IF p_payload_hash IS NULL OR btrim(p_payload_hash) = '' THEN
    RAISE EXCEPTION 'payload_hash wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'occurred_at wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_client_schema_version != 1 THEN
    RAISE EXCEPTION 'client_schema_incompatible: versi %', p_client_schema_version
      USING ERRCODE = '22023';
  END IF;

  -- Serializes first application and replay, including two foreground triggers.
  PERFORM pg_advisory_xact_lock(
    hashtext(v_user_id::TEXT || ':' || v_store_id::TEXT),
    hashtext(p_operation_id)
  );

  SELECT * INTO v_receipt
  FROM public.saved_order_sync_operations
  WHERE user_id = v_user_id
    AND store_id = v_store_id
    AND operation_id = p_operation_id;

  IF FOUND THEN
    IF v_receipt.operation_type IS DISTINCT FROM p_operation_type
       OR v_receipt.payload_hash IS DISTINCT FROM p_payload_hash
       OR v_receipt.payload IS DISTINCT FROM p_payload THEN
      RAISE EXCEPTION 'payload_mismatch: operation_id telah dipakai untuk payload lain'
        USING ERRCODE = '22000';
    END IF;

    RETURN jsonb_build_object(
      'operation_id', v_receipt.operation_id,
      'payload_hash', v_receipt.payload_hash,
      'outcome', v_receipt.outcome,
      'conflict_code', v_receipt.conflict_code,
      'aggregate_id', v_receipt.aggregate_id,
      'aggregate_version', v_receipt.aggregate_version,
      'server_time', v_receipt.server_time
    );
  END IF;

  BEGIN
    v_aggregate_id := NULLIF(p_payload->>'server_id', '')::UUID;
    v_expected_version := NULLIF(p_payload->>'expected_version', '')::INT;
  EXCEPTION WHEN invalid_text_representation THEN
    RAISE EXCEPTION 'payload identifier atau version tidak valid' USING ERRCODE = '22023';
  END;

  IF p_operation_type = 'saved_order.upsert' THEN
    IF COALESCE(btrim(p_payload->>'table_name'), '') = '' THEN
      RAISE EXCEPTION 'table_name wajib diisi' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(p_payload->'items') IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'items harus berupa array' USING ERRCODE = '22023';
    END IF;
    IF NOT (p_payload ? 'total_amount') OR (p_payload->>'total_amount')::BIGINT < 0 THEN
      RAISE EXCEPTION 'total_amount tidak valid' USING ERRCODE = '22023';
    END IF;

    IF v_aggregate_id IS NULL THEN
      INSERT INTO public.saved_orders (
        store_id,
        created_by,
        table_name,
        items,
        total_amount,
        status,
        version,
        device_id,
        updated_at
      ) VALUES (
        v_store_id,
        v_user_id,
        p_payload->>'table_name',
        p_payload->'items',
        (p_payload->>'total_amount')::BIGINT,
        'held',
        1,
        p_device_id,
        timezone('utc'::text, now())
      )
      RETURNING id, version INTO v_aggregate_id, v_aggregate_version;
    ELSE
      SELECT * INTO v_order
      FROM public.saved_orders
      WHERE id = v_aggregate_id AND store_id = v_store_id
      FOR UPDATE;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
      END IF;

      IF v_order.status IN ('converted', 'cancelled') THEN
        v_outcome := 'conflict';
        v_conflict_code := 'terminal_status';
        v_aggregate_version := v_order.version;
      ELSIF v_expected_version IS NULL OR v_order.version != v_expected_version THEN
        v_outcome := 'conflict';
        v_conflict_code := 'stale_version';
        v_aggregate_version := v_order.version;
      ELSE
        UPDATE public.saved_orders
        SET table_name = p_payload->>'table_name',
            items = p_payload->'items',
            total_amount = (p_payload->>'total_amount')::BIGINT,
            status = 'held',
            version = v_order.version + 1,
            device_id = p_device_id,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_aggregate_id AND store_id = v_store_id
        RETURNING version INTO v_aggregate_version;
      END IF;
    END IF;
  ELSE
    IF v_aggregate_id IS NULL THEN
      RAISE EXCEPTION 'server_id wajib untuk delete' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_order
    FROM public.saved_orders
    WHERE id = v_aggregate_id AND store_id = v_store_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
    END IF;

    IF v_order.status = 'converted' THEN
      v_outcome := 'conflict';
      v_conflict_code := 'terminal_status';
      v_aggregate_version := v_order.version;
    ELSIF v_order.status = 'cancelled' THEN
      v_aggregate_version := v_order.version;
    ELSIF v_expected_version IS NULL OR v_order.version != v_expected_version THEN
      v_outcome := 'conflict';
      v_conflict_code := 'stale_version';
      v_aggregate_version := v_order.version;
    ELSE
      UPDATE public.saved_orders
      SET status = 'cancelled',
          version = v_order.version + 1,
          device_id = p_device_id,
          updated_at = timezone('utc'::text, now())
      WHERE id = v_aggregate_id AND store_id = v_store_id
      RETURNING version INTO v_aggregate_version;
    END IF;
  END IF;

  INSERT INTO public.saved_order_sync_operations (
    operation_id,
    user_id,
    store_id,
    operation_type,
    payload,
    payload_hash,
    occurred_at,
    client_schema_version,
    device_id,
    dependency_ids,
    outcome,
    conflict_code,
    aggregate_id,
    aggregate_version
  ) VALUES (
    p_operation_id,
    v_user_id,
    v_store_id,
    p_operation_type,
    p_payload,
    p_payload_hash,
    p_occurred_at,
    p_client_schema_version,
    p_device_id,
    COALESCE(p_dependency_ids, ARRAY[]::TEXT[]),
    v_outcome,
    v_conflict_code,
    v_aggregate_id,
    v_aggregate_version
  )
  RETURNING * INTO v_receipt;

  RETURN jsonb_build_object(
    'operation_id', v_receipt.operation_id,
    'payload_hash', v_receipt.payload_hash,
    'outcome', v_receipt.outcome,
    'conflict_code', v_receipt.conflict_code,
    'aggregate_id', v_receipt.aggregate_id,
    'aggregate_version', v_receipt.aggregate_version,
    'server_time', v_receipt.server_time
  );
END;
$$;

REVOKE ALL ON FUNCTION public.sync_saved_order_operation(
  TEXT, TEXT, JSONB, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT[]
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.sync_saved_order_operation(
  TEXT, TEXT, JSONB, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT[]
) TO authenticated;
