# Review migration dan hosted deploy PK-06b

**Status:** Fase A dan Fase B selesai dan terverifikasi penuh (`Deployed ke Etoong Dev`).

- Migration: `supabase/migrations/20261119000000_phase2_15_employee_accounts.sql` (SHA-256: `A0A49E6DDA7284B4FF72CEBD8E904C78C2B8B36E8DEA00BB3812B429E64F575D`, 1.426 baris).
- S-05: `REVOKE UPDATE (email)` pada `public.profiles`, tanpa grant tingkat tabel
  atau DDL Auth. Policy baca profil sendiri di baseline PGlite meniru schema
  yang sudah ada, sehingga test UPDATE benar-benar menyasar baris pemanggil.
- S-13: `upsert_store_member` menyamakan pesan kegagalan pencarian; jalur
  **Akun Email** tetap dapat dipakai sampai PK-06c.
- D-08: izin `staff.manage`, batas peran untuk Manajer, dan Kasir satu cabang
  perlu tetap diperiksa server meskipun pilihan UI dibatasi.
- Edge Function (`create-employee`, `deactivate-employee`, `activate-employee`, `migrate-employee`):
  dideploy aktif ke Supabase hosted dengan verifikasi JWT mandiri via GoTrue caller verifier.
- Uji konkurensi hosted membuktikan konsistensi hasil akhir tanpa deadlock dan invariant integritas data terjaga; mekanisme penguncian baris (`FOR UPDATE`) diverifikasi langsung pada definisi fungsi DB (DDL RPC).

Lihat [desain PK-06b](PK06B_DESIGN.md) untuk keputusan idempotensi dan kompensasi.

## Kebersihan kode

- Skill yang dipakai: `antislop`, `antislop-code`, `antislop-ui`,
  `antislop-human`, `antislop-layoutmobile`, `ui-ux-pro-max`, dan `graphify`.
- `team_screen.dart`: 480 → 461 baris. Daftar, aksi, dan formulir tidak lagi
  berbagi state jaringan di widget; daftar dikelola `TeamListNotifier`, detail
  baris dipisah ke `TeamMemberTile`, dan PIN memakai `PinPad` alih-alih `TextField`.
- `create-employee/handler.ts` dan `migrate-employee/handler.ts`: dua implementasi
  kompensasi yang serupa diganti satu `deleteNewAuthUser`. Jalur hash gagal
  sekarang mengikuti aturan kepemilikan akun yang sama dengan galat metadata.
- Migration PK-06b: komentar naratif yang mengulang pemeriksaan nama, peran,
  dan izin dihapus. Run awal PGlite mendeteksi BOM pada migration; BOM dihapus.
