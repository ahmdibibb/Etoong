# Laporan Spike PK-06s

**Tanggal:** 15 November 2026  
**Target:** Etoong Dev, `yxqfxlcduvbfbfyrpvbg`  
**Status:** lokal dan hosted S1-S4 selesai; fungsi spike sudah dihapus  
**Batas klaim:** bukan device tested, bukan UAT passed, bukan production ready

Ini spike sekali pakai, bukan kode produk. Rekomendasi akhirnya adalah
**GO bersyarat** untuk PK-06b dan PK-06c. Implementasi spike tidak boleh
dipromosikan menjadi kode produk.

## Hasil 9 kriteria

| No. | Status | Bukti |
|---|---|---|
| 1 | LULUS | Runtime: Edge Function deployed tanpa Docker melalui CLI 3.0.0, `--remote=yxqfxlcduvbfbfyrpvbg`, `--use-api`, dan `--yes`. Service role tersedia; hasil hanya menyimpan boolean dan panjang 41. Saat diuji fungsi `ACTIVE`, version 1, `verify_jwt=false`; S4 menghapusnya dan `functions list` kini `[]`. |
| 2 | GAGAL | Runtime: tiap akun internal membuat 1 profil, 1 toko, 1 organisasi, 1 register, dan 3 kategori. Placeholder dibersihkan sebelum ledger. Lokal: SQL usulan lulus 3/3, mempertahankan bootstrap akun biasa dan hanya membuat profil bagi akun internal. |
| 3 | LULUS | Runtime: JWT subject sesuai akun internal. Kasir `pos.sell=true`, `pos.void=false`; Manajer `pos.void=true`. Shift `opened_by` Kasir. Penjualan dibuat Kasir dan di-void Manajer. Panggilan kirim surel 0. Sesi Kasir lama tetap berjalan setelah perangkat berganti pengguna, jadi client harus membuang sesi lama. |
| 4 | GAGAL | Runtime: 5 PIN salah mengunci lintas perangkat, tetapi 10 salah paralel hanya menyimpan counter 1. Setelah kunci lewat, PIN salah menaikkan 5 menjadi 6 dan mengunci lagi; PIN benar mereset ke 0. Lokal: 10 increment Postgres atomik menghasilkan 1 sampai 10. |
| 5 | SEBAGIAN | Runtime: pencabutan biasa 401, akun nonaktif tidak dapat login, izin token lama langsung `false`, refresh setelah ban 400. Access token lama secara teknis masih memiliki sekitar 3591 detik. Balapan revoke-vs-login menghidupkan token perangkat lagi 2/10. |
| 6 | LULUS | Runtime: 6/6 pertukaran sesi berurutan dari satu IP berhasil dalam 0,73 detik. Setelah itu 24 `verifyOtp` tambahan dan 24 refresh berhasil; `verifyOtp` berikutnya, permintaan verifikasi ke-31 dalam rangkaian, mendapat 429. Burst berhenti saat itu. Satu verifikasi diterima kembali setelah 10,2 detik. Anggaran operasional: 300 pergantian/jam, dibatasi 25 per 5 menit. |
| 7 | SEBAGIAN | Runtime: `expires_in=3600`; refresh 200 dan token berotasi; reuse token lama langsung 200. Dokumentasi: refresh token pada dasarnya sekali pakai, dengan reuse interval default 10 detik. Perilaku idle berjam-jam tidak diuji. |
| 8 | LULUS | Runtime: `mailer_autoconfirm=false`, penyedia email aktif, akun internal dibuat sudah terkonfirmasi, dan sesi berhasil dengan panggilan kirim surel 0. |
| 9 | LULUS | Runtime, 20 pengukuran dari mesin pelaksana ke `ap-southeast-1`: dingin 592,37 ms; hangat p50 379,14 ms, p95/maks 704,92 ms. Target usulan 2 detik tercapai. Ini bukan jaringan seluler atau perangkat nyata. |

## Ukuran runtime

