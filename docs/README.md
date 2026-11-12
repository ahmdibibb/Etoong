# Dokumentasi Etoong

Dokumentasi aktif Etoong dibatasi menjadi satu file per topik. Dokumen lama per fase, proposal, prompt agen, dan laporan operasional berulang telah diringkas agar status produk tidak saling bertentangan.

## Dokumen aktif

| File | Isi |
|---|---|
| [PRODUCT.md](PRODUCT.md) | Visi produk, ruang lingkup, aktor, kemampuan, dan kondisi implementasi |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Arsitektur aplikasi, model tenant/cabang, keamanan, data flow, dan offline-first |
| [ROADMAP.md](ROADMAP.md) | Master plan sinkronisasi dan urutan implementasi berikutnya |
| [DATABASE.md](DATABASE.md) | Struktur Supabase, migration, deployment, backup, dan recovery |
| [QUALITY.md](QUALITY.md) | Quality gates, test commands, UAT, dan aturan klaim kelulusan |
| [HISTORY.md](HISTORY.md) | Ringkasan Phase 0 sampai Phase 3 dan riwayat hosted staging |
| [SESSION_MEMORY.md](SESSION_MEMORY.md) | Handoff percakapan, kondisi terakhir, keputusan, dan langkah berikutnya |
| [M2C_M3_FINANCIAL_LEDGER_PLAN.md](M2C_M3_FINANCIAL_LEDGER_PLAN.md) | Kontrak dan hasil implementasi M2C financial ledger + M3 laporan/Excel |
| [M2C_M3_DB_PUSH_REVIEW.md](M2C_M3_DB_PUSH_REVIEW.md) | Paket review `db push` M2C/M3: SQL, dampak, backup/dry-run, verifikasi |

## Status per 12 November 2026

- Phase 0, Phase 1A, Phase 1B, dan Phase 2 telah diimplementasikan.
- Phase 2 telah melewati integrasi dan verifikasi hosted yang terdokumentasi.
- Phase 3 Foundation, Expand, dan **Enforce** sudah diterapkan ke hosted `Etoong Dev`; hosted Enforce test 9/9 lulus.
- Phase 3 belum `production ready` karena real-device smoke dan Product Owner UAT belum dilakukan.
- Phase 4 (kategori produk) dan Phase 5 (karyawan/absensi) sudah diterapkan ke hosted; hosted Phase 4/5 test 27/27 lulus.
- M2C financial ledger dan M3 laporan/Excel **terverifikasi lokal** (PGlite 180/180, Flutter 434/434) tetapi **belum** di-push ke hosted; lihat `M2C_M3_DB_PUSH_REVIEW.md`.
- `deferred_migrations/` kosong.
- Absensi dan Rekap Kas kini aktif (`isAbsensiEnabled` dan `isRekapKasEnabled` bernilai `true`) dengan overflow UI yang sudah diperbaiki.
- Offline Saved Order sudah tersedia. Offline cash sale belum tersedia.
- Status `device tested` dan `UAT passed` belum dicapai untuk modul mana pun.

## Urutan membaca

1. Baca `SESSION_MEMORY.md` bila melanjutkan dari chat baru.
2. Baca `PRODUCT.md` untuk memahami produk.
3. Baca `ARCHITECTURE.md` sebelum mengubah domain, keamanan, atau data.
4. Baca `ROADMAP.md` sebelum memulai milestone baru.
5. Baca `DATABASE.md` sebelum menyentuh Supabase.
6. Jalankan gate di `QUALITY.md` sebelum menyatakan pekerjaan selesai.

## Aturan dokumentasi

- Perbarui file topik yang sudah ada. Jangan membuat laporan baru untuk setiap sesi.
- Bedakan status `implemented`, `verified locally`, `deployed`, `device tested`, dan `production ready`.
- Hasil test lama adalah bukti historis, bukan bukti kondisi source saat ini.
- Detail lama yang dihapus dapat dipulihkan dari riwayat Git sebelum konsolidasi 11 November 2026.
