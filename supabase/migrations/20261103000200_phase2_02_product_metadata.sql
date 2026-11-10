-- ============================================================================
-- PHASE 2 / SPRINT 4 — P2-02: METADATA PRODUK
--
-- Additive & idempotent. Menambah SKU/barcode (unik per toko bila diisi),
-- satuan, harga beli, klasifikasi jasa, batas stok minimum, foto.
-- Tidak menyentuh produk existing selain backfill kolom baru secara aman.
-- ============================================================================

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS sku TEXT,
  ADD COLUMN IF NOT EXISTS barcode TEXT,
  ADD COLUMN IF NOT EXISTS unit TEXT,
  ADD COLUMN IF NOT EXISTS purchase_price INTEGER,
  ADD COLUMN IF NOT EXISTS is_service BOOLEAN,
  ADD COLUMN IF NOT EXISTS min_stock INTEGER,
  ADD COLUMN IF NOT EXISTS image_url TEXT,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN;

-- Backfill sekali saja (kolom dibiarkan nullable sampai nilai aman terisi).
UPDATE public.products SET unit = 'pcs' WHERE unit IS NULL;
UPDATE public.products SET min_stock = 0 WHERE min_stock IS NULL;
UPDATE public.products SET is_active = TRUE WHERE is_active IS NULL;

-- Produk lama yang tidak melacak stok berperilaku seperti jasa/non-stok.
-- Harga beli TIDAK dikarang: tetap NULL sampai pemilik mengisi.
UPDATE public.products
SET is_service = NOT COALESCE(track_stock, FALSE)
WHERE is_service IS NULL;

ALTER TABLE public.products
  ALTER COLUMN unit SET DEFAULT 'pcs',
  ALTER COLUMN min_stock SET DEFAULT 0,
  ALTER COLUMN is_active SET DEFAULT TRUE,
  ALTER COLUMN is_service SET DEFAULT FALSE;

ALTER TABLE public.products
  ALTER COLUMN unit SET NOT NULL,
  ALTER COLUMN min_stock SET NOT NULL,
  ALTER COLUMN is_active SET NOT NULL,
  ALTER COLUMN is_service SET NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_purchase_price_non_negative'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_purchase_price_non_negative
      CHECK (purchase_price IS NULL OR purchase_price >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_min_stock_non_negative'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_min_stock_non_negative
      CHECK (min_stock >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_unit_not_blank'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_unit_not_blank
      CHECK (btrim(unit) <> '');
  END IF;
END
$$;

-- SKU/barcode unik per toko HANYA bila diisi (string kosong = tidak diisi).
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_store_sku_unique
  ON public.products (store_id, upper(btrim(sku)))
  WHERE sku IS NOT NULL AND btrim(sku) <> '';

CREATE UNIQUE INDEX IF NOT EXISTS idx_products_store_barcode_unique
  ON public.products (store_id, btrim(barcode))
  WHERE barcode IS NOT NULL AND btrim(barcode) <> '';

CREATE INDEX IF NOT EXISTS idx_products_store_active
  ON public.products (store_id, is_active);

-- Sanitasi nilai kosong menjadi NULL supaya constraint unik tidak bertenista.
UPDATE public.products SET sku = NULL WHERE sku IS NOT NULL AND btrim(sku) = '';
UPDATE public.products SET barcode = NULL WHERE barcode IS NOT NULL AND btrim(barcode) = '';

COMMENT ON COLUMN public.products.sku IS 'Kode internal produk, unik per toko bila diisi.';
COMMENT ON COLUMN public.products.barcode IS 'Barcode produk, unik per toko bila diisi.';
COMMENT ON COLUMN public.products.purchase_price IS 'Harga beli terakhir/manual; NULL bila belum diketahui (jangan dikarang).';
COMMENT ON COLUMN public.products.is_service IS 'TRUE = jasa/non-stok; tidak pernah menghasilkan mutasi stok.';
COMMENT ON COLUMN public.products.min_stock IS 'Ambang peringatan stok rendah (bukan pembatas transaksi).';
