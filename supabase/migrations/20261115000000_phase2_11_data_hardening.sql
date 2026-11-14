-- PK-03: hardening data H1.
--
-- Forward-only dan replay-safe. Migration ini tidak mengubah baris bisnis.
-- Policy lama dibuang berdasarkan tabel dan perintah karena nama policy pada
-- project hosted dapat berasal dari SQL legacy di luar migration aktif.

-- ── 1. Bersihkan policy lama tanpa bergantung pada nama ─────────────────────
DO $$
DECLARE
  v_table TEXT;
  v_command TEXT;
  v_policy RECORD;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'employees',
    'stock_opname_sessions',
    'stock_opname_items',
    'attendance_records',
    'transactions',
    'transaction_items',
    'cash_shifts',
    'cash_shift_movements'
  ]
  LOOP
    FOREACH v_command IN ARRAY ARRAY[
      'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALL'
    ]
    LOOP
      FOR v_policy IN
        SELECT policyname
        FROM pg_catalog.pg_policies
        WHERE schemaname = 'public'
          AND tablename = v_table
          AND cmd = v_command
      LOOP
        EXECUTE format(
          'DROP POLICY IF EXISTS %I ON public.%I',
          v_policy.policyname,
          v_table
        );
      END LOOP;
    END LOOP;
  END LOOP;
END
$$;

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_opname_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_opname_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_shift_movements ENABLE ROW LEVEL SECURITY;

-- Hapus hak tingkat tabel dan kolom yang mungkin terbawa dari default Supabase
-- atau SQL legacy. service_role sengaja tidak diubah.
REVOKE ALL PRIVILEGES ON TABLE
  public.employees,
  public.stock_opname_sessions,
  public.stock_opname_items,
  public.attendance_records,
  public.transactions,
  public.transaction_items,
  public.cash_shifts,
  public.cash_shift_movements
FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_table TEXT;
  v_columns TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'employees',
    'stock_opname_sessions',
    'stock_opname_items',
    'attendance_records',
    'transactions',
    'transaction_items',
    'cash_shifts',
    'cash_shift_movements'
  ]
  LOOP
    SELECT string_agg(format('%I', a.attname), ', ' ORDER BY a.attnum)
    INTO v_columns
    FROM pg_catalog.pg_attribute a
    WHERE a.attrelid = format('public.%I', v_table)::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped;

    IF v_columns IS NOT NULL THEN
      EXECUTE format(
        'REVOKE SELECT (%1$s), INSERT (%1$s), UPDATE (%1$s), REFERENCES (%1$s) '
        'ON TABLE public.%2$I FROM PUBLIC, anon, authenticated',
        v_columns,
        v_table
      );
    END IF;
  END LOOP;
END
$$;

-- ── 2. H1 / S-01: kolom rahasia employees tidak tersedia ke klien ──────────
CREATE POLICY "PK03 employee view"
  ON public.employees FOR SELECT TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    ))
    AND (
      public.employee_assigned_to_store(
        employees.id,
        public.current_store_id()
      )
      OR employees.store_id = public.current_store_id()
    )
  );

CREATE POLICY "PK03 employee update safe columns"
  ON public.employees FOR UPDATE TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    ))
    AND (
      public.employee_assigned_to_store(
        employees.id,
        public.current_store_id()
      )
      OR employees.store_id = public.current_store_id()
    )
  )
  WITH CHECK (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    ))
    AND employees.organization_id = public.current_organization_id()
  );

GRANT SELECT (
  id,
  name,
  is_active,
  store_id,
  created_at,
  organization_id
) ON TABLE public.employees TO authenticated;

GRANT UPDATE (
  name,
  is_active
) ON TABLE public.employees TO authenticated;

-- ── 3. H2 / S-02: tabel opname read-only untuk anggota cabang ───────────────
CREATE POLICY "PK03 opname session view"
  ON public.stock_opname_sessions FOR SELECT TO authenticated
  USING (stock_opname_sessions.store_id = public.current_store_id());

CREATE POLICY "PK03 opname item view"
  ON public.stock_opname_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  );

GRANT SELECT ON TABLE
  public.stock_opname_sessions,
  public.stock_opname_items
TO authenticated;

-- ── 4. H3 / S-03: attendance_records hanya ditulis RPC definer ──────────────
CREATE POLICY "PK03 attendance view"
  ON public.attendance_records FOR SELECT TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    ))
    AND attendance_records.store_id = public.current_store_id()
  );

GRANT SELECT ON TABLE public.attendance_records TO authenticated;

-- ── 5. H4 / S-04: transaksi sesuai reports.view atau kasir hari ini ─────────
CREATE POLICY "PK03 transaction view"
  ON public.transactions FOR SELECT TO authenticated
  USING (
    transactions.store_id = public.current_store_id()
    AND (
      (SELECT public.has_store_permission(
        transactions.store_id,
        'reports.view'
      ))
      OR (
        transactions.cashier_id = auth.uid()
        AND (transactions.created_at AT TIME ZONE 'Asia/Jakarta')::DATE
          = (now() AT TIME ZONE 'Asia/Jakarta')::DATE
      )
    )
  );

