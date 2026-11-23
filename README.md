# Etoong

Etoong adalah aplikasi POS dan manajemen operasional UMKM berbasis Flutter, Riverpod, Supabase, PostgreSQL, dan Drift. Sistem mendukung multi-tenant, banyak cabang, produk dan persediaan, Saved Order, register, cash shift, serta fondasi offline-first.

## Dokumentasi

- [PK-07: perbaikan UX dan bug](docs/PK07_DESIGN.md): Fase A selesai, terverifikasi lokal 21 November 2026, tanpa migration.
- [PK-06b: Karyawan tanpa email](docs/PK06B_DESIGN.md): Fase A dan Fase B selesai di `Etoong Dev` (bukti di [PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md](docs/PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md)).

- [Indeks dokumentasi](docs/README.md)
- [Visi produk](docs/PRODUCT.md)
- [Arsitektur](docs/ARCHITECTURE.md)
- [Roadmap](docs/ROADMAP.md)
- [Database dan operasi](docs/DATABASE.md)
- [Quality gates](docs/QUALITY.md)

## Status singkat

Maintenance struktur (23 November 2026, `verified locally`): file layar besar
dipecah menjadi widget per file tanpa perubahan perilaku, kode mati dihapus, dan
dokumentasi disinkronkan. Gate lokal: `flutter analyze` 0 isu, `flutter test`
1.197 lulus dan 18 dilewati (temuan A14b, overflow pratinjau struk), PGlite
513/513, Edge 56/56, `build:fresh` dan `smoke:fresh` PASS, APK debug exit 0.
Rincian dan utang teknis yang tersisa ada di `docs/QUALITY.md`; peta pemindahan
file ada di `docs/HISTORY.md`. Angka test di paragraf lain di bawah adalah bukti
historis per paketnya.

Migration ke-32, `20261123000000_phase2_19_product_lifecycle.sql` (PK-08), di-push
21 November 2026 menurut
[PK08_DB_PUSH_REVIEW.md](docs/PK08_DB_PUSH_REVIEW.md#hasil-fase-b-21-november-2026).
Paragraf PK-05 berikut mencatat kondisi sebelum PK-08.

Database `Etoong Dev` sudah memuat **31 migration**, terakhir
`20261122000000_phase2_18_business_types.sql` (PK-05: jenis usaha, template
kategori, wilayah usaha, pembersih akun mode kering). Migration itu di-push
20 November 2026; history 31/31, 42 tabel, 193 fungsi.

Revisi PK-05 menyelaraskan 21 jenis usaha dan empat kelompok dengan Lampiran D.
Katalog yang sama dipakai wizard onboarding, dialog cabang, dan Pengaturan.
Fase A diterima PO; **Fase B selesai** dengan smoke tulis 18/18 (percobaan
pertama 8/18 karena skrip mengirim body RPC berupa array, bukan kode produksi;
diperbaiki dan dijalankan ulang penuh), backup
`D:\Etoong-db-backups\20261120_205702_pra_pk05`, row count 38 tabel lama kembali
ke baseline, fixture 0. Hasil gate lokal ada di
[PK05_DESIGN.md](docs/PK05_DESIGN.md#13-hasil-fase-a-lokal-20-november-2026),
bukti Fase B di
[PK05_ONBOARDING_DB_PUSH_REVIEW.md](docs/PK05_ONBOARDING_DB_PUSH_REVIEW.md).
Belum diuji di perangkat nyata, UAT, atau production ready.

PK-07 (perbaikan UX dan bug) selesai dan terverifikasi lokal pada 21 November
2026: menutup `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20`
tanpa migration. Gate lokal: `flutter analyze` 0 isu, `flutter test`
1.132 lulus, `bash tool/verify.sh` lulus, PGlite 504/504, Edge 56/56,
`build:fresh` 46 sumber/42 tabel/193 fungsi. Rincian di
[PK07_DESIGN.md](docs/PK07_DESIGN.md#9-hasil-fase-a-lokal-21-november-2026) dan
`docs/QUALITY.md`. Belum diuji perangkat, belum UAT, belum production ready.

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
