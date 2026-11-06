-- ============================================================================
-- PHASE 0: SECURITY READINESS
--
-- 1. Tenant binding pada profiles.store_id tidak dapat diubah oleh client.
-- 2. Tulis produk memerlukan izin RBAC products.manage selain store scope.
--
-- Forward-only dan idempotent. Perubahan tenant tetap dilakukan oleh trigger
-- atau RPC SECURITY DEFINER yang diaudit, bukan lewat update tabel dari client.
-- ============================================================================

-- Profil tetap dapat dibaca oleh pemiliknya. Update client dibatasi ke data
-- profil non-tenant; id dan store_id tidak mendapat column privilege UPDATE.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (
    id = auth.uid()
    AND store_id = public.current_store_id()
  );

REVOKE UPDATE ON public.profiles FROM authenticated, anon;
GRANT UPDATE (full_name, email) ON public.profiles TO authenticated;

-- Policy baca produk tidak diubah. Kasir dan staf yang sah tetap dapat membaca
-- katalog toko, tetapi mutasi langsung membutuhkan products.manage.
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can create own products" ON public.products;
DROP POLICY IF EXISTS "Users can update own products" ON public.products;
DROP POLICY IF EXISTS "Users can delete own products" ON public.products;
DROP POLICY IF EXISTS "Users can create store products" ON public.products;
DROP POLICY IF EXISTS "Users can update store products" ON public.products;
DROP POLICY IF EXISTS "Users can delete store products" ON public.products;
DROP POLICY IF EXISTS "Store can create products" ON public.products;
DROP POLICY IF EXISTS "Store can update products" ON public.products;
DROP POLICY IF EXISTS "Store can delete products" ON public.products;

CREATE POLICY "Store can create products"
  ON public.products FOR INSERT TO authenticated
  WITH CHECK (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

CREATE POLICY "Store can update products"
  ON public.products FOR UPDATE TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  )
  WITH CHECK (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

CREATE POLICY "Store can delete products"
  ON public.products FOR DELETE TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

COMMENT ON POLICY "Users can update own profile" ON public.profiles IS
  'Client hanya dapat mengubah kolom profil non-tenant; store_id tidak memiliki UPDATE privilege.';
COMMENT ON POLICY "Store can create products" ON public.products IS
  'Insert produk memerlukan scope toko aktif dan izin products.manage.';
COMMENT ON POLICY "Store can update products" ON public.products IS
  'Update produk memerlukan scope toko aktif dan izin products.manage.';
COMMENT ON POLICY "Store can delete products" ON public.products IS
  'Delete produk memerlukan scope toko aktif dan izin products.manage.';
