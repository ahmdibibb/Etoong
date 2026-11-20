# PK-05: Catatan Fase A dan Rencana Fase B

**Status:** revisi Fase A diajukan untuk review ulang. **Fase B belum dimulai:** tidak ada `db push`, tidak ada perubahan pada `Etoong Dev`, tidak ada smoke hosted.

Dokumen ini menggantikan judul "DB push review" untuk sementara: isinya bukti Fase A dan daftar periksa yang harus dilengkapi sebelum push, bukan bukti push.

## 1. Yang dibuat migration `20261122000000_phase2_18_business_types.sql`

| Objek | Isi |
|---|---|
| `business_group_templates` | Kuliner (`food_beverage`), Retail (`retail`), Jasa (`service`), Lainnya (`other`) |
| `business_types` | 21 kode dengan label, kelompok, dan urutan persis [Lampiran D](PRODUCT_BLUEPRINT.md#lampiran-d-jenis-usaha-dan-template-dikunci-pk-05-d-06); unik `(group_code, sort_order)`, FK ke kelompok |
| `business_template_product_categories` | 7 baris |
| `business_template_expense_categories` | 20 baris |
| `stores.province`, `stores.city` | `TEXT NULL` + `CHECK` panjang maksimal 100 |
| `stores_business_type_check` | `DROP`, diganti `stores_business_type_fkey` |
| `trg_seed_product_categories` | `DROP` + `COMMENT` pada fungsinya |
| `trg_cleanup_stale_signup` | `BEFORE DELETE` di `auth.users`; membersihkan bootstrap kandidat akun kosong dalam transaksi penghapusan, tanpa mengubah FK |
| Fungsi | `canonical_business_type_code`, `legacy_business_type_code`, `assert_business_owner`, `list_business_types`, `get_store_setup_defaults`, `apply_business_template`, `save_business_info`, `save_initial_settings`, `list_stale_unverified_accounts` |
| Fungsi diganti | `save_business_type`, `save_business_profile`, `create_branch`, `update_branch_profile`, `list_authorized_branches`, `get_business_onboarding` |

Semua RPC baru `SECURITY DEFINER` dengan `REVOKE ALL` dari `PUBLIC` dan `anon`; hanya `list_stale_unverified_accounts` yang diberikan ke `service_role`.

Laporan Fase A sebelumnya tidak mencatat bahwa delapan kode seed berbeda dari Lampiran D. Revisi memperbaiki seed dan menambahkan uji yang membaca Lampiran D langsung, karena hitungan 21 baris saja tidak mendeteksi perbedaan itu. Lampiran D tidak diubah.

## 2. Dampak ke database hosted bila Fase B disetujui

| Hal | Perkiraan dampak |
|---|---|
| Pemetaan 5 kode lama di `stores` | `culinary_cafe` → `fnb_cafe`, `minimarket` → `retail_grocery`, `retail_store` → `retail_other`, `services` → `service_other`, `other` → `other`. Cabang `retail_grocery` diperiksa sebelum pola `retail\_%` supaya tidak salah petakan |
| Kategori produk lama | 24 baris tidak disentuh. Trigger seed berhenti, jadi organisasi baru tidak mendapat 3 kategori saat signUp |
| Kategori pengeluaran | Tidak ada backfill; tombol "Terapkan template" di Profil Toko menambah milik toko satu per satu |
| Nama organisasi | `save_business_info` menolak `23514` setelah `ready`, sebelum perubahan data atau template |
| Penghapusan akun | Migration tidak menghapus akun. Fase B hanya mode kering; penghapusan riil melalui Auth Admin API memerlukan approval terpisah |

## 3. Daftar periksa Fase B (belum dijalankan)

1. **Gate 1 (read-only, setelah approval):** backup hosted dengan `catalog/relacl_before.csv`. Cek `pg_trigger` untuk `log_store_settings_change` pada `public.stores`: harus tepat satu baris, `tgisinternal = false` dan `tgenabled = 'O'` (aktif normal, mode yang dipulihkan migration). Catat pemilik tabel (`pg_class.relowner`) dan pastikan role efektif yang menjalankan migration punya hak pemilik (`pg_has_role(current_user, relowner, 'USAGE')`, atau superuser). Trigger non-internal dapat di-`DISABLE` oleh pemilik tabel; grant DML saja tidak cukup. Jangan menjalankan `DISABLE` saat Gate 1. Cek juga hak `TRIGGER` pada `auth.users` untuk pemasangan `trg_cleanup_stale_signup`. Hentikan gate bila salah satu prasyarat gagal.
2. `db push --dry-run --remote` harus menyebut tepat satu migration, `20261122000000`.
3. Approval tertulis terpisah untuk `push`, lalu untuk smoke tulis.
4. Post-push read-only: cocokkan katalog dengan Lampiran D, `stores.business_type` tanpa nilai di luar 21 kode, CHECK lama hilang, FK ada, `trg_seed_product_categories` tidak ada, `log_store_settings_change` dan `trg_cleanup_stale_signup` aktif, `has_function_privilege('anon', …)` = false untuk semua RPC baru.
5. Smoke tulis dengan akun uji baru: `save_business_info` (Kuliner) menghasilkan 3 kategori produk dan 6 kategori pengeluaran, pemanggilan kedua sebelum `ready` menambah 0; setelah `ready`, `save_business_info` dan `save_initial_settings` menolak `23514`; `apply_business_template` idempoten.
6. Konkurensi dua `save_business_info` paralel memakai klien `pg`. PGlite hanya dapat membuktikan urutan serial dan `SAVEPOINT`, bukan konkurensi nyata.
7. Setelah smoke: row count dibandingkan dengan backup, akun dan data uji dicatat.

## 4. Risiko yang belum tertutup

- Konkurensi nyata belum diuji; penguncian `SELECT … FOR UPDATE` baru terbukti secara logika.
- `stores.province` dan `city` belum punya jalur ubah setelah onboarding.
- Aset wilayah statis: perubahan wilayah tidak ikut sampai aset diperbarui.
- Tidak ada uji perangkat, `UAT passed`, atau `production ready`.

Hasil gate lokal dan daftar uji yang berubah ada di [QUALITY.md](QUALITY.md#pk-05-fase-a-lokal-20-november-2026).
