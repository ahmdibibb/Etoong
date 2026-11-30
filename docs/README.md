# Dokumentasi Etoong

Dokumentasi aktif Etoong dibatasi menjadi satu file per topik. Dokumen lama per fase, proposal, prompt agen, dan laporan operasional berulang telah diringkas agar status produk tidak saling bertentangan.

## Dokumen aktif

| File | Isi |
|---|---|
| [PRD.md](PRD.md) | Dokumen produk (satu-satunya): tujuan, pengguna, role, kebutuhan fungsional dan non-fungsional, aturan bisnis, status implementasi, batas klaim |
| [PRODUCT_BLUEPRINT.md](PRODUCT_BLUEPRINT.md) | Kondisi saat ini, alur rinci, matriks role, celah dan bug, keputusan (`D-xx`), paket kerja (`PK-xx`), batas pengerjaan. Berlaku bila bertentangan dengan PRD |
| [PRODUCT.md](PRODUCT.md) | Hanya penunjuk ke PRD dan dokumen terkait |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Arsitektur aplikasi, model tenant/cabang, keamanan, data flow, dan offline-first |
| [ROADMAP.md](ROADMAP.md) | Master plan sinkronisasi dan urutan implementasi berikutnya |
| [DATABASE.md](DATABASE.md) | Struktur Supabase, migration, deployment, backup, dan recovery |
| [CLIENT_ROLLOUT_RUNBOOK.md](CLIENT_ROLLOUT_RUNBOOK.md) | Bootstrap database, Edge/Auth, penandatanganan Android, verifikasi, dan pemulihan per klien |
| [QUALITY.md](QUALITY.md) | Quality gates, test commands, UAT, dan aturan klaim kelulusan |
| [HISTORY.md](HISTORY.md) | Ringkasan Phase 0 sampai Phase 3 dan riwayat hosted staging |
| [SESSION_MEMORY.md](SESSION_MEMORY.md) | Handoff percakapan, kondisi terakhir, keputusan, dan langkah berikutnya |
| [M2C_M3_FINANCIAL_LEDGER_PLAN.md](M2C_M3_FINANCIAL_LEDGER_PLAN.md) | Kontrak dan hasil implementasi M2C financial ledger + M3 laporan/Excel |
| [M2C_M3_DB_PUSH_REVIEW.md](M2C_M3_DB_PUSH_REVIEW.md) | Paket review `db push` M2C/M3: SQL, dampak, backup/dry-run, verifikasi |
| [ALUR_PRODUK.md](ALUR_PRODUK.md) | Alur produk dan keputusan PO |
| [PLAN_ALUR_PRODUK.md](PLAN_ALUR_PRODUK.md) | Plan, task, keputusan terbuka, format laporan, dan pelacakan |
| [PK01_M2D_DB_PUSH_REVIEW.md](PK01_M2D_DB_PUSH_REVIEW.md) | Bukti deployment PK-01 (M2D): SQL, backup, dry-run, push, dan verifikasi hosted |
| [PK03_DATA_HARDENING_DB_PUSH_REVIEW.md](PK03_DATA_HARDENING_DB_PUSH_REVIEW.md) | Bukti deployment PK-03: hardening, backup, push, dan verifikasi hosted read-only |
| [PK06S_SPIKE_REPORT.md](PK06S_SPIKE_REPORT.md) | Laporan spike akun internal dan sesi server: hasil lokal serta hosted S1-S4, data permanen, rekomendasi GO bersyarat, dan batas keputusan |
| [PK06A_PIN_SERVER_DB_PUSH_REVIEW.md](PK06A_PIN_SERVER_DB_PUSH_REVIEW.md) | Paket review PK-06a: objek PIN server, kontrak akses, dampak, bukti Fase A, serta hasil `db push`, verifikasi pasca-push, dan smoke tulis hosted |
| [PK02_DESIGN.md](PK02_DESIGN.md) | Rancangan A0 PK-02 (M2E) yang disetujui PO: laporan tutup kasir beku, PIN step-up, jalur penutupan, dan rencana Flutter |
| [PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md](PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md) | Paket review PK-02 Fase A dan Fase B: objek migration, kontrak v3, penutupan jalur lama, audit tulis langsung, bukti test merah, gate lokal, hasil `db push`, verifikasi pasca-push, smoke tulis hosted 18/18, dan sisa fixture |
| [PK04A_DESIGN.md](PK04A_DESIGN.md) | Rancangan PK-04a yang disetujui: penegakan role server, RPC pengeluaran, audit, dan void dengan PIN |
| [PK04A_ROLE_ENFORCEMENT_DB_PUSH_REVIEW.md](PK04A_ROLE_ENFORCEMENT_DB_PUSH_REVIEW.md) | Bukti Fase A dan Fase B PK-04a: backup, push, postflight, smoke hosted, dan fixture ledger yang dipertahankan |
| [PK04B_DESIGN.md](PK04B_DESIGN.md) | Rancangan dan status implementasi PK-04b: gate rute, menu, dan tombol Flutter, matriks 30 rute × 5 peran, Rekap Kas dua mode, serta bukti gate lokal Fase A |
| [PK05_DESIGN.md](PK05_DESIGN.md) | PK-05 (onboarding dan jenis usaha): audit, model data jenis usaha dan template, RPC, penghentian seed kategori, P-02/P-03, Flutter, rencana uji, tinjauan skill, dan hasil Fase A |
| [PK05_ONBOARDING_DB_PUSH_REVIEW.md](PK05_ONBOARDING_DB_PUSH_REVIEW.md) | PK-05: objek migration, dampak hosted, daftar periksa, dan bukti Fase B (dieksekusi ke `Etoong Dev` 20 November 2026, smoke tulis 18/18) |
| [PK06B_DESIGN.md](PK06B_DESIGN.md) | Rancangan PK-06b (karyawan tanpa email). Status deployment ada di dokumen review di bawahnya |
| [PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md](PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md) | Review migration dan hosted deploy PK-06b: Fase A dan Fase B selesai di `Etoong Dev` |
| [PK06C_DESIGN.md](PK06C_DESIGN.md) | PK-06c: perangkat terdaftar, masuk nama + PIN, kunci otomatis, dan nasib jalur lama (bagian 10) |
| [PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md) | Review dan bukti Fase B PK-06c beserta perbaikan grant |
| [PK07_DESIGN.md](PK07_DESIGN.md) | PK-07: perbaikan UX dan bug, beserta hasil Fase A lokal |
| [PK08_DESIGN.md](PK08_DESIGN.md) | PK-08: kategori produk dan nonaktifkan produk |
| [PK08_DB_PUSH_REVIEW.md](PK08_DB_PUSH_REVIEW.md) | Paket review dan hasil `db push` PK-08 (Fase B 21 November 2026) |
| [UAT_CHECKLIST.md](UAT_CHECKLIST.md) | Checklist uji manual per fitur dan per peran untuk PO di perangkat nyata |

