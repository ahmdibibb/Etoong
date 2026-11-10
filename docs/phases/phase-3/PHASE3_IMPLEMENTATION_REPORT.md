# ETOONG PHASE 3 IMPLEMENTATION REPORT
## P0 Remediation and Safe Cutover

**Tanggal pembaruan:** 10 November 2026

**Branch:** `feat/phase3-multi-register`

**Scope:** targeted local remediation dan verifikasi lokal

**Status:** F1 residual findings F-01 sampai F-05 ditutup atau didokumentasikan. Phase 3 belum dinyatakan complete. Menunggu review Product Owner.

**HOSTED DEPLOYMENT: NOT AUTHORIZED**

**ENFORCE: NOT AUTHORIZED**

## 1. Hasil gate

| Gate | Status | Evidence lokal |
|---|---|---|
| P0 idempotency bypass | FIXED | P0-01 sampai P0-04 lulus |
| Saved Order conversion safety | PASS | Collision ditolak, status tetap `held`, hasil sah divalidasi sebelum conversion |
| Internal RPC exposure | SAFE | Effective EXECUTE false untuk PUBLIC, anon, authenticated, dan service_role |
| Migration cutover | READY | Foundation dan Expand aktif secara lokal; Enforce terpisah dan opt-in |
| Legacy client compatibility | PASS | Expand mempertahankan legacy mutator dan menulis telemetry |
| Historical data preservation | PASS | REG-01 dan migration replay lulus |
| Financial regression | PASS | FIN-01 dan P1-01 sampai P1-03 membuktikan tidak ada double posting lintas versi |
| Cross-tenant shift resolver | CLOSED | SEC-02: `resolve_active_shift` tidak executable oleh API role mana pun |
| Migration preflight | READY | F-02: lima pemeriksaan read-only, gagal dengan diagnosis, tanpa auto-remediasi |
| Legacy/v2 telemetry | LIMITATION | F-03: bukti positif v2 ada; cakupan seluruh client tetap tidak terbukti |
| Deployment runbook | UPDATED | F-05: verifikasi ref eksplisit, backup/preflight/dry-run, quiesced upgrade |
| Full PGlite | PASS | 138/138 |
| Full Flutter | PASS | 319/319 (tidak dijalankan ulang; tidak ada perubahan `lib/`) |
| Flutter analyze | PASS | No issues found (tidak dijalankan ulang; tidak ada perubahan `lib/`) |
| Relevant responsive | PASS | 43/43 |
| Fresh build and smoke | PASS | 32 sources, 30 tables, 96 functions, 47 Flutter RPC references |
| F1 re-verification readiness | READY | Hosted gates tetap belum dijalankan |

## 2. Root cause P0

`public.create_transaction_with_items_v2` memiliki receipt scope `create_transaction_v2`, tetapi memanggil engine legacy dengan key `phase3:<key>`. Engine legacy melakukan lookup scope `create_transaction` sebelum mandatory shift resolution. Receipt legacy yang cocok dapat dikembalikan sebagai hasil checkout v2 walaupun payload dan transaksi berbeda.

`public.convert_held_order_to_sale_v2` sebelumnya mempercayai `id` dari hasil itu. Akibatnya, collision dapat menandai Saved Order sebagai `converted` dengan transaksi yang salah.

Reproduksi RED pada `supabase/tests/phase3_multi_register.test.mjs`:

- command: `node --test phase3_multi_register.test.mjs`;
- hasil: 10 tests, 6 pass, 4 fail;
- P0-01 dan P0-02 gagal dengan `Missing expected rejection`;
- SEC-01 menemukan effective EXECUTE yang tersisa;
- CUT-01 menemukan legacy client diputus pada Expand.

## 3. Perbaikan

### Financial core dan receipt authority

`public.create_transaction_with_items_internal` sekarang menjadi satu financial core tanpa lookup atau penulisan receipt. Core menerima actor, store, register, shift, cashier, dan payload secara eksplisit. Core memvalidasi tenant, permission, cashier identity, pasangan register/shift, shift owner, status shift, product ownership, pricing, discount, tax, transaction items, dan stock ledger.

`public.create_transaction_with_items_v2` menjadi satu-satunya otoritas receipt untuk scope `create_transaction_v2`. Replay sukses hanya diterima jika actor, register, payload hash, shift receipt, cashier, dan transaction row tersimpan cocok. Replay identik tetap berhasil setelah shift ditutup tanpa financial write baru.

