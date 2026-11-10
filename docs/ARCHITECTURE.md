# Arsitektur Etoong

## Stack

- Flutter dan Dart untuk aplikasi.
- Riverpod untuk state management.
- GoRouter untuk navigasi.
- Supabase Auth, PostgREST, dan PostgreSQL untuk backend.
- RLS dan RPC untuk authorization serta mutasi bisnis.
- Drift/SQLite untuk penyimpanan lokal dan durable outbox.
- PGlite untuk pengujian migration dan kontrak PostgreSQL lokal.

## Struktur aplikasi

```text
lib/
  config/       router, permission, constants, feature flags
  features/     modul bisnis dan UI per domain
  local/        Drift database dan tabel lokal
  models/       model domain bersama
  providers/    state dan orchestration Riverpod
  repositories/ persistence per fitur
  services/     Supabase RPC/query dan layanan lintas fitur
  screens/      layar yang belum dipindahkan ke feature module
  widgets/      komponen bersama
```

## Hierarki tenant

```text
organization
  store atau cabang
    register
      cash shift
        transaction
          transaction items
          stock movements
          financial entries target
```

`stores.id` tetap menjadi identitas cabang karena seluruh data operasional telah menggunakannya. `organizations` berada di atas store. Tidak dibuat tabel branch paralel.

## Authentication dan authorization

- Supabase Auth menentukan identitas pengguna.
- Organization membership menentukan akses tenant tingkat atas.
- Store membership dan permission menentukan akses cabang serta fitur.
- `profiles.store_id` hanya menyimpan cabang aktif.
- Perpindahan cabang dilakukan melalui RPC tervalidasi.
- RLS menjadi batas baca utama.
- Mutasi sensitif dilakukan melalui RPC dengan validasi actor, tenant, permission, dan payload.
- Helper internal `SECURITY DEFINER` tidak boleh executable oleh role API umum.

## Alur checkout online

1. Client memastikan register dipilih dan shift aktif dimiliki kasir.
2. Client mengirim item, pembayaran, diskon, tax exemption, dan idempotency key.
3. RPC v2 memvalidasi actor, store, register, shift, produk, harga, stok, diskon, dan pajak.
4. Server membuat transaction dan items secara atomik.
5. Server menulis stock ledger dan receipt idempotency.
6. Client menampilkan nilai canonical dari respons server.
7. Dashboard dan laporan membaca transaksi yang sudah committed.

Client tidak boleh mengganti total final dengan kalkulasi lokal setelah server merespons.

## Persediaan

- Stock movement adalah ledger append-only.
- Stok tidak berubah tanpa sumber yang dapat ditelusuri.
- Purchasing, goods receipt, sale, void, dan opname memakai jenis movement yang jelas.
- Negative stock tidak dibuat otomatis untuk menyembunyikan konflik.
- Koreksi dilakukan melalui reversal atau adjustment teraudit.

## Register dan shift

- Satu register hanya memiliki satu shift terbuka.
- Satu kasir tidak boleh memiliki lebih dari satu shift terbuka.
- Checkout v2 memerlukan pasangan register dan shift yang valid.
- Expected cash dihitung server dari transaksi dan cash movement.
- Penutupan shift online bersifat final.
- Penutupan offline nantinya provisional sampai operasi dependen tersinkronisasi.

## Saved Order dan offline foundation

```text
UI action
  local transaction
    local saved order
    outbox operation
  sync engine
    RPC idempotent
    acknowledgement atau conflict
  local reconciliation
```

- Local entity dan outbox ditulis atomik.
- Operasi memiliki operation ID, payload hash, schema version, user scope, dan store scope.
- Retry memakai backoff dan tidak menghapus operasi terminal.
- Ack lama tidak boleh menimpa edit lokal lebih baru.
- Delete server direpresentasikan sebagai tombstone.
- Scope diperiksa sebelum claim, remote call, dan apply response.

## Target offline cash POS

Offline sale akan memakai local sale, items, payment, stock movement, receipt, dan outbox. Fase pertama hanya tunai. Server melakukan rekonsiliasi saat online. Konflik tidak boleh menghasilkan transaksi ganda atau menghilangkan transaksi lokal.

## Reporting

Saat ini query berfokus pada cabang aktif dan sebagian agregasi dilakukan client-side. Targetnya adalah RPC server-authoritative dengan filter organization, store, rentang waktu, timezone usaha, dan permission. UI, PDF, serta Excel memakai DTO laporan yang sama.

## Keputusan aktif

1. Durable outbox dan server operation receipt untuk sinkronisasi.
2. Foreground lifecycle trigger, bukan klaim guaranteed background execution.
3. `stores` tetap cabang fisik dan `organizations` menjadi tenant di atasnya.
4. Migration bersifat additive dan forward-only.
5. Ledger tidak dimutasi secara destruktif.
6. Phase 3 memakai Foundation, Expand, lalu Enforce terpisah.
7. Enforce tidak aktif sebelum rollout client v2 terbukti.
8. UI tetap adaptif untuk phone dan tablet.

## Invariant

- Data organisasi A tidak dapat dibaca atau dimutasi organisasi B.
- Kasir tidak dapat memilih cabang di luar assignment.
- Idempotency key sama dengan payload berbeda menghasilkan conflict.
- Saved Order tidak dapat dikonversi dua kali.
- Checkout tidak dapat melewati register dan shift guard.
- Void tidak menghapus sejarah finansial atau stok.
- Pergantian akun atau cabang tidak membawa state dari scope sebelumnya.
