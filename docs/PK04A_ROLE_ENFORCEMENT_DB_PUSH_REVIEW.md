# PK-04a: Penegakan Role — Fase A dan Fase B

## Status

Fase A dan Fase B selesai. PO memberi approval tertulis untuk Fase B, push,
dan smoke tulis. Migration diterapkan ke hosted `Etoong Dev` pada
17 November 2026.

Status klaim: `implemented`, `verified locally`, dan
`deployed to Etoong Dev`. Bukan `device tested`, `UAT passed`, atau
`production ready`.

## Migration yang diusulkan

- File:
  `supabase/migrations/20261118000000_phase2_14_role_enforcement.sql`
- SHA-256:
  `d5f5758ab464c2ac21e3d9f42184c9e4129ac01d5e398f11f695bfbd94ffb662`
- Posisi: setelah
  `20261117000000_phase2_13_shift_close_report.sql`
- Bentuk: satu migration, satu transaksi, replay-safe.
- Preflight menerima 70 pasangan role-izin sebelum pemasangan atau 76 setelah
  pemasangan. Postflight mewajibkan 76.

## Perubahan kontrak

1. Izin baru `expenses.record` dan `expenses.manage`; matriks akhir 28 izin,
   76 pasangan role-izin.
2. Pengeluaran dan kategori memakai RPC
   `delete_expense_v1`, `create_expense_category_v1`, dan
   `delete_expense_category_v1`; DML langsung dicabut dari role API.
3. `pos.discount`, `products.price.edit`, `store.tax`, dan
   `attendance.report` ditegakkan server.
4. Manajer mendapat `staff.manage` dengan batas target Manager dan Owner.
5. Mutasi register memakai `store.settings`; baca tetap mengikuti kontrak
   register yang ada.
6. Audit ditambah untuk harga, pengaturan toko, supplier, karyawan,
   pengeluaran, organisasi, dan cabang.
7. `void_transaction_v2` memerlukan bukti PIN. Transaksi diperiksa sebelum
   bukti dikonsumsi; transaksi yang sudah dibatalkan tidak menghabiskan bukti.
   Kontrak lama menjadi stub `0A000`.

## Kompatibilitas Flutter minimum

Build baru:

- memverifikasi PIN dengan purpose `void_transaction`;
- memanggil `void_transaction_v2`;
- memakai tiga RPC baru untuk hapus pengeluaran dan mutasi kategori;
- memetakan `42501`, `0A000`, `P0002`, dan `23514`.

PK-04b tidak harus dirilis bersamaan. PK-04b tetap mencakup gate rute, drawer,
rail tablet, dan ganti cabang.

## Bukti lokal

- Test khusus PK-04a: 82/82 lulus.
- Paritas izin: 1/1 lulus, 28 izin dan 76 pasangan.
- PGlite penuh: 358/358 lulus pada 22 berkas.
- Fresh build: 42 sumber, 35 tabel, 152 fungsi.
- Fresh smoke: PASS.
- Test Flutter terarah: 22/22 lulus; analyze terarah 0 isu.
- Flutter penuh: analyze 0 isu; test 538/538 lulus.
- `tool/verify.sh` melalui Git Bash: exit 0; analyze 0 isu, redaction guard
  lulus, dan 538 test Flutter hijau.
- `git diff --check`: exit 0; hanya peringatan normalisasi LF ke CRLF.

## Hasil Fase B

- Target: `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`).
- Preflight: 26 migration, 70 pasangan role-izin, 26 izin, 35 tabel,
  144 fungsi; RLS pengeluaran/kategori/absensi aktif.
- Backup pra-push:
  `D:\Etoong-db-backups\20261117_132808`.
  Backup berisi 236 berkas; validasi encoding, row count, dan JSON masing-masing
  0 masalah.
- Dry-run merencanakan tepat satu migration, tanpa seed atau roles.
- Push menerapkan
  `20261118000000_phase2_14_role_enforcement.sql` tanpa error.
- Postflight: history 27/27, 28 izin, 76 pasangan role-izin, 35 tabel,
  152 fungsi.
- `authenticated` tidak memiliki `INSERT`, `UPDATE`, atau `DELETE` langsung
  pada `daily_expenses` dan `expense_categories`.
- Empat trigger harga/pajak/audit aktif; policy pengeluaran dan absensi sesuai
  kontrak.
- Dry-run ulang setelah push menyatakan remote up to date.
- Shift `2c969903-a908-4b96-8c1b-74476905354c` tetap `open`.

## Smoke hosted

- PK-04a: **10/10**. Mencakup JWT/PostgREST nyata untuk harga Gudang, pajak
  Manajer, eskalasi role, pengeluaran Kasir, stub void `0A000`, policy absensi,
  RPC kategori, pencabutan DML langsung, dan audit harga/pajak.
- PK-02: **18/18**. Membuktikan bcrypt dan bukti PIN nyata, void v2,
  penutupan shift, idempotensi, dan konkurensi.
- Phase 4/5: **29/29**.
- Phase 3 Enforce: **9/9**.
- PK-06a: **9/9**; skew `amr` terukur `-3s` dan diterima batas `>= -5`.
- Register v2: **21/21**.

Smoke PK-04a bersih: 0 profile, produk, atau karyawan fixture tersisa. Smoke
finansial mempertahankan fixture yang tidak dapat dihapus karena ledger
append-only. Dibanding baseline sebelum smoke, hosted bertambah 3 store,
3 organization, 4 profile, dan 19 entri ledger; transaksi kembali ke jumlah
baseline. Identitas run yang baru:

- PK-02: `pk02-smoke-20261117063531-24f661`
- Enforce: `mwkbkkqwec5e4e`
- Register v2: `mwkblg7qfc7686`

## Batas klaim

- Tidak ada perubahan pada 26 migration yang sudah ter-push.
- Tidak ada commit atau push git.
- Build aplikasi baru belum dirilis.
