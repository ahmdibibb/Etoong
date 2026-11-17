# PK-04a Fase A: Paket Review Penegakan Role

## Status

Fase A selesai lokal. Hosted `Etoong Dev` belum disentuh. Dokumen ini bukan
approval `db push`; Fase B hanya boleh dimulai setelah approval tertulis
terpisah dari PO.

Status klaim: `implemented` dan `verified locally`. Bukan `deployed`,
`device tested`, `UAT passed`, atau `production ready`.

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

## Batas Fase A

- Tidak ada `supabase db push`, dry-run remote, backup hosted, atau smoke hosted.
- Tidak ada perubahan pada 26 migration yang sudah ter-push.
- Shift open lama `2c969903-a908-4b96-8c1b-74476905354c` tidak disentuh.
- Tidak ada commit atau push git.

## Rencana Fase B setelah approval

1. Ulangi gate lokal dan cocokkan SHA-256 migration.
2. Jalankan preflight read-only terhadap `Etoong Dev`.
3. Ambil backup sesuai prosedur aktif.
4. Jalankan `supabase db push --dry-run --remote`.
5. Tunjukkan rencana tepat satu migration kepada PO.
6. Hanya setelah approval push, jalankan `supabase db push --remote --yes`.
7. Verifikasi history, objek, ACL, policy, trigger, dan row count secara
   read-only.
8. Smoke tulis hosted memerlukan approval terpisah bila belum tercakup.
