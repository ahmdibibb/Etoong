# Etoong Architecture Decisions

**Tanggal pembaruan:** 6 November 2026  
**Scope:** Hybrid Offline-First, Phase 1B; Phase 2 Organization & Multi-Branch Foundation

## ADR-001: Outbox durable dengan server operation receipt

**Status:** Accepted untuk Phase 1B

### Context

Phase 1A menyimpan outbox, tetapi provider masih memanggil RPC lama secara langsung. Timeout setelah server commit tidak dapat dibedakan dari server failure dan create dapat terduplikasi.

### Decision

Setiap operasi memakai `operation_id` dan `payload_hash` stabil. Server menyimpan immutable operation receipt pada scope authenticated user/store. Replay identik mengembalikan receipt lama; operation ID sama dengan payload berbeda ditolak.

### Alternatives

- Mengandalkan refresh `saved_orders`: ditolak karena korelasi create ambigu.
- Mengandalkan client-generated server UUID: memungkinkan tetapi mengikat aggregate identity ke client dan tidak menyelesaikan receipt/failure classification.
- Menggunakan RPC checkout idempotency existing: ditolak karena scope dan payload saved order berbeda serta checkout tidak boleh diubah.

### Consequences

- Dibutuhkan migration additive dan PGlite tests.
- Receipt menjadi audit teknis untuk sync, bukan financial audit event.
- Hosted security validation tetap gate terpisah.

## ADR-002: Existing `store_id` tetap scope Phase 1B

**Status:** Accepted

### Context

Requirements masa depan membutuhkan organization/branch, tetapi schema tersebut belum ada.

### Decision

Phase 1B memakai `user_id` dan existing `store_id`. `organization_id`, `branch_id`, `register_id`, dan `shift_id` tidak dibuat atau diisi nilai fiktif. Envelope dan API dibuat extensible agar field nullable dapat ditambah melalui migration berikutnya.

### Alternatives

- Memperlakukan `stores` sebagai branch sekarang: ditolak karena keputusan model Phase 2 belum dibuat.
- Membuat UUID placeholder: ditolak karena menciptakan foreign identity palsu dan risiko tenant mapping.

### Consequences

- Phase 2 menambah mapping eksplisit tanpa rewrite algoritma retry/idempotency.
- Phase 1B tidak mengklaim multi-branch.

## ADR-003: Foreground lifecycle triggers, bukan guaranteed background task

**Status:** Accepted

### Context

Android/iOS dapat menangguhkan atau menghentikan background work.

### Decision

Worker dipicu pada startup, resume, koneksi kembali, local command, dan manual retry. Connectivity hanya trigger; RPC menentukan hasil. Tidak ada janji sinkronisasi saat app suspended.

### Alternatives

- Background scheduler wajib: ditolak karena tidak reliable lintas platform dan menambah scope operasional.
- Polling terus-menerus: ditolak karena baterai, lifecycle, dan duplicate processing risk.

### Consequences

- Pending mungkin menunggu hingga app aktif kembali.
- Durable lease dan startup recovery wajib.

## ADR-004: Ack lama tidak boleh menimpa local edit yang lebih baru

**Status:** Accepted

### Context

User dapat mengubah saved order saat operasi sebelumnya sedang dikirim. Response lama dapat tiba setelah local state berubah.

### Decision

Ack selalu menutup operation yang cocok. Repository boleh memperbarui korelasi `server_id` dan server version, tetapi payload local terbaru tetap dipertahankan bila ada dependent/newer operation. Dependency ordering menjaga update berikutnya. Jika delete dibuat setelah upsert mulai dicoba tetapi sebelum `server_id` diketahui, repository mempertahankan tombstone lokal dan membuat child delete yang bergantung pada upsert. Ack parent memperkaya `server_id`, `expected_version`, dan hash payload child yang belum pernah dicoba.

### Alternatives

- Last response wins: ditolak karena stale overwrite.
- Melarang edit selama sync: ditolak karena mengurangi reliability/UX tanpa menghilangkan race process termination.

### Consequences

- Repository membutuhkan operation history/dependency metadata.
- Test ack stale dan multiple device conflict wajib.
- Ack parent tidak boleh mengubah aggregate menjadi `acknowledged` selama child yang lebih baru masih queued, syncing, conflict, atau blocked.
- Payload operation yang sudah pernah dicoba tidak boleh diperkaya atau ditulis ulang.

## ADR-005: Delete server menjadi tombstone

**Status:** Accepted

### Context

