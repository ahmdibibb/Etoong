Lakukan SCAN BUG TERSEMBUNYI pada Flutter POS app "Kopras POS" (Supabase + Riverpod 3 + GoRouter 17). Ini AUDIT BACA-SAJA: jangan ubah file apa pun sampai saya menyetujui daftar temuan.

## TUJUAN
Cari bug yang TIDAK tertangkap `flutter analyze`: bug yang hanya muncul di kondisi tertentu (jaringan putus, tap ganda, pergantian hari, pindah akun, build release, data banyak). Fokus pada hal yang bisa membuat uang, stok, atau data antar toko menjadi salah.

## ATURAN
1. Baca kode sungguhan sebelum menuduh. Tiap temuan wajib menyebut file:baris dan potongan kode pendek sebagai bukti.
2. Bedakan tegas: TERBUKTI (alurnya sudah dibaca dari awal sampai akhir) vs DUGAAN (perlu dites di perangkat). Jangan menyajikan dugaan sebagai fakta.
3. Jangan memperbaiki apa pun dan jangan menjalankan migration. Jika menemukan kredensial atau PIN, sebut lokasinya saja, jangan tampilkan nilainya.
4. Jangan laporkan masalah gaya/format. Hanya yang bisa menyebabkan hasil salah, crash, data bocor, atau data hilang.
5. Jangan ulang temuan yang sudah ada di prompt Maintenance (PIN plaintext, policy expense_categories, route ganda, maybeSingle di absensi, timezone absensi), kecuali kamu menemukan bagian lain dari masalah yang sama.

