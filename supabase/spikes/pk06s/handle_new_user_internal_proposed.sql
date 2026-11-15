-- SPIKE PK-06S - SEKALI PAKAI, BUKAN KODE PRODUK.
-- Referensi usulan untuk migration PK-06b. Jangan jalankan pada hosted sebagai
-- bagian spike ini.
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

  IF lower(COALESCE(NEW.raw_user_meta_data->>'etoong_internal', 'false')) =
     'true' THEN
    RETURN NEW;
  END IF;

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

-- Pembersih akun tak terverifikasi D-02 kelak harus mempertahankan akun bila:
-- 1. raw_user_meta_data->>'etoong_internal' = 'true'; atau
-- 2. email_confirmed_at terisi.
-- Spike membuat akun internal dengan email_confirm = true dan menguji kedua
-- penanda tersebut. SQL pembersih D-02 belum ada dan tidak diubah di sini.