Wrapper legacy memakai scope `create_transaction` sendiri dan tidak dapat mencemari receipt v2. Wrapper hanya dapat memilih shift actor pada default register selama Expand, sehingga tidak mengambil shift register lain secara arbitrer.

### Saved Order

`public.convert_held_order_to_sale_v2` mengunci Saved Order, memanggil checkout v2, lalu memvalidasi transaction ID, actor, store, register, shift, dan status transaksi sebelum mengubah order menjadi `converted`. Exception setelah financial write menyebabkan seluruh statement rollback, termasuk sale, items, stock ledger, receipt, dan perubahan order.

### Internal ACL

Migration mencabut EXECUTE dari PUBLIC, anon, authenticated, dan service_role untuk:

- `create_transaction_with_items_internal`;
- `resolve_active_shift_v2`;
- `resolve_active_shift` (legacy resolver, cross-tenant shift disclosure);
- `record_phase3_legacy_rpc_usage`;
- empat legacy internal wrappers;
- `apply_stock_movement`;
- overload internal `convert_held_order_to_sale(UUID, UUID)`.

SEC-01 mensimulasikan hosted default function grants sebelum migration. Query `aclexplode` dan `has_function_privilege` membuktikan fungsi checkout internal tidak executable oleh PUBLIC, anon, authenticated, atau service_role. Fungsi tetap `SECURITY DEFINER` dengan `search_path=pg_catalog, public`, dan official wrapper tetap bekerja melalui owner privilege.

## 4. Migration sequence final

1. Foundation aktif di antrean migration lokal: `supabase/migrations/20261109000000_phase3_register_foundation.sql`.
2. Expand aktif di antrean migration lokal: `supabase/migrations/20261109000100_phase3_register_expand.sql`.
3. Enforce deferred: `supabase/deferred_migrations/20261109000200_phase3_register_enforce.sql`.

Enforce sengaja tidak berada di `supabase/migrations/`. Supabase CLI 3.0.0 tidak menyediakan target-version push, sehingga semua file pending di folder aktif akan diterapkan oleh `db push`. Enforce hanya boleh dipindahkan ke antrean aktif setelah rollout client terverifikasi dan Product Owner memberi approval khusus.

Enforce melakukan hal berikut:

- menetapkan `require_open_shift` default dan existing rows menjadi true;
- menghapus temporary compatibility triggers;
- memasang trigger transaksi baru yang mewajibkan actor, store, register, dan shift valid tanpa GUC;
- membuat checkout, Saved Order conversion, open, close, dan cash movement legacy fail-closed;
- mempertahankan jalur `_v2`.

## 5. Compatibility selama Expand

Legacy checkout, Saved Order checkout, open shift, close shift, dan cash movement tetap tersedia selama Expand. Setiap pemakaian menulis `store_activity_log.action = 'phase3.legacy_rpc_used'` dengan nama RPC dan register bila tersedia.

Enforce prerequisites:

1. Foundation dan Expand telah diterapkan dan diverifikasi.
2. Client register-aware telah rollout ke seluruh client aktif.
3. Ada bukti positif pemakaian v2 (`phase3.v2_rpc_used`) dari setiap client/store aktif.
4. Telemetry legacy nol selama observation window yang disetujui Product Owner.
5. Hosted JWT dan two-connection PostgreSQL checks lulus.
6. Backup, dry run, dan approval Enforce tersedia.

Absennya telemetry legacy tidak membuktikan seluruh client sudah upgrade. Tanpa bukti positif cakupan penuh, Enforce tetap **BLOCKED**.

## 5.1 F1 residual risk closure (F-01 sampai F-05)

### F-01 — CLOSED

`public.resolve_active_shift(UUID)` mengembalikan shift open dari `store_id` apa pun tanpa memeriksa tenant. Fungsi ini hanya dipakai jalur legacy `SECURITY DEFINER`, yang berjalan sebagai owner. Migration Expand mencabut EXECUTE dari semua API role:

`supabase/migrations/20261109000100_phase3_register_expand.sql:1729`

```sql
REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID)
  FROM PUBLIC, anon, authenticated, service_role;
```