- [Pedoman Flutter yang dipakai](PK06B_DESIGN.md#5-flutter-dan-absensi-fase-a-lokal)
  berasal dari pencarian `--stack flutter` melalui interpreter Python Graphify.
- `graphify update .`: 6.472 simpul, 10.209 edge, 280 komunitas. Keterbatasan graphify: 46 berkas SQL tidak terekstrak karena parser SQL tidak tersedia sehingga migration tidak masuk knowledge graph; analisis struktural SQL mengandalkan inspeksi sumber langsung dan suite PGlite. Perubahan dokumen juga tidak diekstrak secara semantik.
- Dependensi dev baru `http: ^1.6.0` (`pubspec.yaml`): hanya untuk `dev_dependencies` keperluan mocking HTTP pada test tanpa memengaruhi binary rilis produksi.
- Kebijakan izin cabang tujuan dan pencabutan (1c): pada `update_employee_access`, aktor wajib memegang izin `staff.manage` di setiap cabang tujuan (`p_branch_ids`) serta setiap cabang yang dicabut penempatannya (aktif saat ini namun tidak ada di `p_branch_ids`). Cabang di luar wewenang aktor tidak dapat dicabut (ditolak `42501`). Owner/admin organisasi otomatis memiliki izin pada seluruh cabang organisasi; Manajer dibatasi hanya pada cabang tempat dirinya aktif memegang `staff.manage`.
- Penguncian baris konkurensi (1d): definisi fungsi `update_employee_access`, `deactivate_employee_account`, dan `activate_employee_account` mengunci baris `employees` dan `store_members` dengan `SELECT ... FOR UPDATE` untuk mencegah penimpaan perubahan bersamaan.
- Pra-pemeriksaan `create-employee`: pemanggilan `authorize_employee_creation` memvalidasi peran dan batas D-08 aktor sebelum membaca replay atau menyentuh Auth API (menolak tanpa panggilan Auth).

## Uji konkurensi lokal (pk06b_local_concurrency.test.mjs)

- **Status gate:** Test ini dilewati (skipped) di gate standar dan tidak masuk `npm run test:pglite` karena PGlite bekerja single-process tanpa dukungan multi-koneksi paralel simultan.
- **Prasyarat eksekusi:** Membutuhkan PostgreSQL lokal (v15/v16/v17) disposable dengan database `pk06b_concurrency` kosong, user `postgres` tanpa TLS, serta modul driver `pg` (node-postgres).
- **Perintah eksekusi:**
  ```powershell
  $env:PK06B_TEST_PG_PORT="5432"
  $env:PK06B_TEST_PG_DRIVER="file:///D:/Etoong/node_modules/pg/lib/index.js"
  node --test supabase/tests/pk06b_local_concurrency.test.mjs
  ```
- **Keluaran aktual di lingkungan lokal saat ini:**
  ```text
  ﹣ PK06b: deactivation menunggu perubahan role lalu membaca role terbaru (0.7582ms) # Memerlukan PostgreSQL lokal multi-koneksi disposable (PK06B_TEST_PG_PORT & PK06B_TEST_PG_DRIVER)
  ℹ tests 1
  ℹ suites 0
  ℹ pass 0
  ℹ fail 0
  ℹ cancelled 0
  ℹ skipped 1
  ℹ todo 0
  ℹ duration_ms 82.6893
  ```
- **Catatan klaim:** Karena tidak ada service PostgreSQL multi-koneksi atau daemon Docker di mesin lokal ini, uji konkurensi tidak dapat direproduksi secara lokal; klaim bukti lokal dilepas. Pengujian hosted Fase B membuktikan konsistensi hasil akhir dan ketiadaan deadlock saat eksekusi paralel simultan, sedangkan mekanisme penguncian baris (`FOR UPDATE`) diverifikasi langsung pada DDL fungsi DB.

## Hitungan test sebelum dan sesudah

| Suite | Sebelum | Sesudah | Selisih | Catatan |
|---|---|---|---|---|
| `flutter test` | 863 | 863 | 0 | 15 test widget/screen tim hijau |
| `npm run test:pglite` | 406 | 416 | +10 | Batas akun email/internal, Kasir satu cabang, izin cabang tujuan & pencabutan, preflight D-08 |
| `npm run test:functions` | 18 | 32 | +14 | Preflight create, penolakan D-08, kegagalan tiap langkah, logging pembersihan |
| Concurrency lokal | 0 | 0 | 0 | Dilewati di gate lokal (skipped); konsistensi hasil akhir diuji di hosted (Fase B) |

## Hasil gate lokal

| Gate | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test` (via `tool/verify.sh`) | 863 lulus, 0 gagal |
| `npm run test:pglite` | 416 lulus, 0 gagal |
| `npm run test:functions` (Node 24.15.0) | 32 lulus, 0 gagal |
| `npm run build:fresh` | 43 berkas sumber, 35 tabel publik, 164 fungsi publik |
| `npm run smoke:fresh` | Lulus: shift, transaksi, checkout saved order, stok, ledger |
| `tool/verify.sh` | Lulus via Git Bash; WSL Bash tidak kompatibel dengan Flutter Windows di PATH |
| `git diff --check` | Lulus |

Test organisasi/cabang tetap identik dengan `HEAD`. Pembatasan target internal,
aturan satu cabang Kasir saat mutasi peran, otorisasi cabang tujuan dan pencabutan,
serta preflight fungsi telah teruji hijau di PGlite/Node. Konsistensi keadaan akhir pada eksekusi simultan terbukti pada database hosted tanpa deadlock. Mekanisme penguncian baris `FOR UPDATE` diverifikasi langsung pada DDL fungsi RPC.

## Eksekusi Fase B Hosted (19 November 2026)

Target: Supabase hosted `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`).

1. **Gate 1 — Verifikasi Pra-Push, Baseline & Snapshot Keamanan:**
   - Direktori backup pra-push: `D:\Etoong-db-backups\20261119_230906`.
   - DDL skema: 196 berkas (`public`, `auth`).
   - Data tabel publik: 35 tabel diekspor ke CSV dalam transaksi read-only.
   - Baseline exact row counts dari catalog backup (`row_counts_exact.csv`):
     - `organizations`: 13
     - `stores`: 13
     - `profiles`: 19
     - `auth.users`: 19
     - `user_pins`: 2
     - `pin_proofs`: 3
     - `financial_ledger_entries`: 68
     - `employees`: 0
     - `employee_branch_assignments`: 0
     - `attendance_records`: 0
   - Pemeriksaan duplikasi surel awal: query `SELECT lower(email), count(*) FROM public.profiles WHERE email IS NOT NULL GROUP BY lower(email) HAVING count(*) > 1` menghasilkan 0 baris (tidak ada duplikasi surel, aman untuk penambahan indeks unik `lower(email)`).
   - Klarifikasi catalog relacl: backup awal tidak menyertakan snapshot `relacl_before.csv`. Snapshot ACL relasi hosted diekspor langsung ke `D:\Etoong-db-backups\20261119_230906\catalog\relacl_after.csv` untuk melengkapi audit keamanan relasi.

2. **Gate 2 & 3 — Push Migration & Deploy Edge Functions:**
   - `supabase db push --remote --dry-run`: tepat 1 file migration pending (`20261119000000_phase2_15_employee_accounts.sql`).
   - `supabase db push --remote --yes`: sukses diaplikasikan ke database remote tanpa error.
   - `supabase migration list --remote`: **28 migration lokal = 28 remote** (termasuk `20261119000000`).
   - Deploy Edge Functions: `supabase functions deploy --no-verify-jwt --yes create-employee deactivate-employee activate-employee migrate-employee`
   - 4 Edge Functions aktif (status `ACTIVE`), autentikasi diproteksi mandiri via `verifyCaller` GoTrue di handler index.
   - Catatan fixture DB hosted di luar PK-06b: baris tambahan di luar baseline Gate 1 berasal dari regresi hosted yang dijalankan pasca-push (`phase3_enforce`, `pk04a`, `pk02`) dan sengaja dipertahankan.

3. **Gate 4 — Smoke Test Hosted PK-06b (`npm run test:hosted:pk06b` / `hosted_pk06b_smoke_test.mjs`):**
   - Interlock check: ditolak jika `APPROVE_SMOKE_TULIS !== '1'` (exit 2).
   - Skrip pengujian: `supabase/tests/hosted_pk06b_smoke_test.mjs`.
   - SHA-256 skrip: `467D1F06CBB960F867336F072A532E584365578A4FC98DADBB47AEB0F7AEA758`.
   - Arsitektur: 1 toko per run (`Owner QA PK06b` + 1 cabang kedua `Cabang Dua <runId>`), isolasi total, dan pembersihan tuntas otomatis pada blok `finally` (0 orphan baris/user tersisa).
   - Eksekusi dengan `APPROVE_SMOKE_TULIS=1`: **14/14 PASS**.
     1. `Edge Function: OPTIONS 200 dan tanpa auth 401`: PASS
     2. `create-employee preflight: otorisasi aktor dan batas peran D-08`: PASS (Kasir tanpa `staff.manage` ditolak 403; Manajer meminta peran Manajer ditolak 403).
     3. `createUser tidak mengirim surel (Skenario b)`: PASS (`confirmation_sent_at` bernilai `NULL`, `email_confirmed_at` terisi not null, tidak ada notifikasi email keluar; `auth.audit_log_entries` count 0).
     4. `profiles.email tidak bisa diubah klien (Skenario d)`: PASS (REST PATCH `email` ditolak HTTP 403 dengan kode `42501` akibat `REVOKE UPDATE (email)`; PATCH `full_name` berhasil 200).
     5. `Pendaftaran publik resisten spoofing metadata (Skenario e)`: PASS (signUp / user baru dengan `user_metadata: { etoong_internal: 'true' }` tetap membuat bootstrap toko reguler: `handle_new_user` mewajibkan DUA syarat AND, yaitu `raw_user_meta_data->>'etoong_internal' = 'true'` **dan** email berakhiran `@etoong.internal`; email pendaftaran publik tidak memenuhi syarat domain).
     6. `create-employee: replay idempoten berhasil tanpa duplikasi`: PASS (`already_exists: true` dan 0 baris duplikat).
     7. `DB check: karyawan internal must_change dan metadata aman`: PASS (`is_active = true`, `pin_must_change = true`, `etoong_internal = 'true'`).
     8. `Absen karyawan: clock in/out, salah PIN 5x kunci 15 mnt, must_change tidak blokir (Skenario c)`: PASS (5x salah PIN mengunci akun 15 menit; percobaan saat terkunci ditolak `locked`; setelah dibuka kunci, clock in & clock out sukses dan mengembalikan `must_change_pin: true` tanpa menghalangi absensi).
     9. `update_employee_access: aturan satu cabang Kasir & izin pencabutan`: PASS (Kasir 2 cabang ditolak `23514`; Manajer tanpa wewenang cabang 2 ditolak `42501` saat mencabut; sasaran non-internal ditolak `42501`).
     10. `Akun Auth yatim internal dipakai ulang (Skenario f)`: PASS (akun Auth yatim bertaut ke karyawan baru tanpa membuat duplikat akun auth).
     11. `Kompensasi create-employee (Skenario g)`: PASS (kegagalan RPC tanpa bukti PIN menghapus akun Auth baru yang sempat dibuat; sebaliknya, akun Auth yatim pra-ada tidak ikut terhapus).
     12. `migrate-employee: menautkan karyawan lama ke akun internal baru`: PASS (karyawan unlinked bertaut ke akun internal baru, `pin_hash` lama dinullkan, `pin_must_change` aktif).
     13. `Sesudah nonaktifkan: JWT ditolak/0 baris, refresh gagal, login baru ditolak (Skenario a)`: PASS (JWT lama ditolak pada `list_team_members` 42501, `current_store_role` null, `get_active_cash_shift_v2` null/42501, pembacaan `products` dan `transactions` menghasilkan 0 baris; refresh token ditolak 400 `user_banned`; login baru via magic link / OTP ditolak 403 `user_banned`).
     14. `Konkurensi konsistensi keadaan akhir (Skenario h)`: PASS (5 putaran mutasi peran dan aktivasi/deaktivasi paralel simultan tidak deadlock dan mempertahankan invariansi integritas data: karyawan nonaktif -> membership nonaktif; kasir -> maksimal 1 cabang aktif). Mekanisme `FOR UPDATE` diverifikasi langsung pada DDL fungsi RPC.

4. **Gate 5 — Regresi Hosted Suite yang Ada:**
   - `hosted_pk06a_concurrency_test.mjs`: **9/9 PASS**
   - `hosted_pk04a_role_enforcement_test.mjs`: **PASS**
   - `hosted_phase45_attendance_test.mjs`: **PASS**
   - `hosted_phase3_enforce_test.mjs`: **PASS**
   - `hosted_v2_register_test.mjs`: **PASS**
   - `hosted_pk02_shift_close_test.mjs`: **PASS**