CREATE POLICY "PK03 transaction item view"
  ON public.transaction_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = transaction_items.transaction_id
        AND t.store_id = public.current_store_id()
        AND (
          (SELECT public.has_store_permission(t.store_id, 'reports.view'))
          OR (
            t.cashier_id = auth.uid()
            AND (t.created_at AT TIME ZONE 'Asia/Jakarta')::DATE
              = (now() AT TIME ZONE 'Asia/Jakarta')::DATE
          )
        )
    )
  );

GRANT SELECT ON TABLE
  public.transactions,
  public.transaction_items
TO authenticated;

CREATE OR REPLACE FUNCTION public.get_daily_summaries(
  p_days INTEGER DEFAULT 7
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_user UUID := auth.uid();
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_days INTEGER;
  v_from DATE;
  v_can_reports BOOLEAN;
  v_can_sell BOOLEAN;
BEGIN
  IF v_store IS NULL OR v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_can_reports := (
    SELECT public.has_store_permission(v_store, 'reports.view')
  );
  v_can_sell := (
    SELECT public.has_store_permission(v_store, 'pos.sell')
  );

  IF NOT v_can_reports AND NOT v_can_sell THEN
    RAISE EXCEPTION 'Akses ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_can_reports THEN
    v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));
    v_from := v_today - (v_days - 1);
  ELSE
    v_days := 1;
    v_from := v_today;
  END IF;

  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::JSONB)
    FROM (
      SELECT
        d.day::DATE AS day,
        jsonb_build_object(
          'date', d.day::DATE,
          'total_income', COALESCE(s.income, 0) - COALESCE(v.income, 0),
          'total_discount',
            COALESCE(s.discount, 0) - COALESCE(v.discount, 0),
          'total_tax', COALESCE(s.tax, 0) - COALESCE(v.tax, 0),
          'gross_total', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'gross_income', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'total_expenses', COALESCE(e.expense, 0),
          'net_profit',
            (COALESCE(s.income, 0) - COALESCE(v.income, 0))
            - COALESCE(e.expense, 0),
          'transaction_count', COALESCE(s.cnt, 0),
          'voided_count', COALESCE(v.cnt, 0),
          'voided_amount', COALESCE(v.gross, 0)
        ) AS row_data
      FROM generate_series(v_from, v_today, INTERVAL '1 day') AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', t.created_at))::DATE AS day,
          SUM(GREATEST(
            0,
            COALESCE(t.subtotal, t.total_amount, 0)
              - COALESCE(t.discount_amount, 0)
          ))::INTEGER AS income,
          SUM(COALESCE(t.discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(t.tax_amount, 0))::INTEGER AS tax,
          SUM(t.total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions t
        WHERE t.store_id = v_store
          AND (timezone('Asia/Jakarta', t.created_at))::DATE >= v_from
          AND (v_can_reports OR t.cashier_id = v_user)
        GROUP BY 1
      ) s ON s.day = d.day::DATE
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', t.voided_at))::DATE AS day,
          SUM(GREATEST(
            0,
            COALESCE(t.subtotal, t.total_amount, 0)
              - COALESCE(t.discount_amount, 0)
          ))::INTEGER AS income,
          SUM(COALESCE(t.discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(t.tax_amount, 0))::INTEGER AS tax,
          SUM(t.total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions t
        WHERE t.store_id = v_store
          AND t.status = 'voided'
          AND t.voided_at IS NOT NULL
          AND (timezone('Asia/Jakarta', t.voided_at))::DATE >= v_from
          AND (v_can_reports OR t.cashier_id = v_user)
        GROUP BY 1
      ) v ON v.day = d.day::DATE
      LEFT JOIN (
        SELECT de.expense_date AS day, SUM(de.amount)::INTEGER AS expense
        FROM public.daily_expenses de
        WHERE v_can_reports
          AND de.store_id = v_store
          AND de.expense_date >= v_from
        GROUP BY 1
      ) e ON e.day = d.day::DATE
    ) summaries
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER)
  TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries(INTEGER) IS
  'Ringkasan harian: reports.view melihat angka cabang; pos.sell tanpa reports.view hanya melihat transaksi sendiri hari ini tanpa pengeluaran.';

-- ── 6. H5 / S-11: shift dan movement milik sendiri atau pengelola ───────────
CREATE POLICY "PK03 cash shift view"
  ON public.cash_shifts FOR SELECT TO authenticated
  USING (
    cash_shifts.store_id = public.current_store_id()
    AND (
      cash_shifts.opened_by = auth.uid()
      OR (SELECT public.has_store_permission(
        cash_shifts.store_id,
        'reports.view'
      ))
      OR (SELECT public.has_store_permission(
        cash_shifts.store_id,
        'shift.manage'
      ))
    )
  );

CREATE POLICY "PK03 cash movement view"
  ON public.cash_shift_movements FOR SELECT TO authenticated
  USING (
    cash_shift_movements.store_id = public.current_store_id()
    AND (
      (SELECT public.has_store_permission(
        cash_shift_movements.store_id,
        'reports.view'
      ))
      OR (SELECT public.has_store_permission(
        cash_shift_movements.store_id,
        'shift.manage'
      ))
      OR EXISTS (
        SELECT 1
        FROM public.cash_shifts s
        WHERE s.id = cash_shift_movements.shift_id
          AND s.store_id = cash_shift_movements.store_id
          AND s.opened_by = auth.uid()
      )
    )
  );

GRANT SELECT ON TABLE
  public.cash_shifts,
  public.cash_shift_movements
TO authenticated;
