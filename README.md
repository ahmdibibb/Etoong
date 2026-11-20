# Etoong

Etoong adalah aplikasi POS dan manajemen operasional UMKM berbasis Flutter, Riverpod, Supabase, PostgreSQL, dan Drift. Sistem mendukung multi-tenant, banyak cabang, produk dan persediaan, Saved Order, register, cash shift, serta fondasi offline-first.

## Dokumentasi

- [PK-06b: Karyawan tanpa email](docs/PK06B_DESIGN.md): Fase A lokal; Fase B hosted belum dijalankan.

- [Indeks dokumentasi](docs/README.md)
- [Visi produk](docs/PRODUCT.md)
- [Arsitektur](docs/ARCHITECTURE.md)
- [Roadmap](docs/ROADMAP.md)
- [Database dan operasi](docs/DATABASE.md)
- [Quality gates](docs/QUALITY.md)

## Status singkat

Database `Etoong Dev` sudah memuat 30 migration, terakhir
`20261121000000_phase2_17_auto_lock_grant.sql` (PK-06c-grant). Migration
PK-05 `20261122000000_phase2_18_business_types.sql` (jenis usaha, template
kategori, wilayah usaha, pembersih akun mode kering) **belum di-push** ke hosted.

Revisi PK-05 Fase A menyelaraskan 21 jenis usaha dan empat kelompok dengan
Lampiran D. Katalog yang sama dipakai wizard onboarding, dialog cabang, dan
Pengaturan. Fase A menunggu review ulang; Fase B belum dimulai. Hasil gate lokal
ada di [PK05_DESIGN.md](docs/PK05_DESIGN.md#13-hasil-fase-a-lokal-20-november-2026).

PK-04b (Flutter) Fase A selesai dan terverifikasi lokal pada 17 November 2026:
gate rute, drawer/rail, pintasan, dan tombol mengikuti matriks izin. Rincian di
`docs/PK04B_DESIGN.md` §16 dan `docs/QUALITY.md`.

## Menjalankan aplikasi

```powershell
flutter pub get
flutter run
```

Konfigurasi Supabase diberikan melalui `SUPABASE_URL` dan `SUPABASE_ANON_KEY`. Jangan commit secret atau file `.env`.

## Verifikasi utama

```powershell
flutter analyze
flutter test
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests test
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
```

Lihat `docs/QUALITY.md` sebelum menyatakan perubahan selesai.