| Ukuran | Hasil |
|---|---:|
| Login dingin | 592,37 ms |
| Login hangat p50 | 379,14 ms |
| Login hangat p95 / maks | 704,92 / 704,92 ms |
| `listUsers` p50 / p95 | 33,93 / 51,21 ms |
| bcrypt p50 / p95 | 84,95 / 93,30 ms |
| `generateLink` p50 / p95 | 27,26 / 64,89 ms |
| `verifyOtp` p50 / p95 | 46,31 / 118,01 ms |
| Fungsi p50 / p95 | 278,47 / 358,27 ms |
| `expires_in` | 3600 detik |
| Pola realistis satu IP | 6/6 berhasil dalam 0,73 detik |
| Batas burst `verifyOtp` | 30 berhasil; permintaan ke-31 mendapat 429 |
| Refresh sebelum burst dihentikan | 24/24 berhasil; batas refresh tidak tercapai |
| Pemulihan satu permintaan | 10,2 detik |
| Proyeksi isi ulang teramati | sekitar 352 permintaan/jam |
| Batas dokumentasi `verify` | 30/5 menit, setara 360/jam |
| Anggaran aman yang disarankan | 25/5 menit, setara 300 pergantian/jam |
| PIN RPC sebelum Auth 429 | 60/60 berhasil; p50 45,51 ms, p95 71,87 ms |
| PIN RPC saat Auth 429 | 10/10 berhasil |

Pemindaian perangkat melalui `listUsers` hanya memerlukan satu halaman pada
fixture ini. Angka tersebut tidak memproyeksikan biaya saat jumlah akun besar.
Jalur produk harus mencari perangkat langsung dari tabel berindeks.

## Bukti runtime dan dokumentasi

Runtime berasal dari:

- `supabase/spikes/pk06s/results/20261115T111109.203Z-s1.json`
- `supabase/spikes/pk06s/results/20261115T111124.953Z-s2.json`
- `supabase/spikes/pk06s/results/20261115T113452.129Z-s3.json`
- verifikasi read-only setelah S2

Percobaan S3 pertama
`supabase/spikes/pk06s/results/20261115T112815.214Z-s3.json` tidak dipakai
untuk keputusan. Runner membaca bentuk respons SDK, bukan bentuk respons HTTP,
sehingga mengirim token kosong dan mendapat 400. Percobaan itu tetap mencapai
429 setelah 30 permintaan invalid. Fixture-nya dibersihkan, runner diperbaiki,
bucket diberi waktu 300 detik, lalu S3 diulang dengan token valid.

Dokumentasi resmi Supabase, dibaca 15 November 2026:

- sesi dan refresh reuse:
  <https://supabase.com/docs/guides/auth/sessions>
- batas laju Auth:
  <https://supabase.com/docs/guides/auth/rate-limits>
- `generateLink`:
  <https://supabase.com/docs/reference/javascript/auth-admin-generatelink>

Dokumentasi batas laju menyebut default `/auth/v1/verify` 30 permintaan per
5 menit dengan burst sampai 30, dan `/auth/v1/token` 150 per 5 menit dengan
burst sampai 30. Runtime cocok dengan burst 30 pada endpoint verifikasi.

Satu pergantian pengguna memerlukan satu `verifyOtp`. Isi ulang satu request
teramati setelah 10,2 detik, setara sekitar 352 per jam bila diproyeksikan.
Batas dokumen setara 360 per jam. Anggaran aman yang disarankan adalah 300 per
jam dengan batas 25 per 5 menit, menyisakan 5 request per window untuk trafik
Auth lain. Ini anggaran desain, bukan jaminan kapasitas; konfigurasi project
dan rolling window harus tetap dipantau.

Refresh berhasil 24 kali berturut-turut, tetapi batas refresh tidak diukur
sampai 429 karena aturan menghentikan burst pada 429 pertama dari
`verifyOtp`.

Enam pertukaran awal memakai satu akun fixture berulang, bukan enam akun Kasir
berbeda. Untuk kuota per IP, permintaannya ekuivalen dengan enam Kasir
bergantian karena identitas pengguna bukan dimensi pembatas. Ini tidak
membuktikan UX pergantian enam nama yang berbeda.