RED sebelum perbaikan (`SEC-02`, `supabase/tests/phase3_multi_register.test.mjs:507`): `authenticated_execute: true, service_execute: true`. GREEN setelah perbaikan: `public/anon/authenticated/service_role = false`, dan `SET ROLE authenticated; SELECT public.resolve_active_shift(<store tenant B>)` gagal `permission denied for function resolve_active_shift`. Legacy Expand tetap bekerja karena pemanggil internal berjalan sebagai owner.

### F-04 — CLOSED (kontrak quiesced rollout)

RED sebelum perbaikan, direproduksi pada harness terpisah: legacy sale sukses lalu retry v2 dengan key yang sama menghasilkan `{ transactions: 2, stock_movements: 2 }`, baik invoice tetap maupun invoice diregenerasi. Akar masalah: legacy memakai advisory lock `txn:` dan scope receipt `create_transaction`, sedangkan v2 memakai `sale-v2:` dan `create_transaction_v2`, sehingga retry lintas versi melewati kedua cache.

Perbaikan:

- `supabase/migrations/20261109000100_phase3_register_expand.sql:542` — legacy checkout memakai namespace lock `sale-v2:` yang sama dengan v2, sehingga retry lintas versi serialisasi.
- `:583` — receipt legacy pasca-Expand menyimpan `actor_id`, `register_id`, `shift_id`, dan `payload_hash` dengan formula hash v2.
- `:1008` — `create_transaction_with_items_v2` mengadopsi receipt legacy hanya bila actor, register, shift, dan payload hash identik serta transaksi tersimpan cocok pada store/register/shift/cashier. Semua ketidakcocokan dan receipt pra-Expand (`shift_id NULL`) ditolak dengan `CONFLICT` untuk rekonsiliasi manual, tanpa financial write.

GREEN:

| Test | Hasil |
|---|---|
| `P1-01` retry identik | satu transaksi, satu item, satu stock movement, satu receipt legacy, nol receipt v2 |
| `P1-02` invoice diregenerasi | ditolak `CONFLICT`, tetap satu transaksi dan satu stock movement |
| `P1-03` Saved Order lintas versi | satu conversion, satu sale, `completed_transaction_id` sama |

Batas yang disepakati Product Owner: key operasi harus tetap dan upgrade client wajib quiesced (checkout berhenti, nol pending payment). Invoice/payload yang diregenerasi tidak dapat dibuktikan identik oleh server dan karena itu ditolak, bukan dianggap sukses.

### F-02 — PREFLIGHT READY

`supabase/migrations/20261109000000_phase3_register_foundation.sql:181` menambahkan blok `DO` read-only sebelum dua unique index. Lima pemeriksaan: dua shift open per register, satu kasir dengan lebih dari satu shift open, shift open tanpa kasir valid, shift open tanpa register yang dapat dibackfill, dan mismatch store/register/shift pada transaksi. Pesan menyertakan jumlah kategori dan sample ID. Blok tidak menutup shift, tidak menghapus baris, dan tidak mengarang counted cash.

`F-02` (`supabase/tests/phase3_multi_register.test.mjs:185`) membuktikan dataset pelanggar gagal dengan `PREFLIGHT Phase 3 gagal`, tiga shift tetap open, tidak ada auto-close, dan setelah data direkonsiliasi migration yang sama berhasil serta membackfill register.

### F-03 — TELEMETRY LIMITATION

`supabase/migrations/20261109000100_phase3_register_expand.sql:136` menambahkan `public.report_phase3_client_capability(TEXT)` yang menulis satu baris `store_activity_log.action = 'phase3.v2_rpc_used'` per actor/store/RPC/hari, dipanggil internal oleh `open_cash_shift_v2`, `create_transaction_with_items_v2`, `record_cash_movement_v2`, dan `close_cash_shift_v2`. RPC ini hanya di-grant ke `authenticated` dan tidak perlu dipanggil client.

`F-03` (`supabase/tests/phase3_multi_register.test.mjs:590`) membuktikan v2 sale menghasilkan baris telemetry v2 dengan dedupe harian, sedangkan aktivitas legacy saja tidak menghasilkan baris v2.

Limitation tetap: tidak ada telemetry berarti bisa berarti client sudah upgrade, client tidak aktif, atau client tidak pernah melaporkan. Karena observasi seluruh client tidak dapat dibuktikan dari data ini, Enforce tetap **BLOCKED**, bukan PASS.

### F-05 — RUNBOOK UPDATED

`docs/operations/supabase/SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md`:

