# Riwayat Implementasi Etoong

Dokumen ini adalah ringkasan historis. Arah aktif produk berada di `PRODUCT.md` dan rencana aktif berada di `ROADMAP.md`.

## Phase 0 dan Phase 1A

- Security readiness dan legacy account repair ditambahkan.
- Local Saved Order dan outbox menjadi durable.
- Penulisan entity serta outbox dibuat atomik.
- Pending operation dipertahankan setelah restart.

## Phase 1B

- Saved Order sync memakai operation receipt server.
- Outbox memperoleh lease, retry, backoff, dependency, failure class, schema version, dan terminal state.
- Conflict, tombstone, scope guard, lifecycle trigger, dan reconciliation diterapkan.
- Pending branch A tidak dipindahkan ketika user memilih branch B.

## Phase 2

- Organization dan membership ditambahkan di atas store.
- Store tetap menjadi cabang fisik.
- Active branch switching diamankan melalui authorization server.
- RBAC, product metadata, stock ledger, purchasing, opname, cash shift foundation, dan security forward fix diterapkan.
- Hosted staging integration, security verification, functional test, backup rehearsal, dan QA fixture cleanup pernah diselesaikan.
- PK-03 hardening data H1 diimplementasikan, diverifikasi lokal, dan deployed
  ke `Etoong Dev` pada 15 November 2026: `employees.pin_hash` ditutup dari
  klien, opname dan absensi menjadi RPC-only untuk mutasi,
  transaksi/ringkasan dibatasi menurut `reports.view` atau transaksi Kasir
  sendiri hari ini, dan riwayat shift Kasir dibatasi ke miliknya.
- Verifikasi hosted PK-03 dilakukan read-only: history 24/24 tanpa mismatch,
  sembilan policy PK-03 tanpa policy lama, hak tabel/kolom `anon` 0/0, fungsi
  definer dan grant karyawan sesuai kontrak, serta row count 33/33 tidak
  berubah. Smoke tulis dan uji JWT/RLS hosted dengan sesi pengguna belum
  dijalankan.

## Phase 3

- Register Foundation dan Expand tersedia di migration aktif.
- Client menggunakan register-aware checkout dan cash shift v2.
- Mandatory guard, idempotency hardening, Saved Order conversion validation, internal RPC ACL, telemetry, dan migration preflight ditambahkan.
- Legacy mutator masih tersedia selama Expand.
- Enforce dipisahkan agar tidak ikut `db push` tanpa keputusan eksplisit.
- Pada 11 November 2026 Enforce dipindahkan ke `migrations/20261112000100_phase3_register_enforce.sql` dan diterapkan ke hosted `Etoong Dev` setelah approval eksplisit. Legacy mutator kini ditolak `0A000`, compatibility trigger dihapus, dan hosted Enforce test 9/9 lulus.
- Phase 3 belum `production ready` karena real-device smoke dan Product Owner UAT belum dilakukan.

## Phase 4 dan Phase 5

- Phase 4: `product_categories` per organization, `products.category_id` canonical, cermin teks `products.category` lewat trigger, seed tiga kategori per organization, dan soft deactivation tanpa grant DELETE.
- Phase 5: `employees.organization_id`, `employee_branch_assignments`, permission `attendance.*`, clock-in idempoten per hari `Asia/Jakarta`, dan RLS tenant/branch.
- Keduanya diterapkan ke hosted `Etoong Dev` pada 11 November 2026 dan diverifikasi lewat hosted Phase 4/5 test 27/27.
- Absensi dan Rekap Kas diaktifkan setelah overflow UI diperbaiki dan test layout diperketat agar gagal bila ada overflow.

## Risiko Phase 3 yang terbuka

- PGlite tidak membuktikan JWT hosted atau race dua koneksi PostgreSQL nyata.
- Upgrade harus quiesced agar retry lintas versi dapat direkonsiliasi.
- Receipt legacy pra-Expand dengan konteks kosong tidak dapat diadopsi otomatis.
- Enforce sudah aktif di `Etoong Dev`, sehingga klien lama yang masih memanggil mutator legacy akan gagal `0A000`. Ini disengaja, tetapi belum diuji pada perangkat pengguna nyata.
- Gate Enforce untuk `Etoong Dev` tidak memakai observation window telemetry legacy karena project belum melayani pengguna aktif; gate production harus tetap memakai syarat asli.
- Backup terbaru adalah
  `D:\Etoong-db-backups\20261115_152401`, diambil pra-PK-03 dengan 221 file
  terverifikasi dan snapshot `catalog\relacl_before.csv`.

## Konsolidasi 11 November 2026

Dokumen fase, proposal, prompt agen, audit, runbook, dan laporan staging lama digabung berdasarkan topik. File lama dihapus agar tidak menjadi sumber status yang bertentangan. Detailnya tetap dapat dipulihkan dari Git pada commit sebelum konsolidasi, termasuk baseline `22515eb`.

Mulai tanggal ini, perbarui file topik yang relevan dan simpan evidence test terbaru di `QUALITY.md` atau ringkasan milestone di file ini.