Hard delete RPC existing tidak menyediakan version conflict atau durable evidence. Timeout dapat membuat client tidak tahu hasil delete.

### Decision

RPC sync Phase 1B mengubah saved order menjadi `cancelled` dengan version increment dan menyimpan receipt. Query held existing otomatis tidak menampilkan tombstone. RPC historis tetap ada untuk compatibility, tetapi worker baru tidak memakainya.

### Alternatives

- Hard delete idempotent: replay aman jika row hilang, tetapi tidak dapat membedakan stale delete dan kehilangan audit teknis.
- Local tombstone saja: ditolak karena refresh dari device lain dapat membangkitkan state yang tidak konsisten.

### Consequences

- Row cancelled tetap tersimpan server.
- Retention/purge policy di luar Phase 1B.

## ADR-006: Explicit terminal failures dan repair path terbatas

**Status:** Accepted

### Context

Authorization, business conflict, schema incompatibility, dan invalid acknowledgment tidak boleh di-retry tanpa batas.

### Decision

Engine mengklasifikasikan transient failure ke retry queue. Authorization/schema/invalid ack menjadi blocked; stale version/payload mismatch menjadi conflict. Data tetap tersimpan dan UI memberi status serta manual retry hanya untuk failure yang retryable.

### Alternatives

- Retry semua error: ditolak karena infinite retry dan server load.
- Hapus operasi terminal: ditolak karena silent pending loss.

### Consequences

- Phase 1B menyediakan visibility dan safe retry, bukan UI conflict editor penuh.
- Resolution workflow lintas modul tetap Phase 4/5.

## ADR-007: UI mengikuti design system existing

**Status:** Accepted

### Context

Phase 1B perlu status sync pada Saved Orders tanpa redesign POS.

### Decision

Gunakan warna, typography, modal width, dan adaptive pattern existing. Status selalu memakai text dan icon, bukan warna saja. Layout phone dapat stack; tablet memakai max-width existing.

### Consequences

- Perubahan visual kecil dan terukur.
- Existing contrast issues di luar komponen yang disentuh tidak diperluas ke scope ini.

## ADR-008: `stores` tetap branch fisik; organization ditambahkan di atasnya

**Status:** Accepted untuk Phase 2

### Context

Phase 2 membutuhkan identitas tenant lintas branch dan secure branch switching, tetapi `stores.id` sudah menjadi branch identity de facto di seluruh operasional (`products`, `transactions`, `stock_movements`, `purchasing`, `opname`, `shifts`, `saved_orders`, receipt sync, RLS, RPC, dan Drift). Saved Order Sync mengikat receipt dan outbox secara immutable ke `store_id`.

### Decision

Option A: `stores.id` tetap branch ID. Lapisan `organizations` + `organization_members` ditambahkan di atas `stores`; `stores.organization_id` (nullable selama legacy review) menghubungkan branch ke organisasi. Tidak ada tabel `branches` paralel, rename massal, atau pemindahan data operasional.

`profiles.store_id` hanya **active branch pointer**, bukan bukti otorisasi. `current_store_id()` di-hardening agar mengembalikan pointer hanya bila `can_access_store(store_id, auth.uid())` lulus (branch aktif dan actor owner branch / owner-admin organisasi / anggota branch aktif). Policy existing yang membandingkan `store_id = current_store_id()` otomatis default-deny setelah revocation, deactivation, atau pointer legacy invalid.

Backfill deterministik dan replay-safe: store milik owner sama dipetakan ke satu organisasi ber-ID UUID owner; store tanpa owner dicatat pada `organization_backfill_issues`, bukan ditebak. Branch switching hanya melalui RPC `switch_active_branch`; setelah acknowledgement server, client invalidate `profileProvider` lalu menaikkan `authEpochProvider`.

### Alternatives

- Option B: tabel `branches` paralel dengan mapping/rewrite seluruh FK dan dual identity di setiap boundary. Ditolak karena blast radius dan biaya maintenance tidak sebanding dengan manfaat pada model repository aktual.
- Biarkan `profiles.store_id` sebagai otorisasi: ditolak karena pointer stale/forged tetap memberi akses tenant.

### Consequences

- Migration additive dan forward-only; tidak diterapkan ke hosted dalam sesi ini.
- Drift dan Phase 1B outbox tidak berubah; pending Branch A tetap durable dan tidak dipindahkan saat switch.
- RLS/grants baru wajib diverifikasi PGlite; hosted RLS dan two-connection concurrency tetap gate terpisah.
- Organization-wide reporting, stock transfer, register, dan mandatory shift tetap deferred ke fase berikutnya.