- ketergantungan `supabase/.temp/project-ref` dihapus; target diverifikasi eksplisit lewat `projects list` dan banner `db query --remote` yang wajib menyebut `yxqfxlcduvbfbfyrpvbg`;
- backup dinyatakan pre-date state staging, sehingga backup baru wajib setelah approval dan sebelum push;
- fingerprint read-only, preflight, dan dry-run `db push --dry-run --remote` diselaraskan dengan CLI 3.0.0 (tanpa `--linked`, tanpa `--yes`);
- prosedur upgrade client quiesced dan penolakan retry yang tidak terbukti identik ditambahkan;
- gate Enforce memakai bukti positif v2 dan menyatakan absennya telemetry legacy bukan bukti rollout selesai.

## 6. Regression evidence

Targeted GREEN:

- command: `node --test phase3_multi_register.test.mjs`;
- hasil: 21/21 pass;
- P0-01 legacy collision;
- P0-02 Saved Order collision;
- P0-03 replay setelah shift tutup;
- P0-04 changed-payload replay;
- SEC-01 effective ACL;
- SEC-02 cross-tenant legacy shift resolver;
- F-02 migration preflight;
- F-03 v2 capability telemetry;
- P1-01 sampai P1-03 retry lintas versi (sale identik, invoice regenerasi, Saved Order);
- CUT-01 Expand compatibility dan opt-in Enforce;
- FIN-01 transaction, item, stock movement, cash movement, dan receipt counts;
- REG-01 historical preservation;
- cross-tenant dan spoofed-register denial.

Gate lokal final:

| Command | Hasil |
|---|---|
| `npm test` di `supabase/tests` | 138/138 pass |
| `node --test phase3_multi_register.test.mjs` | 21/21 pass |
| `node --test migration_integrity.test.mjs` | 8/8 pass |
| `node build_fresh_setup.mjs` | pass; snapshot Expand dan deferred Enforce keduanya tervalidasi (30 tabel, 96 fungsi) |
| `node smoke_fresh_setup.mjs` | pass; shift v2, direct sale, Saved Order, stok, dan ledger |
| `flutter test` | 319/319 pass (run sebelumnya; tidak ada perubahan `lib/`) |
| `flutter analyze` | no issues found (run sebelumnya; tidak ada perubahan `lib/`) |
| `flutter test test/layout/phase3_responsive_test.dart test/utils/responsive_test.dart` | 43/43 pass |

Full Flutter runner tetap mencetak overflow diagnostics baseline dari `rekap_kas_screen.dart` dan `attendance_screen.dart`. Test runner berakhir 319/319 pass. File tersebut tidak diubah oleh remediation ini dan diagnostics dicatat sebagai existing UI debt.

## 7. Batas bukti dan remaining risks

- PGlite tidak membuktikan JWT hosted, PostgREST role behavior, atau race dua koneksi PostgreSQL nyata. Retry lintas versi diuji secara sekuensial; serialisasi advisory lock dua koneksi nyata tetap harus diuji di hosted staging.
- F-04 bergantung pada kontrak quiesced rollout: retry hanya dapat direkonsiliasi bila key operasi tetap dan tidak ada checkout berjalan saat upgrade. Invoice/payload yang diregenerasi ditolak dan harus direkonsiliasi manual.
- Receipt legacy pra-Expand memiliki konteks NULL dan tidak pernah diadopsi; transaksi legacy tersebut tidak dapat di-retry secara otomatis.
- Enforce tetap **BLOCKED** karena cakupan seluruh client tidak dapat dibuktikan; telemetry v2 hanya bukti positif per actor/store/hari.
- Backup yang tersedia (`20261107_024006`, `20261108_014210`) pre-date state staging sekarang. Backup baru wajib setelah approval dan sebelum push.
- Enforce belum dan tidak boleh diterapkan ke hosted tanpa approval khusus.
- Hosted deployment, hosted fixture writes, migration repair/reset, commit, push, merge, dan worktree tidak dilakukan.
- Android atau real-device smoke dan Product Owner UAT belum dijalankan.
- Tidak ada perubahan `lib/` pada remediation ini, sehingga Flutter test/analyze tidak dijalankan ulang; hasil 319/319 dan analyzer bersih berasal dari run sebelumnya pada kode yang sama.

**HOSTED DEPLOYMENT: NOT AUTHORIZED**
