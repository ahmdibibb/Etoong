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

## Phase 3

- Register Foundation dan Expand tersedia di migration aktif.
- Client menggunakan register-aware checkout dan cash shift v2.
- Mandatory guard, idempotency hardening, Saved Order conversion validation, internal RPC ACL, telemetry, dan migration preflight ditambahkan.
- Legacy mutator masih tersedia selama Expand.
- Enforce dipisahkan agar tidak ikut `db push` tanpa keputusan eksplisit.
- Phase 3 belum complete karena hosted rollout, real-device smoke, dan Product Owner UAT belum dilakukan.

## Risiko Phase 3 yang terbuka

- PGlite tidak membuktikan JWT hosted atau race dua koneksi PostgreSQL nyata.
- Upgrade harus quiesced agar retry lintas versi dapat direkonsiliasi.
- Receipt legacy pra-Expand dengan konteks kosong tidak dapat diadopsi otomatis.
- Tidak adanya telemetry legacy tidak membuktikan seluruh client sudah upgrade.
- Backup staging historis mendahului state Phase 3.

## Konsolidasi 11 November 2026

Dokumen fase, proposal, prompt agen, audit, runbook, dan laporan staging lama digabung berdasarkan topik. File lama dihapus agar tidak menjadi sumber status yang bertentangan. Detailnya tetap dapat dipulihkan dari Git pada commit sebelum konsolidasi, termasuk baseline `22515eb`.

Mulai tanggal ini, perbarui file topik yang relevan dan simpan evidence test terbaru di `QUALITY.md` atau ringkasan milestone di file ini.
