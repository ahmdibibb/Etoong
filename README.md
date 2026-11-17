# Etoong

Etoong adalah aplikasi POS dan manajemen operasional UMKM berbasis Flutter, Riverpod, Supabase, PostgreSQL, dan Drift. Sistem mendukung multi-tenant, banyak cabang, produk dan persediaan, Saved Order, register, cash shift, serta fondasi offline-first.

## Dokumentasi

- [Indeks dokumentasi](docs/README.md)
- [Visi produk](docs/PRODUCT.md)
- [Arsitektur](docs/ARCHITECTURE.md)
- [Roadmap](docs/ROADMAP.md)
- [Database dan operasi](docs/DATABASE.md)
- [Quality gates](docs/QUALITY.md)

## Status singkat

Database `Etoong Dev` sudah memuat 26 migration, terakhir
`20261117000000_phase2_13_shift_close_report.sql` (PK-02: laporan tutup kasir
beku, PIN step-up tutup kasir, gate Buka Kasir). Smoke tulis hosted lulus
18/18 dengan sisa fixture berledger yang dilaporkan jujur di
`docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md`. Status bukan `device tested`,
`UAT passed`, atau `production ready`; build aplikasi baru belum dirilis.

PK-04a Fase A sudah selesai lokal. Migration ke-27
`20261118000000_phase2_14_role_enforcement.sql` dan klien Flutter kompatibel
sudah disiapkan, tetapi hosted belum disentuh. Fase B memerlukan approval
tertulis terpisah.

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