## Status per 17 November 2026

- Phase 0, Phase 1A, Phase 1B, dan Phase 2 telah diimplementasikan.
- Phase 2 telah melewati integrasi dan verifikasi hosted yang terdokumentasi.
- Phase 3 Foundation, Expand, dan **Enforce** sudah diterapkan ke hosted `Etoong Dev`; hosted Enforce test 9/9 lulus.
- Phase 3 belum `production ready` karena real-device smoke dan Product Owner UAT belum dilakukan.
- Phase 4 (kategori produk) dan Phase 5 (karyawan/absensi) sudah diterapkan ke hosted; hosted Phase 4/5 test kini 29/29 lulus (naik dari 27/27 setelah cakupan PK-06a ditambahkan).
- M2C financial ledger dan M3 laporan/Excel terverifikasi lokal (PGlite 180/180, Flutter 434/434), sudah di-push ke hosted, dan smoke jalur tulis hosted sudah dijalankan; lihat `M2C_M3_DB_PUSH_REVIEW.md` bagian 9/9a.
- PK-01 (M2D) sudah diterapkan ke hosted `Etoong Dev`; gate hosted dan row count 33/33 lulus. Smoke tulis M2D tidak dijalankan.
- PK-03 hardening data sudah diterapkan ke hosted `Etoong Dev`; saat PK-03 history 24/24, kini 26/26 setelah PK-06a dan PK-02. Policy/grant/fungsi dan row count terverifikasi read-only. Smoke tulis serta uji JWT/RLS hosted dengan sesi pengguna untuk PK-03 belum dijalankan.
- PK-06s selesai (S1-S4). Rekomendasi akhir GO bersyarat untuk PK-06b/PK-06c; app metadata untuk state keamanan NO-GO. Fungsi spike sudah dihapus dan `functions list` kosong. `OPS-ROLLOUT.T1` belum dikerjakan.
- PK-06a Fase A selesai dan terverifikasi lokal: PIN akun dan PIN karyawan di-hash dan diverifikasi server, hitungan gagal dan kunci 15 menit, bukti PIN sekali pakai, absensi 2-arg. Fase B: Gate 0–3 lulus, `db push` satu migration `20261116000000` selesai 16 November 2026, verifikasi pasca-push read-only lulus, dan smoke tulis hosted lulus (Phase 4/5 29/29, konkurensi PK-06a 9/9) dengan fixture dibersihkan. Urutan pemasangan wajib database dulu, build aplikasi baru sesudahnya; build baru belum dirilis.
- PK-02 (M2E) **sudah Deployed ke Etoong Dev** (Fase A + Fase B, 17 November 2026): laporan tutup kasir beku (`close_report` + `close_report_version`), PIN step-up dengan TTL per tujuan dan satu bukti hidup per pengguna+tujuan, satu jalur penutupan `close_cash_shift_v3` (jalur lama `0A000`, trigger guard tetap berlaku untuk `service_role`/`postgres`), alur tutup 4 langkah dengan cetak dari respons final, serta gate "Buka Kasir" yang hanya mengunci peran ber-`shift.open`. Gate lokal: analyze 0 isu, Flutter 533/533, PGlite 275/275, build/smoke fresh dan `tool/verify.sh` lulus. Gate hosted: backup `20261116_151208_pra_PK02`, dry-run satu migration, `db push` `20261117000000`, history 26/26 tanpa mismatch, verifikasi pasca-push read-only lulus, smoke tulis **18/18**, regresi Phase 4/5 29/29, enforce 9/9, v2 register 21/21, PK-06a 8/9 (kegagalan `amr` murni skew jam). Sisa fixture yang ditahan ledger append-only dilaporkan persis. Build aplikasi baru belum dirilis; status bukan `device tested`, `UAT passed`, atau `production ready`.
- PK-04a Fase A dan Fase B selesai pada `Etoong Dev`: history 27/27, matriks 28 izin/76 pasangan, T9 Flutter minimum, postflight, dan smoke hosted lulus.
- PK-04b (Flutter) Fase A selesai dan terverifikasi lokal pada 17 November 2026: gate rute, drawer/rail, pintasan, dan tombol mengikuti matriks izin. Gate lokal: `flutter analyze` 0 isu, `flutter test` 812/812, test khusus PK-04b 299/299, PGlite tetap 358/358, `build:fresh` dan `smoke:fresh` PASS, `flutter build apk --debug` exit 0. Tidak ada migration atau perubahan server. Belum ada uji perangkat, JWT/RLS hosted nyata, atau UAT per peran.
- `deferred_migrations/` kosong.
- Absensi dan Rekap Kas kini aktif (`isAbsensiEnabled` dan `isRekapKasEnabled` bernilai `true`) dengan overflow UI yang sudah diperbaiki.
- Offline Saved Order sudah tersedia. Offline cash sale belum tersedia.
- Status `device tested` dan `UAT passed` belum dicapai untuk modul mana pun.

## Urutan membaca

1. Baca `SESSION_MEMORY.md` bila melanjutkan dari chat baru.
2. Baca `PRD.md` untuk memahami produk, lalu `PRODUCT_BLUEPRINT.md` untuk alur, role, dan paket kerja.
3. Baca `ARCHITECTURE.md` sebelum mengubah domain, keamanan, atau data.
4. Baca `ROADMAP.md` sebelum memulai milestone baru.
5. Baca `DATABASE.md` sebelum menyentuh Supabase.
6. Jalankan gate di `QUALITY.md` sebelum menyatakan pekerjaan selesai.

## Aturan dokumentasi

- Perbarui file topik yang sudah ada. Jangan membuat laporan baru untuk setiap sesi.
- Bedakan status `implemented`, `verified locally`, `deployed`, `device tested`, dan `production ready`.
- Hasil test lama adalah bukti historis, bukan bukti kondisi source saat ini.
- Detail lama yang dihapus dapat dipulihkan dari riwayat Git sebelum konsolidasi 11 November 2026.