## LANGKAH 0 - Persiapan otomatis
- Jalankan `flutter analyze`, `dart fix --dry-run`, `flutter pub outdated`. Laporkan paket yang discontinued atau tertinggal versi mayor; periksa status pemeliharaan blue_thermal_printer.
- Cari penanda: TODO, FIXME, HACK, XXX, print(, debugPrint(, catch (_), blok catch kosong, onPressed: () {} kosong, UnimplementedError.

## LANGKAH 1 - Uang dan perhitungan
- Telusuri alur hitung dari keranjang sampai struk dan database: subtotal, diskon, pajak, total. Apakah rumus dan pembulatan IDENTIK di cart, struk, RPC SQL, dan rekap kas? Cari double/num/round/toInt yang dipakai untuk Rupiah.
- Total yang dikirim dari Dart vs dihitung ulang di server: bisa dimanipulasi atau berselisih?
- Transaksi void/batal: ikut terhitung di rekap, laporan, atau grafik? Semua query agregat memfilter status yang sama?
- Agregasi yang dihitung di Dart dari hasil query (contoh: getDailySummary): apakah ada limit/range? Batas baris default Supabase (umumnya 1.000, cek setting API proyek) bisa memotong hasil secara diam-diam sehingga total salah. Usulkan pindah ke SQL/RPC bila berisiko.

## LANGKAH 2 - Alur transaksi (checkout)
- Tap ganda tombol bayar/simpan: ada penjaga in-flight? Bisa membuat transaksi ganda?
- Jaringan putus atau timeout di tengah checkout: keranjang dikosongkan sebelum sukses dikonfirmasi? Ada retry yang bisa menggandakan transaksi?
- Gagal cetak struk (printer mati/Bluetooth putus): transaksi tetap tersimpan dan UI tidak macet?
- Jika kolom current_stock sudah ada: dua kasir menjual produk yang sama bersamaan, apakah stok bisa minus? Pengurangan harus atomik di SQL, bukan baca-lalu-tulis dari Dart.

## LANGKAH 3 - Riverpod dan siklus hidup
- BuildContext dipakai setelah await tanpa context.mounted/mounted; Navigator, GoRouter, atau ScaffoldMessenger dipanggil setelah dispose.
- ref.read di dalam build, ref.watch di dalam callback, state diubah setelah provider di-dispose, provider tanpa autoDispose yang menyimpan data per-toko.
- LOGOUT / GANTI AKUN: apakah semua provider data (produk, keranjang, rekap, karyawan) di-invalidate? Periksa apakah akun B bisa melihat data cache akun A.
- Timer, StreamSubscription, TextEditingController, FocusNode, AnimationController, dan debounce yang tidak di-dispose/cancel (termasuk timer kunci PIN).
- AsyncValue: value! atau requireValue tanpa cek loading/error; error yang ditelan tanpa ditampilkan ke pengguna.

## LANGKAH 4 - Supabase dan data
- .single() pada query yang bisa mengembalikan 0 atau lebih dari 1 baris; maybeSingle pada data yang bisa duplikat.
- Cast tanpa null-check: as String, as int, as num, ['x']! pada JSON; DateTime.parse pada nilai nullable; status/enum string yang tidak cocok dengan nilai di database. Bandingkan SETIAP fromJson dengan kolom sebenarnya di migration (salah ketik nama kolom, kolom yang sudah di-rename).
- Query tanpa limit pada tabel yang terus tumbuh (transactions, attendance_records, daily_expenses); N+1 (query di dalam loop); select() tanpa kolom eksplisit.
- Operasi multi-langkah dari Dart yang seharusnya atomik (dua insert/update berurutan) tanpa RPC.
- Sesi: token kedaluwarsa, refresh gagal, user null di tengah operasi; GoRouter redirect/auth guard (rute yang bisa dibuka tanpa login, loop redirect, deep link saat logout).

## LANGKAH 5 - Database dan RLS (baca semua supabase/migrations dan schema.sql)
- Setiap tabel di schema public: RLS aktif? Ada policy USING (true) atau tanpa filter store_id? Policy UPDATE tanpa WITH CHECK?
- Fungsi SECURITY DEFINER: ada SET search_path? Memeriksa toko/pemilik sebelum bertindak? EXECUTE masih terbuka untuk anon/PUBLIC?
- View tanpa security_invoker; bucket storage publik; trigger yang menimpa store_id saat UPDATE (BEFORE INSERT OR UPDATE).
- Urutan migration: apakah bisa dijalankan dari nol sampai selesai? Cari referensi ke tabel/fungsi yang baru dibuat di file setelahnya (seperti masalah tabel employees).
- Index untuk kolom yang sering difilter (store_id, created_at, status, FK); ON DELETE yang menyisakan data yatim atau menghapus data keuangan.

## LANGKAH 6 - Build release dan platform
- Android: izin INTERNET di main AndroidManifest (bukan hanya debug/profile), izin Bluetooth (BLUETOOTH_CONNECT dan BLUETOOTH_SCAN untuk Android 12 ke atas) beserta permintaan runtime-nya, aturan R8/proguard, minSdk, signing.
- iOS: Info.plist untuk Bluetooth dan izin lain, App Transport Security.
- Kredensial: bagaimana SUPABASE_URL/ANON_KEY dibaca saat dart-define tidak diberikan (gagal dengan pesan jelas atau null diam-diam?). Cari service_role key, file .env yang ter-commit atau terdaftar di assets pubspec, dan isi .gitignore.
- Log: AppLogger/print/debugPrint yang mencetak PIN, token, email, body respons, atau data pelanggan.

## LANGKAH 7 - UI
- Overflow di layar kecil (360 dp) dan font besar (text scale 1.5 sampai 2.0); ListView di dalam Column tanpa batas tinggi; keyboard menutup tombol atau field.
- Daftar panjang tanpa builder; gambar tanpa cache/ukuran; rebuild boros di cart_screen dan receipt_preview.
- State loading/kosong/error yang hilang; tombol yang tidak melakukan apa-apa; rute atau layar yang tidak bisa dijangkau.

## FORMAT LAPORAN (satu tabel ringkas, lalu detail, urut tingkat keparahan)
Tiap temuan: ID (B-01, B-02, ...), tingkat, status (TERBUKTI/DUGAAN), file:baris, bukti kode singkat, skenario pemicu (langkah-langkah), dampak, saran perbaikan (untuk uang/stok usahakan di server/SQL), perkiraan usaha (kecil/sedang/besar).
Tingkat: P0 = uang/stok salah atau data bocor antar toko; P1 = crash atau fitur utama rusak; P2 = kasus langka atau performa menurun; P3 = kecil.

Akhiri dengan:
1. Ringkasan jumlah temuan per tingkat.
2. Daftar area yang TIDAK bisa kamu verifikasi dari kode saja dan harus dites di perangkat.
3. CHECKLIST TES MANUAL di perangkat nyata (10-15 skenario konkret, misalnya: checkout dengan mode pesawat, tap bayar dua kali, logout lalu login akun lain, absen sekitar pukul 00:00 WIB, printer dimatikan saat cetak, aplikasi dimatikan paksa saat transaksi, layar kecil dengan font besar, build release di HP asli).

Setelah laporan, BERHENTI. Saya yang memilih temuan mana yang diperbaiki. Perbaikan nanti dikerjakan per batch (P0 dulu); tiap bug yang diperbaiki dibuatkan satu test regresi bila bisa diuji otomatis, dan flutter analyze harus bersih setelah tiap batch.