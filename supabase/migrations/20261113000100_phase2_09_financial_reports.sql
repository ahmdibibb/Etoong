-- ============================================================================
-- M3 — LAPORAN KEUANGAN SERVER-AUTHORITATIVE
--
-- Satu sumber angka untuk dashboard, layar Laporan, PDF, dan Excel:
--
--   penjualan_bersih  = subtotal - diskon_transaksi          (tanpa pajak)
--   pajak             = total_amount - penjualan_bersih
--   penerimaan_bruto  = penjualan_bersih + pajak
--   hasil_operasional = penjualan_bersih - pengeluaran
--
-- Batas tanggal memakai Asia/Jakarta dan rentang half-open
-- [start 00:00 WIB, hari setelah end 00:00 WIB).
--
-- Additive & idempotent. Definisi angka mengikuti keputusan Product Owner di
-- docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md.
-- ============================================================================

-- ── 1. Resolusi cabang yang boleh dilaporkan ────────────────────────────────
CREATE OR REPLACE FUNCTION public.financial_scope_store_ids(
  p_scope TEXT,
  p_store_id UUID DEFAULT NULL
)
RETURNS UUID[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_current UUID := public.current_store_id();
  v_org UUID;
  v_stores UUID[];
  v_scope TEXT := lower(btrim(COALESCE(p_scope, 'store')));
BEGIN
  IF auth.uid() IS NULL OR v_current IS NULL THEN
    RAISE EXCEPTION 'Akses laporan ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_scope = 'store' THEN
    v_stores := ARRAY[COALESCE(p_store_id, v_current)];
  ELSIF v_scope = 'organization' THEN
    SELECT s.organization_id INTO v_org
    FROM public.stores s
    WHERE s.id = v_current;

    IF v_org IS NULL THEN
      RAISE EXCEPTION 'Cabang aktif belum terhubung ke organisasi'
        USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(array_agg(s.id ORDER BY s.name, s.id), '{}'::UUID[])
    INTO v_stores
    FROM public.stores s
    WHERE s.organization_id = v_org
      AND s.is_active
      AND public.can_access_store(s.id, auth.uid())
      AND public.has_store_permission(s.id, 'reports.view');
  ELSE
    RAISE EXCEPTION 'Scope laporan tidak dikenal: %', p_scope
      USING ERRCODE = '22023';
  END IF;

  IF v_stores IS NULL OR array_length(v_stores, 1) IS NULL THEN
    RAISE EXCEPTION 'Tidak ada cabang yang boleh dilaporkan'
      USING ERRCODE = '42501';
  END IF;

  IF p_store_id IS NOT NULL AND NOT (p_store_id = ANY (v_stores)) THEN
    RAISE EXCEPTION 'Cabang % tidak termasuk dalam scope laporan', p_store_id
      USING ERRCODE = '42501';
  END IF;

  -- Izin ditegakkan per cabang: scope 'store' hanya butuh satu pemeriksaan.
  IF NOT public.has_store_permission(v_stores[1], 'reports.view') THEN
    RAISE EXCEPTION 'Akses ditolak: izin reports.view diperlukan'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_stores;
END;
$$;

REVOKE ALL ON FUNCTION public.financial_scope_store_ids(TEXT, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.financial_scope_store_ids(TEXT, UUID)
  TO authenticated;

-- ── 2. Laporan keuangan utama ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_financial_report(
  p_start_date DATE,
  p_end_date DATE,
  p_scope TEXT DEFAULT 'store',
  p_store_id UUID DEFAULT NULL,
  p_register_id UUID DEFAULT NULL,
  p_shift_id UUID DEFAULT NULL,
  p_payment_method TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_stores UUID[];
  v_start DATE := p_start_date;
  v_end DATE := p_end_date;
  v_start_ts TIMESTAMPTZ;
  v_end_ts TIMESTAMPTZ;
  v_method TEXT := NULLIF(btrim(COALESCE(p_payment_method, '')), '');
  v_expenses_included BOOLEAN;
  v_days INTEGER;
  v_totals JSONB;
  v_methods JSONB;
  v_daily JSONB;
  v_hourly JSONB;
  v_products JSONB;
  v_expenses JSONB;
  v_checks JSONB;
  v_store_names JSONB;
  v_net_sales BIGINT := 0;
  v_tax BIGINT := 0;
  v_gross BIGINT := 0;
  v_cash BIGINT := 0;
  v_non_cash BIGINT := 0;
  v_expense_total BIGINT := 0;
  v_tx_count BIGINT := 0;
  v_voided_count BIGINT := 0;
  v_voided_amount BIGINT := 0;
  v_discounts BIGINT := 0;
  v_product_subtotal BIGINT := 0;
  v_product_qty BIGINT := 0;
  v_cash_ledger_net BIGINT := 0;
  v_opening BIGINT := 0;
  v_src_net BIGINT := 0;
  v_src_tax BIGINT := 0;
  v_src_gross BIGINT := 0;
  v_src_expense BIGINT := 0;
  v_src_net_created BIGINT := 0;
  v_src_net_voided BIGINT := 0;
  v_src_tax_created BIGINT := 0;
  v_src_tax_voided BIGINT := 0;
  v_src_gross_created BIGINT := 0;
  v_src_discount_created BIGINT := 0;
  v_src_discount_voided BIGINT := 0;
BEGIN
  IF v_start IS NULL OR v_end IS NULL THEN
    RAISE EXCEPTION 'Tanggal mulai dan akhir wajib diisi'
      USING ERRCODE = '23514';
  END IF;
  IF v_end < v_start THEN
    RAISE EXCEPTION 'Tanggal akhir tidak boleh sebelum tanggal mulai'
      USING ERRCODE = '23514';
  END IF;
  IF (v_end - v_start) > 366 THEN
    RAISE EXCEPTION 'Rentang laporan maksimal 366 hari'
      USING ERRCODE = '23514';
  END IF;
  IF v_method IS NOT NULL AND v_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %', v_method
      USING ERRCODE = '23514';
  END IF;

  v_stores := public.financial_scope_store_ids(p_scope, p_store_id);

  -- Pengeluaran hanya bisa difilter per cabang; ia tidak punya register,
  -- shift, maupun metode bayar. Bila filter itu aktif, pengeluaran
  -- dikeluarkan dari laporan dan meta menyatakannya eksplisit.
  v_expenses_included := p_register_id IS NULL AND p_shift_id IS NULL;

  v_start_ts := (v_start::timestamp AT TIME ZONE 'Asia/Jakarta');
  v_end_ts := ((v_end + 1)::timestamp AT TIME ZONE 'Asia/Jakarta');
  v_days := (v_end - v_start) + 1;

  SELECT COALESCE(jsonb_agg(s.name ORDER BY s.name, s.id), '[]'::JSONB)
  INTO v_store_names
  FROM public.stores s
  WHERE s.id = ANY (v_stores);

  -- ── Totals dari ledger ───────────────────────────────────────────────────
  SELECT
    COALESCE(SUM(CASE WHEN account = 'sales_revenue'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'sales_tax'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt' AND payment_method = 'Cash'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt' AND payment_method <> 'Cash'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(cash_impact), 0),
    COALESCE(SUM(CASE WHEN account = 'opening_cash' THEN amount END), 0),
    COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END)
  INTO v_net_sales, v_tax, v_gross, v_cash, v_non_cash, v_cash_ledger_net,
       v_opening, v_tx_count
  FROM public.financial_ledger_entries
  WHERE store_id = ANY (v_stores)
    AND occurred_at >= v_start_ts
    AND occurred_at < v_end_ts
    AND (p_register_id IS NULL OR register_id = p_register_id)
    AND (p_shift_id IS NULL OR shift_id = p_shift_id)
    AND (v_method IS NULL OR payment_method = v_method);

  SELECT COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END), 0)
  INTO v_expense_total
  FROM public.financial_ledger_entries
  WHERE store_id = ANY (v_stores)
    AND source_type IN ('expense', 'expense_void')
    AND account = 'operating_expense'
    AND v_expenses_included
    AND ((metadata ->> 'expense_date')::DATE) BETWEEN v_start AND v_end;

  -- ── Pembanding dari tabel sumber ─────────────────────────────────────────
  -- Sumber dihitung dengan aturan waktu yang sama seperti ledger:
  -- penjualan memakai created_at, pembalik memakai voided_at.
  SELECT
    COALESCE(SUM(GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
      - COALESCE(t.discount_amount, 0))), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.total_amount, 0)
      - GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
        - COALESCE(t.discount_amount, 0)))), 0),
    COALESCE(SUM(t.total_amount), 0),
    COALESCE(SUM(t.discount_amount), 0)
  INTO v_src_net_created, v_src_tax_created, v_src_gross_created,
       v_src_discount_created
  FROM public.transactions t
  WHERE t.store_id = ANY (v_stores)
    AND t.created_at >= v_start_ts
    AND t.created_at < v_end_ts
    AND (p_register_id IS NULL OR t.register_id = p_register_id)
    AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
    AND (v_method IS NULL OR t.payment_method = v_method);

  SELECT
    COUNT(*),
    COALESCE(SUM(t.total_amount), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
      - COALESCE(t.discount_amount, 0))), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.total_amount, 0)
      - GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
        - COALESCE(t.discount_amount, 0)))), 0),
    COALESCE(SUM(t.discount_amount), 0)
  INTO v_voided_count, v_voided_amount, v_src_net_voided,
       v_src_tax_voided, v_src_discount_voided
  FROM public.transactions t
  WHERE t.store_id = ANY (v_stores)
    AND t.status = 'voided'
    AND t.voided_at >= v_start_ts
    AND t.voided_at < v_end_ts
    AND (p_register_id IS NULL OR t.register_id = p_register_id)
    AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
    AND (v_method IS NULL OR t.payment_method = v_method);

  v_src_net := v_src_net_created - v_src_net_voided;
  v_src_tax := v_src_tax_created - v_src_tax_voided;
  v_src_gross := v_src_gross_created - v_voided_amount;
  v_discounts := v_src_discount_created - v_src_discount_voided;

  IF v_expenses_included THEN
    SELECT COALESCE(SUM(d.amount), 0) INTO v_src_expense
    FROM public.daily_expenses d
    WHERE d.store_id = ANY (v_stores)
      AND d.expense_date BETWEEN v_start AND v_end;
  END IF;

  -- ── Produk: penjualan periode dikurangi pembalik void periode ────────────
  WITH sold AS (
    SELECT ti.product_name,
           SUM(ti.quantity)::BIGINT AS qty,
           SUM(ti.subtotal)::BIGINT AS revenue
    FROM public.transaction_items ti
    JOIN public.transactions t ON t.id = ti.transaction_id
    WHERE t.store_id = ANY (v_stores)
      AND t.created_at >= v_start_ts
      AND t.created_at < v_end_ts
      AND (p_register_id IS NULL OR t.register_id = p_register_id)
      AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
      AND (v_method IS NULL OR t.payment_method = v_method)
    GROUP BY ti.product_name
  ), voided AS (
    SELECT ti.product_name,
           SUM(ti.quantity)::BIGINT AS qty,
           SUM(ti.subtotal)::BIGINT AS revenue
    FROM public.transaction_items ti
    JOIN public.transactions t ON t.id = ti.transaction_id
    WHERE t.store_id = ANY (v_stores)
      AND t.status = 'voided'
      AND t.voided_at >= v_start_ts
      AND t.voided_at < v_end_ts
      AND (p_register_id IS NULL OR t.register_id = p_register_id)
      AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
      AND (v_method IS NULL OR t.payment_method = v_method)
    GROUP BY ti.product_name
  ), merged AS (
    SELECT COALESCE(s.product_name, v.product_name) AS product_name,
           COALESCE(s.qty, 0) - COALESCE(v.qty, 0) AS qty,
           COALESCE(s.revenue, 0) - COALESCE(v.revenue, 0) AS revenue
    FROM sold s
    FULL OUTER JOIN voided v ON v.product_name = s.product_name
  )
  SELECT
    COALESCE(jsonb_agg(jsonb_build_object(
      'product_name', product_name,
      'quantity', qty,
      'revenue', revenue
    ) ORDER BY qty DESC, revenue DESC, product_name), '[]'::JSONB),
    COALESCE(SUM(revenue), 0),
    COALESCE(SUM(qty), 0)
  INTO v_products, v_product_subtotal, v_product_qty
  FROM merged
  WHERE qty <> 0 OR revenue <> 0;

  -- ── Breakdown metode bayar ───────────────────────────────────────────────
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'method', method,
    'count', tx_count,
    'net_sales', net_sales,
    'tax', tax,
    'gross', gross,
    'cash_impact', cash_impact
  ) ORDER BY method), '[]'::JSONB)
  INTO v_methods
  FROM (
    SELECT
      payment_method AS method,
      COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count,
      COALESCE(SUM(CASE WHEN account = 'sales_revenue'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
      COALESCE(SUM(CASE WHEN account = 'sales_tax'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS tax,
      COALESCE(SUM(CASE WHEN account = 'payment_receipt'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS gross,
      COALESCE(SUM(cash_impact), 0) AS cash_impact
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND occurred_at >= v_start_ts
      AND occurred_at < v_end_ts
      AND payment_method IS NOT NULL
      AND (p_register_id IS NULL OR register_id = p_register_id)
      AND (p_shift_id IS NULL OR shift_id = p_shift_id)
      AND (v_method IS NULL OR payment_method = v_method)
    GROUP BY payment_method
  ) m;

  -- ── Deret harian (selalu lengkap, termasuk hari nol) ─────────────────────
  WITH days AS (
    SELECT generate_series(v_start, v_end, INTERVAL '1 day')::DATE AS day
  ), ledger_day AS (
    SELECT
      (occurred_at AT TIME ZONE 'Asia/Jakarta')::DATE AS day,
      COALESCE(SUM(CASE WHEN account = 'sales_revenue'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
      COALESCE(SUM(CASE WHEN account = 'sales_tax'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS tax,
      COALESCE(SUM(CASE WHEN account = 'payment_receipt'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS gross,
      COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND occurred_at >= v_start_ts
      AND occurred_at < v_end_ts
      AND (p_register_id IS NULL OR register_id = p_register_id)
      AND (p_shift_id IS NULL OR shift_id = p_shift_id)
      AND (v_method IS NULL OR payment_method = v_method)
    GROUP BY 1
  ), expense_day AS (
    SELECT
      ((metadata ->> 'expense_date')::DATE) AS day,
      COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END), 0) AS expenses
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND source_type IN ('expense', 'expense_void')
      AND account = 'operating_expense'
      AND v_expenses_included
      AND ((metadata ->> 'expense_date')::DATE) BETWEEN v_start AND v_end
    GROUP BY 1
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'date', d.day,
    'net_sales', COALESCE(l.net_sales, 0),
    'tax', COALESCE(l.tax, 0),
    'gross', COALESCE(l.gross, 0),
    'expenses', COALESCE(e.expenses, 0),
    'operating_result', COALESCE(l.net_sales, 0) - COALESCE(e.expenses, 0),
    'transaction_count', COALESCE(l.tx_count, 0)
  ) ORDER BY d.day), '[]'::JSONB)
  INTO v_daily
  FROM days d
  LEFT JOIN ledger_day l ON l.day = d.day
  LEFT JOIN expense_day e ON e.day = d.day;

  -- ── Deret per jam (hanya bila rentang satu hari) ─────────────────────────
  -- Grafik "Tren Pendapatan" harian memakai deret ini supaya bentuk grafik
  -- dan angkanya berasal dari server, bukan dihitung ulang dari daftar
  -- transaksi di perangkat.
  IF v_days = 1 THEN
    WITH hours AS (
      SELECT generate_series(0, 23) AS hour
    ), ledger_hour AS (
      SELECT
        EXTRACT(HOUR FROM (occurred_at AT TIME ZONE 'Asia/Jakarta'))::INT AS hour,
        COALESCE(SUM(CASE WHEN account = 'sales_revenue'
          THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
        COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count
      FROM public.financial_ledger_entries
      WHERE store_id = ANY (v_stores)
        AND occurred_at >= v_start_ts
        AND occurred_at < v_end_ts
        AND (p_register_id IS NULL OR register_id = p_register_id)
        AND (p_shift_id IS NULL OR shift_id = p_shift_id)
        AND (v_method IS NULL OR payment_method = v_method)
      GROUP BY 1
    )
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'hour', h.hour,
      'net_sales', COALESCE(l.net_sales, 0),
      'transaction_count', COALESCE(l.tx_count, 0)
    ) ORDER BY h.hour), '[]'::JSONB)
    INTO v_hourly
    FROM hours h
    LEFT JOIN ledger_hour l ON l.hour = h.hour;
  ELSE
    v_hourly := '[]'::JSONB;
  END IF;

  -- ── Daftar pengeluaran (untuk tabel laporan dan Excel) ───────────────────
  IF v_expenses_included THEN
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', d.id,
      'date', d.expense_date,
      'category_id', d.category_id,
      'category', COALESCE(c.name, 'Lain-lain'),
      'category_icon', c.icon,
      'description', d.description,
      'amount', d.amount,
      'store_id', d.store_id,
      'created_at', d.created_at
    ) ORDER BY d.expense_date, d.created_at), '[]'::JSONB)
    INTO v_expenses
    FROM public.daily_expenses d
    LEFT JOIN public.expense_categories c ON c.id = d.category_id
    WHERE d.store_id = ANY (v_stores)
      AND d.expense_date BETWEEN v_start AND v_end;
  ELSE
    v_expenses := '[]'::JSONB;
  END IF;

  -- ── Rekonsiliasi ledger vs tabel sumber ──────────────────────────────────
  v_checks := jsonb_build_array(
    jsonb_build_object(
      'name', 'net_sales',
      'ledger', v_net_sales,
      'source', v_src_net,
      'difference', v_net_sales - v_src_net,
      'matches', v_net_sales = v_src_net
    ),
    jsonb_build_object(
      'name', 'tax',
      'ledger', v_tax,
      'source', v_src_tax,
      'difference', v_tax - v_src_tax,
      'matches', v_tax = v_src_tax
    ),
    jsonb_build_object(
      'name', 'gross_receipts',
      'ledger', v_gross,
      'source', v_src_gross,
      'difference', v_gross - v_src_gross,
      'matches', v_gross = v_src_gross
    ),
    jsonb_build_object(
      'name', 'expenses',
      'ledger', v_expense_total,
      'source', v_src_expense,
      'difference', v_expense_total - v_src_expense,
      'matches', v_expense_total = v_src_expense
    ),
    jsonb_build_object(
      'name', 'product_bridge',
      'ledger', v_net_sales,
      'source', v_product_subtotal - v_discounts,
      'difference', v_net_sales - (v_product_subtotal - v_discounts),
      'matches', v_net_sales = (v_product_subtotal - v_discounts)
    )
  );

  v_totals := jsonb_build_object(
    'net_sales', v_net_sales,
    'discounts', v_discounts,
    'tax', v_tax,
    'gross_receipts', v_gross,
    'cash_receipts', v_cash,
    'non_cash_receipts', v_non_cash,
    'expenses', v_expense_total,
    'operating_result', v_net_sales - v_expense_total,
    'transaction_count', v_tx_count,
    'average_ticket', CASE WHEN v_tx_count > 0
      THEN (v_net_sales / v_tx_count) ELSE 0 END,
    'voided_count', v_voided_count,
    'voided_amount', v_voided_amount,
    'product_subtotal', v_product_subtotal,
    'product_quantity', v_product_qty,
    'cash_ledger_net', v_cash_ledger_net,
    'opening_cash_total', v_opening
  );

  RETURN jsonb_build_object(
    'meta', jsonb_build_object(
      'start_date', v_start,
      'end_date', v_end,
      'timezone', 'Asia/Jakarta',
      'scope', lower(btrim(COALESCE(p_scope, 'store'))),
      'store_ids', to_jsonb(v_stores),
      'store_names', v_store_names,
      'register_id', p_register_id,
      'shift_id', p_shift_id,
      'payment_method', v_method,
      'payment_method_applies_to', 'sales',
      'expenses_included', v_expenses_included,
      'days', v_days,
      'generated_at', timezone('utc'::text, now())
    ),
    'totals', v_totals,
    'payment_methods', v_methods,
    'daily', v_daily,
    'hourly', v_hourly,
    'products', v_products,
    'expenses', v_expenses,
    'reconciliation', jsonb_build_object(
      'balanced', NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements(v_checks) c
        WHERE NOT COALESCE((c ->> 'matches')::BOOLEAN, FALSE)
      ),
      'checks', v_checks
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) TO authenticated;

COMMENT ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) IS
  'Laporan keuangan server-authoritative: penjualan bersih tanpa pajak, pajak terpisah, kas fisik hanya dari cash_impact, plus rekonsiliasi ledger vs sumber.';

-- ── 3. Ringkasan satu hari (Rekap Kas) ──────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_financial_day_summary(
  p_date DATE,
  p_store_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_report JSONB;
  v_expenses JSONB;
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses rekap kas ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Tanggal rekap wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_store_id IS NOT NULL AND p_store_id <> v_store THEN
    RAISE EXCEPTION 'Rekap kas hanya untuk cabang aktif'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.require_store_permission(v_store, 'reports.view');

  v_report := public.get_financial_report(
    p_date, p_date, 'store', v_store, NULL, NULL, NULL
  );

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', d.id,
    'expense_date', d.expense_date,
    'category_id', d.category_id,
    'category_name', COALESCE(c.name, 'Lain-lain'),
    'category_icon', c.icon,
    'amount', d.amount,
    'description', d.description,
    'created_at', d.created_at
  ) ORDER BY d.created_at DESC), '[]'::JSONB)
  INTO v_expenses
  FROM public.daily_expenses d
  LEFT JOIN public.expense_categories c ON c.id = d.category_id
  WHERE d.store_id = v_store AND d.expense_date = p_date;

  RETURN jsonb_build_object(
    'date', p_date,
    'totals', v_report -> 'totals',
    'reconciliation', v_report -> 'reconciliation',
    'expenses', v_expenses
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  TO authenticated;

-- ── 4. get_daily_summaries: definisi angka disamakan ────────────────────────
-- Perubahan dari versi lama:
--   * pemasukan = SUM(subtotal - diskon) - pembalik void, bukan SUM(subtotal)
--   * total_discount dilaporkan (sebelumnya tidak ada)
--   * net_profit = pemasukan - pengeluaran (identitas sama, angka diskon benar)
--   * void dihitung pada tanggal void-nya, sama seperti entri pembalik ledger
CREATE OR REPLACE FUNCTION public.get_daily_summaries(p_days INTEGER DEFAULT 7)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_days INTEGER;
  v_from DATE;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));
  v_from := v_today - (v_days - 1);

  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::JSONB)
    FROM (
      SELECT
        d.day::DATE AS day,
        jsonb_build_object(
          'date', d.day::DATE,
          'total_income', COALESCE(s.income, 0) - COALESCE(v.income, 0),
          'total_discount', COALESCE(s.discount, 0) - COALESCE(v.discount, 0),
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
          (timezone('Asia/Jakarta', created_at))::DATE AS day,
          SUM(GREATEST(0, COALESCE(subtotal, total_amount, 0)
            - COALESCE(discount_amount, 0)))::INTEGER AS income,
          SUM(COALESCE(discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(tax_amount, 0))::INTEGER AS tax,
          SUM(total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND (timezone('Asia/Jakarta', created_at))::DATE >= v_from
        GROUP BY 1
      ) s ON s.day = d.day::DATE
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', voided_at))::DATE AS day,
          SUM(GREATEST(0, COALESCE(subtotal, total_amount, 0)
            - COALESCE(discount_amount, 0)))::INTEGER AS income,
          SUM(COALESCE(discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(tax_amount, 0))::INTEGER AS tax,
          SUM(total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'voided'
          AND voided_at IS NOT NULL
          AND (timezone('Asia/Jakarta', voided_at))::DATE >= v_from
        GROUP BY 1
      ) v ON v.day = d.day::DATE
      LEFT JOIN (
        SELECT expense_date AS day, SUM(amount)::INTEGER AS expense
        FROM public.daily_expenses
        WHERE store_id = v_store
          AND expense_date >= v_from
        GROUP BY 1
      ) e ON e.day = d.day::DATE
    ) s
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries(INTEGER) IS
  'Ringkasan harian: pemasukan = subtotal - diskon (tanpa pajak) dikurangi pembalik void pada tanggal void, diskon dan pajak dilaporkan terpisah, laba = pemasukan - pengeluaran.';
