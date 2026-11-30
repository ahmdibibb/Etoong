# Review DB push: log aktivitas Owner (L4)

Fase A lokal. Fase B menunggu review dan persetujuan PO.

Migration forward-only: [`20261205000000_phase2_31_activity_log_overview.sql`](../supabase/migrations/20261205000000_phase2_31_activity_log_overview.sql).

SHA-256: `53C35764E7BC0327C8DE5A73EAF0D9D7E1DE131AD9CBBDCE2FFD7E2EE44A9534`.

## Objek dan akses

| Objek | Perubahan |
|---|---|
| `public.list_activity_log(uuid[], uuid, text[], timestamptz, uuid, integer, text[])` | `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, bahasa PL/pgSQL; `EXECUTE` hanya `authenticated` di antara peran API (`REVOKE ALL` dari `PUBLIC`, `anon`, `service_role`). Memanggil `private_assert_session_active()` dan menolak `auth.uid() IS NULL` dengan `42501`. Parameter ketujuh `p_exclude_actions TEXT[] DEFAULT NULL` (L4.T5) menyaring pengecualian aksi terpetakan di server sehingga filter *Lainnya* tetap menjaring aksi lama/tak terpetakan pada halaman pertama. |
| Cakupan cabang | Cabang aktif dalam `current_organization_id()` tempat pemanggil memiliki izin `reports.view` (`private_has_store_permission`). Bila `p_store_ids` diisi, diiriskan dengan cabang berizin; ID asing, tidak berizin, atau lintas organisasi diabaikan diam-diam. `NULL` memuat semua cabang berizin. |
| Paginasi keyset & batas | `p_before_created_at` dan `p_before_id` wajib diisi bersama atau keduanya `NULL` (jika tidak lengkap, `22023`). Kondisi `(sal.created_at, sal.id) < (p_before_created_at, p_before_id)`, urut `created_at DESC, id DESC`. `p_limit` dirapikan ke rentang `1..100`, `NULL` memakai `50`. |
| Kolom & nama pelaku | Mengembalikan `id, store_id, store_name, actor_id, actor_name, action, target_type, target_id, detail, created_at`. `actor_name` diambil via `LEFT JOIN LATERAL` satu baris dari `employees` (prioritas `is_active DESC, created_at DESC, id DESC LIMIT 1`, L4.T6) lalu `profiles.full_name`, keduanya dengan nama berisi `@` diabaikan agar email tidak pernah dikembalikan serta bebas duplikasi baris/kerusakan kursor keyset. Read-only (tanpa mutasi tabel). |
| Grant tabel `store_activity_log` | Tidak ada perubahan grant atau RLS pada `store_activity_log`. |

## Audit payload `detail` di migration yang ada

Seluruh `INSERT INTO public.store_activity_log` pada `supabase/migrations/*.sql` diaudit tanpa mengubah migration lama:

| Aksi | Kunci `detail` yang pernah ditulis | Kunci sensitif (PIN/hash/telp/email/kode) | Perlakuan di `list_activity_log` |
|---|---|---|---|
| `member.role_set` | `role`, `actor_role`, `previous_role` | Tidak ada | Dikembalikan (dikupas bila ada kunci sensitif injeksi) |
| `member.deactivated` | *(kosong)* / `actor_role`, `role` | Tidak ada | Dikembalikan aman |
| `transaction.void` | `reason`, `void_shift_id`, `original_shift_id`, `pin_purpose` | Tidak ada (`pin_purpose` hanya nama tujuan `'void_transaction'`) | Dikembalikan aman |
| `goods_receipt.posted` | `invoice_id`, `received`, `status` | Tidak ada | Dikembalikan aman |
| `opname.approved` | *(kosong)* | Tidak ada | `detail = '{}'` |
| `opname.rejected` | `reason` | Tidak ada | Dikembalikan aman |
| `opname.posted` | `surplus`, `deficit`, `adjusted` | Tidak ada | Dikembalikan aman |
| `shift.opened` | `register_id`, `opening_cash` | Tidak ada | Dikembalikan aman |
| `shift.closed` | `register_id`, `expected_cash`, `closing_cash`, `difference`, `manager_override_reason`, `report_version`, `pin_purpose` | Tidak ada (`pin_purpose` hanya `'close_shift'` / `'force_close_shift'`) | Dikembalikan aman |
| `shift.cash_movement` | `movement_id`, `type`, `amount`, `reason`, `register_id` | Tidak ada | Dikembalikan aman |
| `expense.recorded` | `amount`, `fund_source`, `fund_source_note`, `category`, `shift_id` | Tidak ada | Dikembalikan aman |
| `expense.deleted` | `amount`, `category`, `fund_source` | Tidak ada | Dikembalikan aman |
| `expense_category.created` / `.deleted` | `name`, `icon` | Tidak ada | Dikembalikan aman |
| `reset_user_pin` | `must_change`, `is_default` | **Terkait PIN** (boolean status, bukan nilai/hash PIN) | `must_change` dan `is_default` dipertahankan untuk badge PIN bawaan; key `pin`, `pin_hash`, `hash`, `password`, `code`, `token`, `secret`, `otp`, `phone`, `whatsapp`, `email` dibuang |
| `pin.default_used` | `used_default_pin`, `purpose` | Boolean penanda D19c, bukan nilai PIN | Dipertahankan untuk badge PIN bawaan |
| `pin.default_created` | *(kosong)* | Tidak ada | `detail = '{}'` |
| `employee.created` | `name`, `organization_id` / `name`, `role`, `actor_role` | Tidak ada | Dikembalikan aman |
| `employee.activated` | `actor_role` | Tidak ada | Dikembalikan aman |
| `employee.deactivated` | `actor_role`, `target_role`, `snapshot` (`[{store_id, is_active}]`) | Tidak ada (tidak memuat nomor/email) | Dikembalikan aman |
| `employee.linked` | `actor_role`, `auth_user_id` | Tidak ada (`auth_user_id` hanya UUID) | Dikembalikan aman |
| `employee.access_updated` | `actor_role`, `target_role`, `role`, `branch_ids`, `branches_granted`, `branches_revoked` | Tidak ada | Dikembalikan aman |
| `employee.profile_updated` | `changed_fields` (daftar nama kolom saja, tanpa nilai) | Tidak ada (tanpa nilai ponsel/email) | Dikembalikan aman |
| `employee.branch_assigned` | `store_id`, `is_active` | Tidak ada | Dikembalikan aman |
| `employee.pin_set` | `must_change`, `is_default` | Boolean status saja | Sama seperti `reset_user_pin` |
| `device.registered` | `name`, `path` | Tidak ada (`token_hash` tidak pernah masuk ke log) | Dikembalikan aman |
| `pairing_code.created` / `.revoked` | *(kosong)* | Tidak ada (`code_hash` tidak masuk ke log) | `detail = '{}'` |
| `pairing_code.consumed` | `code_id`, `device_id` | `code_id` adalah UUID baris kode, bukan string kode pasang | Dikembalikan aman; key `code` dibuang |
| `register.created` / `.updated` | `code`, `name` | **`code`** = kode laci kasir (mis. `REG-01`), bukan kode pasang/OTP | Key `code` hanya diizinkan pada kedua aksi ini; aksi lain selalu membuang `code` |
| `register.activated` / `.deactivated` | `reason` | Tidak ada | Dikembalikan aman |
| `product.price_changed` | `product_name`, `old_price`, `new_price` | Tidak ada | Dikembalikan aman |
| `product.reactivated` / `.deactivated` / `.deleted` | `name` | Tidak ada | Dikembalikan aman |
| `product_category.*` | `name`, `old_name`, `is_active`, `organization_id`, `product_count`, `branch_count` | Tidak ada | Dikembalikan aman |
| `supplier.created` / `.updated` | `name` | Tidak ada | Dikembalikan aman |
| `store.settings_updated` | `changed`, `old`, `new` (`auto_lock_minutes`, `show_owner_in_pos`) | Tidak ada | Dikembalikan aman |
| `organization.profile_updated` | `actor_role`, `name` | Tidak ada | Dikembalikan aman |
| `branch.created` / `.switched` / `.profile_updated` / `.activated` / `.deactivated` | `organization_id`, `business_type_code`, `inventory_enabled`, `tax_enabled`, `actor_role`, `name`, `is_active` | Tidak ada | Dikembalikan aman |
| `catalog.copied` | `from_store`, `count` | Tidak ada | Dikembalikan aman |
| `onboarding.business_info_saved` | `business_type_code`, `keys_changed`, `template` | Tidak ada | Dikembalikan aman |
| `phase3.legacy_rpc_used` / `phase3.v2_rpc_used` | `rpc_name`, `register_id`, `recorded_at` | Tidak ada | Dikembalikan aman |

**Ringkasan sensitivitas:** tidak ada migration yang menulis nilai mentah PIN, hash PIN, kata sandi, token perangkat, nomor telepon/WhatsApp, email, atau teks kode pasang ke `store_activity_log.detail`. Sebagai pengaman berlapis di server, `list_activity_log` tetap membuang kunci `pin`, `pin_hash`, `hash`, `password`, `phone`, `whatsapp`, `email`, `token`, `secret`, `otp`, dan `code` (kecuali `code` milik `register.created`/`register.updated`), yang dibuktikan di `phase2_31_activity_log_overview.test.mjs`. Di UI Flutter, layar memakai whitelist field per aksi (K37) dan tidak pernah merender JSON mentah.

## Keputusan indeks (bukti `EXPLAIN ANALYZE`)

Pengujian lokal pada PGlite dengan 5.000 baris uji di dua cabang (`store_id = ANY($1::uuid[]) AND (created_at, id) < (...) ORDER BY created_at DESC, id DESC LIMIT 50`) menunjukkan:

- **Dengan indeks `(store_id, created_at DESC, id DESC)`:** PostgreSQL tetap memilih `Bitmap Index Scan on idx_store_activity_log_store` + `Sort (top-N heapsort, 24kB)` (waktu eksekusi `7.809 ms` multi-cabang, `4.561 ms` satu cabang) — indeks baru tidak pernah disentuh karena klausa `store_id = ANY(...)` tidak dapat menghilangkan pengurutan lintas cabang memakai indeks yang diawali `store_id`.
- **Tanpa indeks ekstra (memakai `idx_store_activity_log_store` yang sudah ada):** rencana eksekusi identik (`Bitmap Index Scan on idx_store_activity_log_store` + `top-N heapsort`, `8.140 ms` multi-cabang, `3.518 ms` satu cabang).
- Indeks global `(created_at DESC, id DESC)` tanpa awalan `store_id` memang menghilangkan sort pada dua cabang tunggal (`0.182 ms`), tetapi tidak dipakai karena pada skema multi-tenant hosted dengan banyak organisasi lain yang aktif menulis log, pemindaian indeks global berisiko memfilter banyak baris tenant lain.

Karena `idx_store_activity_log_store (store_id, created_at DESC)` sudah memenuhi pemindaian per cabang dan `(store_id, created_at DESC, id DESC)` tidak dipakai perencana kueri, **tidak ada indeks baru yang ditambahkan**.

## Risiko dan urutan rilis Fase B

- **Risiko:** RPC hanya baca sehingga tidak ada risiko korupsi data; risiko utamanya kebocoran lintas tenant atau kebocoran kunci sensitif jika ada migrasi mendatang yang menambah kunci sensitif baru — dimitigasi dengan pemeriksaan `current_organization_id()` + `private_has_store_permission(..., 'reports.view')` dan pelucutan kunci sensitif di server serta whitelist K37 di klien.
- **Urutan rilis:** (1) setelah approval PO: backup, preflight read-only, dry-run; (2) `db push` migration `20261205000000_phase2_31_activity_log_overview.sql` (tidak ada Edge Function baru); (3) smoke hosted: cek `list_activity_log` sebagai Pemilik (multi-cabang), Manajer (berizin saja), Kasir (nol baris), penolakan kursor tidak lengkap (`22023`), dan pembersihan sesi dicabut; (4) rilis build Flutter baru yang memuat layar Log Aktivitas dan K35 final.
