-- =======================================================
-- FIX: Tambahkan kolom subtotal dan tax_amount yang hilang
-- pada tabel transactions
-- =======================================================

-- 1. Tambah kolom subtotal dan tax_amount ke tabel transactions
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS subtotal INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tax_amount INTEGER NOT NULL DEFAULT 0;

-- 2. Backfill nilai subtotal & tax_amount untuk transaksi lama (jika ada)
UPDATE public.transactions
SET subtotal = COALESCE(subtotal, total_amount),
    tax_amount = COALESCE(tax_amount, 0)
WHERE subtotal IS NULL OR subtotal = 0;

-- 3. Beri komentar dokumentasi kolom
COMMENT ON COLUMN public.transactions.subtotal IS 'Subtotal sebelum diskon transaksi dan pajak';
COMMENT ON COLUMN public.transactions.tax_amount IS 'Nominal pajak transaksi';
