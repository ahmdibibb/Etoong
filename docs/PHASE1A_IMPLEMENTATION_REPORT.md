# Laporan Implementasi Phase 0 dan Phase 1A

Tanggal: 6 November 2026
Baseline commit: `b11ca981a0de22b617672f09b34afba8151f6287`
Spesifikasi aktif: `docs/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md`
Lingkungan: worktree lokal terisolasi, detached HEAD, tanpa akses database hosted
Status Git: perubahan belum di-commit dan belum di-push

## 1. Ringkasan hasil

Phase 0 menutup dua jalur akses yang terbukti dapat dieksploitasi oleh role `authenticated` pada fresh snapshot PGlite:

1. Client tidak lagi dapat mengubah `profiles.store_id`.
2. Kasir tanpa izin `products.manage` tidak lagi dapat melakukan INSERT, UPDATE, atau DELETE langsung pada produk.

Phase 1A menambahkan penyimpanan lokal Drift/SQLite untuk saved order dan outbox minimum. Saved order kini ditulis ke database lokal sebelum cart dibersihkan. Row dibatasi oleh pasangan `user_id` dan `store_id`, pending order dipertahankan saat refresh server, delete memakai tombstone, dan status acknowledged hanya ditulis setelah response server diterima.

Gate otomatis Phase 0 dan Phase 1A lulus. Hasil ini bukan bukti production readiness. UAT perangkat, hosted RLS, force-close nyata, printer fisik, dan checkpoint manual tetap `PENDING`.

## 2. Scope yang dikerjakan

### Phase 0

- Baseline toolchain, test, migrasi, RLS, RPC, saved order, ledger, dan shift didokumentasikan di `docs/PRE_IMPLEMENTATION_BASELINE.md`.
- Rencana implementasi dan batas fase didokumentasikan di `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`.
- Security hardening dibuat sebagai migration forward-only `supabase/migrations/20261106_phase0_security_readiness.sql`.
- Fresh setup generator dan PGlite loader memuat migration baru tanpa mengubah migration historis.
- Regression test menjalankan operasi sebagai role `authenticated`, bukan sebagai owner database.

### Phase 1A

- Drift `2.34.0`, SQLite `3.5.2`, `drift_dev 2.34.0`, dan `build_runner 2.14.1` dikunci pada dependency repository.
- Schema version 1 menyediakan `local_saved_orders` dan `sync_outbox`.
- Saved order memakai stable local ID dan optional server ID.
- Repository melakukan penulisan saved order dan outbox dalam satu transaksi Drift.
- Query lokal selalu memakai scope user dan store.
- Provider memuat data lokal lebih dahulu, lalu menggabungkan snapshot server tanpa menghapus pending lokal.
- Delete server yang belum acknowledged disimpan sebagai tombstone pending.
- Cache SharedPreferences scoped diimpor secara idempoten. Cache global dan user-only dibuang karena tidak memiliki scope toko yang aman.
- Cart baru dibersihkan setelah local commit berhasil.
- Pesan sukses menyatakan `tersimpan di perangkat`, bukan `tersinkronisasi`.
- Checkout online untuk saved order acknowledged memakai `server_id`. Saved order lokal pending tetap memakai jalur checkout online biasa.

## 3. Kontrak data lokal

### `local_saved_orders`

Kolom utama:

- `local_id`: primary key lokal yang stabil.
- `server_id`: ID server nullable dan unique bila tersedia.
- `user_id`, `store_id`: scope wajib untuk seluruh operasi repository.
- `table_name`, `items_json`, `total_amount`, `status`.
- `server_version` dan `sync_status`.
- `created_at` dan `updated_at`.

Status sync yang diterima schema adalah `pending`, `acknowledged`, dan `failed`. Implementasi Phase 1A belum memiliki retry worker, sehingga kegagalan remote tetap `pending` dan tersimpan untuk Phase 1B.

### `sync_outbox`

Outbox menyimpan `operation_id`, scope user/store, aggregate ID, tipe operasi, payload JSON, SHA-256 payload, status, retry metadata, waktu lokal, dan metadata acknowledgment. Tipe operasi Phase 1A dibatasi pada:

- `saved_order.upsert`
- `saved_order.delete`

