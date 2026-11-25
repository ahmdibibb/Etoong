# H3: rencana implementasi sesi kasir

**Tujuan:** pisahkan istirahat, tutup kasir, pergantian pengguna, dan pelepasan perangkat tanpa menyediakan jalan pintas keluar saat shift masih berjalan.

**Acuan:** `docs/PLAN_ALUR_PRODUK.md`, `docs/ALUR_PRODUK.md`, `docs/PRODUCT_BLUEPRINT.md`, dan keputusan PO K5-email. Pakai Riverpod, Flutter Material, Supabase, dan alur shift/masuk perangkat yang sudah ada. Fase A saja; tidak ada commit, push, atau akses hosted.

## Batas dan pemeriksaan utama

- Drawer dan POS memakai satu hasil `evaluateOpenShiftGate`. K17 membatasi pemeriksaan keluar ke register perangkat ini di cabang aktif. Status belum diketahui tidak boleh membuka jalur keluar. D2 tetap berlaku hanya saat Buka Kasir.
- K5 hanya berlaku di layar kunci. Gagal PIN, gagal verifikasi email, akun bukan Pemilik cabang, dan batal tidak mengganti sesi aktif atau menutup shift sebelumnya.
- K15 harus menutup konten sebelum bisa dipakai, termasuk saat pemeriksaan token atau akses aplikasi belum selesai. Perubahan `authEpoch` bukan bukti PIN benar.
- Pakai komponen dan tema Etoong yang ada. Konten memanjang bisa digulir; target sentuh minimal 48 dp. Cek 360×800, 800×360, 800×1280, dan 1280×800 pada skala teks 1.0, 1.5, 2.0.
- Satu migration forward-only, tanpa perubahan migration lama. H4, L1, L2, dan PIN offline tetap di luar lingkup.

## Urutan kerja

### 1. Kontrak daftar perangkat (H3.T1–T2)

- [ ] Tambah tes merah di `supabase/tests/phase2_23_device_supervisor_flag.test.mjs` dan `supabase/functions/tests/device_login.test.mjs` atau `handlers.test.mjs`. Cek Pemilik/Manajer `true`, Kasir/Gudang/Staf `false`, Pemilik tersembunyi dan karyawan nonaktif tidak tampil, urutan nama tetap, dan `anon`/`authenticated`/PUBLIC tidak punya EXECUTE.
- [ ] Buat `supabase/migrations/20261127000000_phase2_23_device_supervisor_flag.sql` dari definisi terakhir. Tambah `can_supervise BOOLEAN`, berdasarkan `private_store_role_of` pada cabang perangkat dan izin `shift.manage`. Pertahankan ACL dan perilaku roster lain. Daftarkan migration dan tes pada paket tes dan fresh setup.
- [ ] Perbarui `supabase/functions/device-employees/handler.ts` dan `lib/features/devices/models/device_models.dart`: hanya `true` eksplisit yang berarti boleh mengawasi. Untuk K5-email, pakai `store_id` dari `private_device_lookup` yang sudah memverifikasi token di Edge, di tingkat respons roster, tanpa mengirim `owner_id` ke klien anonim. Tes Edge juga memastikan hash token dan email tidak keluar. Cek assertion regresi PK-06c yang membandingkan kunci respons; perbarui kontrak fixture tanpa menjalankan hosted.
- [ ] Jalankan tes PGlite dan Edge yang relevan sebelum/sesudah perubahan, catat angka. Jangan membuat RPC baru untuk roster atau pencarian nama.

### 2. Status shift dan pintu keluar (H3.T3–T5)

- [ ] Tes merah di `test/features/cash_shift/` dan `test/widgets/`: semua mode gate, nama dari roster bertoken/fallback, POS dan drawer memakai hasil yang sama, izin tutup paksa, loading/error, lock offline, dan konfirmasi keluar. Uji shift sendiri di register lain agar `needsOpen` tidak salah dibaca sebagai izin keluar.
- [ ] Pindahkan state dan evaluator yang dipakai `lib/screens/pos/pos_screen.dart` ke provider di `lib/features/cash_shift/providers/`; simpan tampilan gate di `lib/screens/pos/widgets/open_shift_gate.dart`. Isi `shift` pada mode `hidden` untuk tindakan tutup. Gunakan aksi sheet yang sama dari POS dan `lib/widgets/app_drawer.dart`, termasuk tutup paksa.
- [ ] Gunakan status register yang sama untuk pemeriksaan keluar (K17), tanpa fungsi baca lintas cabang. Jangan menganggap kegagalan pemeriksaan sebagai “tidak ada shift”.
- [ ] Ubah tindakan `logout` di `lib/config/app_navigation.dart` dan `lib/widgets/app_drawer.dart`: dengan shift, hanya tutup atau batal; offline, hanya kunci atau batal. Tanpa shift, konfirmasi lalu `signOut`. `lib/features/cash_shift/screens/shift_close_flow_sheet.dart` mengembalikan `true` hanya setelah penutupan berhasil; batal/gagal tidak memanggil `signOut`. Router menentukan `/device-login` atau `/login`.