## Temuan desain

1. Pola `generateLink` + `verifyOtp` berhasil membuat sesi atas nama akun
   internal tanpa pengiriman surel.
2. State keamanan tidak boleh memakai app metadata dengan pola
   baca-ubah-tulis. Counter gagal dan pencabutan perangkat terbukti mengalami
   lost update.
3. PK-06a harus menyimpan hash PIN, counter gagal, dan `locked_until` di
   Postgres. Increment dan keputusan kunci harus satu operasi atomik.
4. PK-06c harus memakai tabel perangkat Postgres berindeks, dengan revoke
   atomik. Pemindaian seluruh Auth users tidak layak menjadi jalur produk.
5. Status aktif dan membership harus diperiksa server pada setiap RPC sensitif.
   Ini mematikan izin seketika walau JWT lama belum kedaluwarsa.
6. Ban menolak refresh, tetapi tidak dengan sendirinya menarik JWT yang sudah
   terbit. Produk perlu pencabutan sesi dan tetap tidak boleh mengandalkan JWT
   saja untuk otorisasi.
7. Akun yang sudah memiliki ledger tidak boleh dihapus. Nonaktifkan akun dan
   membership; pertahankan identitas historis.
8. Trigger `handle_new_user` harus mengenali penanda akun internal. SQL usulan
   sudah diuji lokal dan bukan migration.
9. Edge Function login publik tanpa JWT harus memakai error seragam, batas
   laju per akun, perangkat, dan IP, serta perlindungan brute force
   terdistribusi.
10. Operasi `enroll` hanya setup fixture. Produk menetapkan PIN awal melalui
    Pemilik atau Manajer yang sudah memiliki sesi dan izin.
11. Verifikasi PIN murni melalui RPC tidak memakai endpoint Auth. Seluruh
    60 permintaan sebelum 429 dan 10 permintaan saat Auth dibatasi berhasil.
    Buka kunci pengguna yang sama dapat memakai RPC dan tidak mengonsumsi
    kuota `verifyOtp`; penerbitan sesi saat ganti pengguna tetap memakai Auth.

## Rekomendasi akhir

- **PK-06b: GO bersyarat.** Pola akun internal dan
  `generateLink` + `verifyOtp` layak. Wajib memperbaiki `handle_new_user`
  melalui migration agar akun internal tidak membuat placeholder. Pembuatan
  PIN harus dilakukan Pemilik atau Manajer bersesi, bukan operasi `enroll`.
- **PK-06c: GO bersyarat.** Wajib memakai tabel perangkat Postgres berindeks,
  revoke atomik, status aktif server-side, dan batas laju sendiri. Dilarang
  memakai app metadata atau `listUsers` sebagai penyimpanan dan pencarian
  produk.
- **PK-06a:** hash PIN, counter gagal, dan waktu kunci wajib berada di
  Postgres dengan operasi atomik. Verifikasi PIN RPC dapat dipakai untuk buka
  kunci tanpa mengonsumsi kuota Auth.
- **App metadata untuk state keamanan: NO-GO.**
- Pendekatan A, karyawan dengan email, tidak dipicu karena kriteria 3 dan 6
  lulus. GO ini bukan persetujuan deploy atau klaim production ready.

## Aksi hosted

1. Mengonfirmasi target `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`.
2. Deploy `spike-pk06s-session`.
3. Membuat satu Pemilik, satu Kasir internal, dan satu Manajer internal.
4. Membuat satu toko fixture dan membersihkan dua toko placeholder.
5. Mendaftarkan dua hash token perangkat dan hash PIN fixture di app metadata.
6. Membuka satu shift, membuat satu penjualan oleh Kasir, dan void oleh
   Manajer.
7. Menjalankan kriteria 1-5 dan 7-9.
8. S2: mencabut membership, menonaktifkan toko, dan memban tiga akun.
9. S3: membuat fixture rate sementara, menjalankan pola realistis, burst Auth,
   probe pemulihan, dan verifikasi PIN RPC. Seluruh fixture S3 dibersihkan.
