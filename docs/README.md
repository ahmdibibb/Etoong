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

## Status per 11 November 2026

- Phase 0, Phase 1A, Phase 1B, dan Phase 2 telah diimplementasikan.
- Phase 2 telah melewati integrasi dan verifikasi hosted yang terdokumentasi.
- Phase 3 Foundation dan Expand tersedia di migration aktif dan telah diverifikasi secara lokal.
- Phase 3 belum selesai karena hosted rollout, device smoke, dan Product Owner UAT belum dilakukan.
- Phase 3 Enforce tetap di `supabase/deferred_migrations` dan memerlukan approval khusus.
- Offline Saved Order sudah tersedia. Offline cash sale belum tersedia.
- Absensi dan Rekap Kas memiliki implementasi, tetapi masih dikunci feature flag.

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