### 3. Layar kunci dan sesi awal (H3.T6–T7)

- [ ] Tes merah di `test/features/lock/`: PIN pengguna aktif, tombol "Bukan [nama]?" untuk shift terbuka, daftar `can_supervise`, daftar kosong, offline, tanpa shift, serta pertukaran sesi pengawas yang mempertahankan shift. Tambahkan tes auth untuk pemulihan `initialSession` bertoken, token terlambat, mulai tanpa token, login baru, dan perubahan `authEpoch` saat terkunci.
- [ ] Di `lib/features/lock/widgets/lock_host.dart`, pertahankan `verify_my_pin` untuk buka kunci pengguna aktif. Daftar pengawas berada di sheet yang bisa digulir dan memakai `PinPad` + `DeviceService.login`; hanya sukses yang membuka kunci. Tanpa shift, pertahankan Ganti pengguna; saat kepemilikan shift belum diketahui, jangan izinkan ganti sembarang orang.
- [ ] Jalur K5-email: buat `SupabaseClient` langsung, tanpa lapisan penyimpanan sesi Flutter dan dengan `AuthClientOptions(autoRefreshToken: false)`. Verifikasi kredensial lalu baca `stores.owner_id` untuk `store_id` dari roster bertoken, dengan klien terpisah. Jika bukan Pemilik, tidak bisa diperiksa, batal, atau sesi asal berubah, jangan panggil `setSession` pada klien utama. Buang klien sementara pada setiap hasil. Setelah cocok, pilih cabang perangkat memakai jalur cabang yang ada jika diperlukan; pindahkan sesi dengan `setSession(refreshToken)`, muat ulang data akun, lalu buka kunci. Tes memakai klien HTTP lokal tiruan dan memeriksa sesi utama, bukan hanya pesan UI.
- [ ] `lib/features/lock/providers/lock_provider.dart` dan `lib/app.dart`: putuskan kunci startup dari sesi pertama dan pemeriksaan token sebelum shell interaktif. Kunci bertahan melewati `authEpoch`; pergantian yang berhasil lewat K5 atau PIN yang sah membuka kunci. Login baru dan `/device-connect` tidak diperlakukan sebagai pemulihan startup.

### 4. Lepaskan perangkat (H3.T8–T9)

- [ ] Tes merah untuk `DeviceStorage`/`DeviceService`: simpan ID dari RPC bersama token, bersihkan keduanya, token lama tanpa ID tetap terbaca. Uji `lib/features/devices/screens/device_settings_screen.dart`: hanya Pemilik bertoken yang melihat Lepaskan, ID yang tepat dicabut, kata sandi salah tidak menghapus apa pun, jalur lama mengingatkan cabut manual, dan shift terbuka memblokir pelepasan/keluar hingga ditutup.
- [ ] Ubah penyimpanan dan pendaftaran di `lib/features/devices/services/`. Hapus Keluar Akun dari `lib/screens/settings/settings_screen.dart`; tempatkan tindakan Pemilik di Pengaturan > Perangkat. Jalur tanpa ID tetap memverifikasi kata sandi sebelum menghapus penyimpanan lokal. Terapkan pemeriksaan shift yang sama pada Keluar untuk sesi tanpa token.
- [ ] Audit jalan keluar yang sudah ada, termasuk ganti PIN wajib dan galat akses. Jangan menyamakan sesi yang benar-benar dicabut oleh server dengan keluar sukarela.

### 5. Layout, dokumen, dan gate

- [ ] Tambahkan `test/layout/h3_cashier_session_layout_test.dart`: drawer semua mode, dialog Keluar Kasir, layar kunci dan sheet pengawas (termasuk fallback email), Pengaturan > Perangkat dan dialog pelepasan. Ukur target sentuh dari widget yang benar-benar menerima tap; pastikan bisa digulir dan tidak overflow di seluruh 12 kombinasi.
- [ ] Selaraskan ALUR, Blueprint, PRD, PLAN, DATABASE, QUALITY, dan HISTORY. Catat D4 tanpa serah terima, K6 tidak berlaku, K5-impl, K5-email, K15, serta tindak lanjut verifikasi PIN lokal PK-09. Tambahkan `docs/H3_DB_PUSH_REVIEW.md` dengan SHA-256 aktual, ACL, risiko, dan urutan migration → Edge `device-employees` → build H3. Edge lama tidak mengirim `can_supervise`, jadi roster pengawas H3 kosong jika urutan terbalik.
- [ ] Jalankan `flutter analyze`, `flutter test`, `test:pglite`, `build:fresh`, `smoke:fresh`, `npm run test:functions`, `npm test` dari Git Bash, dan `git diff --check`. Bandingkan baseline 1.388/18, 547, 62; catat hasil aktual, bukti merah/hijau, dan batas verifikasi. Tidak ada rilis atau uji hosted.
