# Spike PK-06s

**SEKALI PAKAI, BUKAN KODE PRODUK.**

Spike ini menguji keputusan D-17: akun internal tanpa email operasional,
perangkat terdaftar, dan penerbitan sesi lewat `generateLink` lalu
`verifyOtp`. Menjadikan kode ini kode produk memerlukan paket baru.

## Batas

- Tidak ada migration, DDL hosted, perubahan fungsi/trigger hosted, atau
  perubahan Flutter.
- State sementara disimpan di `auth.users.app_metadata`.
- Key diambil saat runtime lewat Supabase CLI, hanya disimpan di memori proses,
  dan tidak dicetak atau ditulis ke hasil.
- PIN, token perangkat, token OTP, access token, dan refresh token tidak
  dicetak atau ditulis ke hasil.
- Target tetap `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`.

## Bukti lokal

```powershell
node --test supabase/spikes/pk06s/handle_new_user_internal.test.mjs
```

Test menjalankan SQL usulan hanya di PGlite. SQL itu:

- mempertahankan bootstrap akun biasa;
- membuat profil saja untuk metadata `etoong_internal = 'true'`;
- membuktikan akun internal dapat diberi store dan membership oleh service role,
  lalu memakai `has_store_permission`;
- memastikan akun internal terkonfirmasi dan memiliki penanda yang wajib
  dikecualikan oleh pembersih akun D-02;
- membandingkan increment atomik Postgres dengan lost update pada metadata.

`handle_new_user_internal_proposed.sql` adalah referensi untuk PK-06b, bukan
migration dan tidak boleh dijalankan pada hosted selama spike.

## Rencana hosted dan status pelaksanaan

S1-S3 sudah dijalankan. Prosedur aslinya: setelah approval `approve spike`, S1 akan:

1. Mengonfirmasi target ref dan nama project lewat CLI.
2. Deploy `spike-pk06s-session` dengan `--use-api --no-verify-jwt`.
3. Mengambil anon key dan service role key lewat CLI hanya ke memori proses.
4. Membuat satu akun Pemilik biasa, satu toko `ZZ SPIKE PK-06S`, satu akun
   internal Kasir, dan satu akun internal Manajer.
5. Mencatat artefak trigger lama pada dua akun internal, lalu memindahkan
   profil dan membership ke toko fixture.
6. Menghapus toko placeholder internal hanya jika belum memiliki ledger.
7. Menyimpan dua hash token perangkat serta hash bcrypt PIN di app metadata.
8. Menguji kriteria 1-5 dan 7-9, termasuk 20 pengukuran login, lima PIN salah,
   10 percobaan paralel, pencabutan perangkat, nonaktif membership, ban, dan
   refresh token.
9. Bila PO mengizinkan penjualan permanen, membuat satu produk jasa, satu
   checkout oleh Kasir, dan satu void oleh Manajer. Bila tidak, hanya membuka
   shift dengan opening 0 dan menguji izin tanpa penjualan.
10. Menulis hasil tanpa rahasia ke `results/<timestamp>-s1.json`.

**Keputusan PO:** Supabase CLI 3.0.0 memakai `--remote=<ref>`. Help untuk
`functions deploy`, `delete`, dan `list` sudah diperiksa. Runner memakai
`--remote=yxqfxlcduvbfbfyrpvbg`; CLI tidak diperbarui.

S1, S2, dan S3 dijalankan pada 15 November 2026. Bukti tanpa rahasia:

- `results/20261115T111109.203Z-s1.json`
- `results/20261115T111124.953Z-s2.json`
- `results/20261115T113452.129Z-s3.json`
- laporan `docs/PK06S_SPIKE_REPORT.md`

S4 menghapus fungsi `spike-pk06s-session` dari `Etoong Dev`. `functions list`
mengembalikan `[]`, jadi tidak ada Edge Function yang tersisa di project itu.

Perintah S1, hanya setelah approval:

```powershell
node supabase/spikes/pk06s/run_spike.mjs s1 --allow-permanent-sales=yes
```

atau:

```powershell
node supabase/spikes/pk06s/run_spike.mjs s1 --allow-permanent-sales=no
```

## Data yang mungkin tertinggal

Perkiraan maksimum S1:

- 3 akun Auth: satu Pemilik, satu Kasir, satu Manajer;
- 1 toko, 1 organisasi, 1 register, dan 3 kategori bawaan;
- 2 membership;
- 1 shift dengan opening 0;
- bila disetujui: 1 produk jasa, 1 penjualan, 1 void, item transaksi, movement,
  receipt, dan baris financial ledger terkait.

Toko placeholder dari dua akun internal diperkirakan sementara saja dan
dihapus setelah terbukti aman. Shift dan ledger tidak akan dihapus.

## Pembersihan S2

```powershell
node supabase/spikes/pk06s/run_spike.mjs s2
```

Runner membaca hasil S1 terbaru. Bila ledger sudah ada, ia tidak mencoba
menghapus data: membership dicabut, toko dinonaktifkan dan diberi label
`NONAKTIF`, lalu akun diban. Bila tidak ada ledger, ia mencoba menghapus
fixture secara normal. Semua sisa dicatat.

## Burst test S3

Risiko S3: login dari IP mesin ini dapat terkena 429 selama beberapa menit.
Tahap ini hanya dijalankan paling akhir setelah approval terpisah
`approve burst test`.

```powershell
node supabase/spikes/pk06s/run_spike.mjs s3 --approved=yes
```

Runner lebih dulu mencoba enam pergantian realistis, lalu berhenti pada 429
pertama atau maksimum 60 putaran `verifyOtp` dan refresh. Setelah 429, burst
berhenti dan runner hanya memeriksa pemulihan setiap 10 detik, paling lama
10 menit.

Hasil valid S3: 6/6 pergantian realistis berhasil; total 30 verifikasi
berhasil dan permintaan ke-31 mendapat 429; 24 refresh berhasil sebelum burst
dihentikan; satu verifikasi diterima kembali setelah 10,2 detik. PIN RPC
berhasil 60/60 sebelum dan 10/10 saat Auth dibatasi. Fixture S3 dibersihkan.

Operasi `enroll` pada Edge Function hanya untuk menyiapkan fixture spike.
Produk harus menetapkan PIN awal melalui aksi Pemilik atau Manajer yang
memiliki sesi dan izin sesuai role.

## Undeploy S4

S4 selesai pada 15 November 2026 dengan perintah:

```powershell
supabase functions delete spike-pk06s-session --remote=yxqfxlcduvbfbfyrpvbg --yes
supabase functions list --remote=yxqfxlcduvbfbfyrpvbg -o json
```

Hasil: `Deleted Edge Function`; daftar fungsi mengembalikan `[]`.

Source fungsi dipindah ke `supabase/spikes/pk06s/function/index.ts` agar deploy
massal di masa depan tidak menghidupkannya kembali. Folder `supabase/functions`
dihapus karena kosong. Runner S4 tetap ada sebagai catatan prosedur.

## Keputusan dan approval

- S1 dengan satu penjualan dan satu void sudah disetujui dan selesai.
- S3 burst test sudah disetujui dan selesai.
- S4 undeploy sudah selesai. Spike ditutup.