10. S4: menghapus `spike-pk06s-session` dengan
    `supabase functions delete spike-pk06s-session --remote=yxqfxlcduvbfbfyrpvbg --yes`.
    CLI menjawab `Deleted Edge Function`; `functions list` mengembalikan `[]`.
    Source dipindah ke `supabase/spikes/pk06s/function/index.ts`; folder
    `supabase/functions` dihapus karena kosong.

Tidak ada DDL hosted, perubahan migration, secret set, `db push`, repair,
reset, commit, atau push.

## Data permanen dan pembersihan

| Data | ID / jumlah | Status |
|---|---|---|
| Toko | `58c3489d-7f9e-4884-8088-0956beddb8ce` | `ZZ SPIKE PK-06S - NONAKTIF` |
| Pemilik | `58c3489d-7f9e-4884-8088-0956beddb8ce` | diban |
| Kasir | `b375ca09-6520-405a-9a6b-0485738b6e29` | membership nonaktif, diban |
| Manajer | `b4be826d-75fe-4372-864b-e2065d2d1bd4` | membership nonaktif, diban |
| Shift | `2c969903-a908-4b96-8c1b-74476905354c` | terbuka, opening 0 |
| Organisasi | 1 | dipertahankan |
| Register | 1 | dipertahankan |
| Kategori produk | 3 | dipertahankan |
| Produk jasa | `3bfcdd00-c361-4f38-a639-954c45206227` | dipertahankan |
| Membership | 3 | seluruhnya nonaktif |
| Transaksi | `b90b9162-c981-49ee-b724-18c49f4581cc` | voided |
| Item transaksi | 1 | dipertahankan |
| Stock movement | 0 | produk fixture tidak melacak stok |
| Financial ledger | 4 baris | dipertahankan |
| RPC idempotency | 2 baris | dipertahankan |
| Toko placeholder | 0 | dibersihkan |
| Membership aktif | 0 | dicabut |

Fungsi spike sudah dihapus pada S4. Tidak ada Edge Function tersisa di
`Etoong Dev`; source disimpan hanya sebagai artefak spike di
`supabase/spikes/pk06s/function/index.ts` dan bukan kode produk.

Perubahan file spike:

| Path | Status |
|---|---|
| `supabase/functions/spike-pk06s-session/index.ts` | dipindah |
| `supabase/spikes/pk06s/function/index.ts` | tujuan, tidak deployable |
| `supabase/functions/` | dihapus karena kosong |
| `supabase/spikes/pk06s/run_spike.mjs` | runner S1-S4 |
| `supabase/spikes/pk06s/results/*.json` | bukti tanpa rahasia |
| `supabase/spikes/pk06s/handle_new_user_internal_*` | bukti lokal L1/L2 |

## Gate lokal dan batas verifikasi

Sebelum dan sesudah spike:

- `flutter analyze`: 0 isu
- `flutter test`: 500/500
- `test:pglite`: 210/210
- fresh setup: 39 sumber, 33 tabel, 132 fungsi
- smoke fresh: lulus
- test lokal spike: 3/3

Working tree hanya berisi dokumen dan folder spike/function. Tidak ada migration
atau file Flutter yang berubah.

Belum diverifikasi:

- pemulihan penuh seluruh bucket setelah 429; yang terukur adalah waktu sampai
  satu permintaan berikutnya diterima;
- idle session berjam-jam;
- jaringan seluler biasa;
- perangkat nyata;
- UAT dan kesiapan produksi.

## Langkah berikutnya

1. `OPS-ROLLOUT.T1`: susun rencana rollout per client untuk urutan migration,
   deploy Edge Function, dan pengaturan Auth. Belum dikerjakan.
2. `PK-06a` memakai temuan kriteria 4 dan 11: PIN, counter, dan kunci di
   Postgres atomik; verifikasi PIN lewat RPC.
3. `PK-06b` dan `PK-06c` mengikuti syarat GO di atas. Keduanya belum dimulai.