Upsert terbaru menggantikan outbox pending lama untuk saved order yang sama. Ini mencegah payload lama diputar ulang setelah update terbaru sudah berhasil.

## 4. Bukti RED ke GREEN

### Security readiness

Sebelum migration Phase 0, regression PGlite membuktikan bahwa kasir terautentikasi dapat:

- memindahkan `profiles.store_id` dari toko A ke toko B;
- membuat `current_store_id()` mengikuti toko B;
- melakukan INSERT, UPDATE, dan DELETE produk langsung tanpa `products.manage`.

Setelah migration, `node --test phase0_security.test.mjs` lulus 5 dari 5 test. Test tambahan juga membuktikan bahwa kasir masih dapat membaca profil sendiri, mengubah `full_name`, dan membaca katalog toko.

### Atomisitas saved order dan outbox

Test memasang trigger SQLite yang menolak INSERT ke `sync_outbox`. Pada kondisi itu, transaksi gagal dan tidak meninggalkan row saved order maupun outbox. Setelah implementasi transaksi Drift, assertion rollback lulus.

### Pending order tidak hilang

Test membuat saved order saat remote gagal, menutup database, membuka file SQLite yang sama melalui provider baru, lalu menjalankan refresh server kosong. Pending order dan outbox tetap tersedia.

### Perbaikan hasil audit akhir

Dua defect ditemukan saat review penutup dan diperbaiki dengan regression test terlebih dahulu:

1. `savePending()` semula meninggalkan dua operasi upsert untuk aggregate yang sama. Test RED menerima dua row saat mengharapkan satu. Setelah repository mengganti operasi aggregate lama di transaksi yang sama, test GREEN.
2. `updateOrder()` semula mengembalikan `null` ketika active saved order sudah stale. Call site dapat menganggap operasi berhasil dan membersihkan cart. Test RED menerima `null` saat mengharapkan `SavedOrderPersistenceException`. Setelah hasil dibuat non-null dan kondisi stale melempar error, test GREEN.

## 5. Hasil verifikasi final

| Perintah | Hasil aktual |
|---|---|
| `dart run build_runner build --delete-conflicting-outputs` | PASS, code generation selesai dan generated Drift tidak memiliki diff lanjutan |
| Targeted Flutter suite Phase 1A dan auth form | PASS, 23 test |
| `flutter analyze` | PASS, `No issues found!` |
| `flutter test` | PASS, 233 test |
| `npm.cmd test` di `supabase/tests` | PASS, 80 test |
| `npm.cmd run build:fresh` | PASS, 27 sumber migration, 25 tabel publik, 58 fungsi publik |
| `npm.cmd run smoke:fresh` | PASS, checkout, stock ledger, saved-order checkout, dan cash shift pada fresh snapshot |
| `bash -lc "sed 's/\r$//' tool/check_no_redaction.sh | bash"` | PASS, tidak ada source line yang ter-redact |
| `git diff --check` | PASS, tanpa whitespace error |

Catatan: script redaction dinormalisasi saat eksekusi karena checkout Windows memakai CRLF. File source tidak diubah untuk menjalankan guard tersebut.

## 6. Traceability Definition of Done Phase 1A

| Kriteria | Status | Bukti |
|---|---|---|
| Database lokal dapat dibuat, ditutup, dan dibuka kembali | PASS otomatis | `test/local/app_database_test.dart` |
| Saved order dan outbox ditulis atomik | PASS otomatis | rollback trigger dan row assertions di repository test |
| Pending order bertahan setelah refresh dan provider recreation | PASS otomatis | file SQLite dibuka ulang, snapshot server kosong tidak menghapus pending |
| Scope akun dan toko tidak bocor | PASS otomatis | query scope A/B dan provider recreation untuk akun B |
| Hasil async scope lama tidak mengisi state scope baru | PASS otomatis | delayed fetch test pada `saved_order_provider_test.dart` |
| Operasi pending memiliki stable ID dan status | PASS otomatis | primary key schema dan outbox assertions |
| Tidak ada status acknowledged tanpa response server | PASS otomatis untuk jalur Phase 1A | remote failure mempertahankan status pending dan outbox |
| Cart tidak dibersihkan bila local commit gagal | PASS otomatis | `cart_saved_order_commit_test.dart` dan stale update regression |
| Regression suite repository lulus | PASS otomatis | Flutter 233 test dan PGlite 80 test |
| Force-close perangkat nyata | PENDING | hanya disimulasikan dengan close/reopen database dan provider recreation |
| Hosted RLS dengan dua koneksi nyata | PENDING | PGlite lokal bukan hosted Supabase |

