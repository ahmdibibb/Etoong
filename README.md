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

Database `Etoong Dev` sudah memuat 27 migration, terakhir
`20261118000000_phase2_14_role_enforcement.sql` (PK-04a: penegakan role,
pengeluaran, pajak/harga, absensi, audit, dan void dengan PIN). Fase B,
postflight, dan smoke hosted selesai pada 17 November 2026. Detail ada di
`docs/PK04A_ROLE_ENFORCEMENT_DB_PUSH_REVIEW.md`. Status bukan `device tested`,
`UAT passed`, atau `production ready`; build aplikasi baru belum dirilis.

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