## 7. File utama yang berubah

### Dokumentasi

- `docs/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md`
- `docs/PRE_IMPLEMENTATION_BASELINE.md`
- `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`
- `docs/PHASE1A_IMPLEMENTATION_REPORT.md`

### Security dan fresh setup

- `supabase/migrations/20261106_phase0_security_readiness.sql`
- `supabase/tests/phase0_security.test.mjs`
- `supabase/tests/fresh_setup_helpers.mjs`
- `supabase/tests/build_fresh_setup.mjs`
- `supabase/tests/phase2_helpers.mjs`
- `supabase/tests/package.json`
- `supabase/complete_fresh_setup.sql`

### Local persistence dan saved order

- `lib/local/app_database.dart`
- `lib/local/app_database.g.dart`
- `lib/models/saved_order.dart`
- `lib/repositories/saved_order_repository.dart`
- `lib/services/saved_order_remote_data_source.dart`
- `lib/providers/saved_order_provider.dart`
- `lib/screens/pos/cart_screen.dart`
- `lib/screens/pos/widgets/saved_orders_sheet.dart`
- `pubspec.yaml`
- `pubspec.lock`

### Test

- `test/local/app_database_test.dart`
- `test/repositories/saved_order_repository_test.dart`
- `test/providers/saved_order_provider_test.dart`
- `test/screens/pos/cart_saved_order_commit_test.dart`
- `test/layout/auth_forms_test.dart`

## 8. Batasan dan risiko tersisa

1. Database lokal belum dienkripsi. Phase 1A menerapkan logical isolation melalui user/store scope, tetapi tidak mengklaim perlindungan data-at-rest. SQLCipher, key lifecycle, retention, dan remote wipe membutuhkan threat model dan keputusan produk.
2. Tidak ada background retry worker. Pending outbox durable, tetapi belum diproses otomatis setelah reconnect, startup, atau resume.
3. Timeout setelah server membuat saved order baru belum memiliki client operation ID pada kontrak RPC. Refresh dapat melihat server row tanpa korelasi ke local ID yang masih pending. Idempotency dan korelasi ini harus diselesaikan pada Phase 1B.
4. Force-close, baterai mati, dan storage penuh belum diuji pada perangkat nyata. Trigger SQLite hanya membuktikan rollback saat write outbox gagal.
5. Full Flutter suite lulus, tetapi output masih mencetak RenderFlex overflow legacy pada Rekap Kas dan Attendance. Test historis menelan exception tersebut. Karena itu, layout tersebut tidak dinyatakan lulus UAT.
6. Tidak ada pengujian printer fisik, pembayaran eksternal, dua koneksi hosted, revocation saat offline, atau race multidevice nyata.
7. Offline cash checkout, full bidirectional sync, register/shift offline, multi-register, multi-branch, dan reconciliation tidak diimplementasikan.

## 9. Checkpoint manual yang tetap PENDING

- Auth dan onboarding manual.
- Akses dashboard setelah onboarding.
- Session persistence setelah aplikasi ditutup dan dibuka kembali.
- Force-close dan relaunch pada perangkat nyata.
- Printer fisik.
- Pembayaran eksternal melalui kanal merchant.
- Hosted RLS dengan dua koneksi dan dua akun nyata.
- Storage penuh dan recovery perangkat.

## 10. Keputusan gate

- Phase 0 automated security gate: `PASS` pada fresh PGlite snapshot.
- Phase 1A automated exit gate: `PASS` untuk durable saved order foundation yang dibatasi oleh scope laporan ini.
- Manual UAT dan production readiness: `PENDING`.
- Phase 1B dan fase setelahnya: belum dimulai dan tidak boleh dianggap selesai dari hasil Phase 1A ini.
