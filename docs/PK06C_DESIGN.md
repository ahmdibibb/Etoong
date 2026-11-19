# PK-06c: Perangkat Terdaftar, Masuk Nama + PIN, Kunci Otomatis

**Fase:** A0 disetujui PO. Fase A dilaksanakan lokal; Fase B menunggu persetujuan tertulis.
**Bergantung pada:** PK-06a, PK-06b, PK-06s (GO bersyarat).
**Menutup:** A-03, D-13, D-17, sisa S-13, sisa D-05.
**Batas klaim:** rancangan, bukan hasil uji.

## Keputusan PO (disetujui)

| Butir | Keputusan | Catatan |
|---|---|---|
| 2 | Klaim `amr` password ≤ 5 menit, toleransi skew umur ≥ -5 detik | Bukan kata sandi di body |
| 6 | (i) hapus `auth.sessions` + (iii) `private_assert_session_active()` + (ii) JWT 900 detik | (a) uji SQL di hosted, fallback `admin.signOut`; (b) sesi tak tercatat lolos, sesi tercatat dicabut ditolak; (c) 900 detik = tugas OPS-ROLLOUT.T1 |
| 8 | Tambah `flutter_secure_storage` + penanda `installed` | Token saja |
| 10 | `/access` dan `ManageAccessScreen` **dipertahankan**; menu "Akun Email" disembunyikan bila tidak ada anggota email non-Owner; `/absensi/karyawan` dipensiunkan; RPC lama tetap | Dasar: layar Karyawan tidak bisa mengubah peran akun email |

Aturan `amr` di server: usia klaim `method=password` antara -5 dan 305 detik.

---

## 1. Model data perangkat

Tabel baru `public.registered_devices`:

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | uuid | PK, `gen_random_uuid()` |
| `store_id` | uuid | NOT NULL, FK `stores(id)` ON DELETE CASCADE |
| `name` | text | NOT NULL, 1–60 karakter, unik per toko (`lower(btrim(name))`) |
| `token_hash` | text | NOT NULL, 64 heksadesimal, UNIQUE |
| `created_by` | uuid | FK `auth.users(id)` ON DELETE SET NULL |
| `created_at` | timestamptz | NOT NULL, default `now()` |
| `last_used_at` | timestamptz | NULL |
| `blocked_until` | timestamptz | NULL atau akhir blokir massal |
| `revoked_at` | timestamptz | NULL = aktif |
| `revoked_by` | uuid | FK `auth.users(id)` ON DELETE SET NULL |

- Pencarian: `UNIQUE (token_hash)` sudah menjadi indeks B-tree. Tidak ada indeks kedua pada kolom yang sama.
- Nama unik per toko memakai indeks parsial `WHERE revoked_at IS NULL` supaya perangkat lama tidak menghalangi nama yang dipakai ulang.
- RLS aktif. `REVOKE ALL ON TABLE ... FROM PUBLIC, anon, authenticated`. Tidak ada grant SELECT/INSERT/UPDATE/DELETE ke klien; semua lewat RPC `SECURITY DEFINER` atau Edge Function service_role. Karena itu tidak ada policy RLS yang perlu ditulis (RLS aktif + nol grant = nol akses).
- Token: 32 byte dari `Random.secure()` di Flutter, dikodekan base64url tanpa padding (43 karakter). Hash: SHA-256 atas string token, 64 heksadesimal, dikirim ke RPC pendaftaran.
- Perbandingan: baris diambil lewat indeks hash, lalu Edge Function membandingkan hash dengan `crypto.subtle`/pembanding waktu-konstan sebelum dipakai. Kesetaraan indeks sendiri tidak membocorkan token 256 bit.
- Token mentah disimpan di secure storage. Saat login/ambil nama, token dikirim lewat TLS ke Edge Function sebagai kredensial; tidak ikut respons.

Tabel pendamping `public.registered_device_sessions` (untuk butir 6):

`id uuid PK`, `device_id uuid NOT NULL FK registered_devices ON DELETE CASCADE`, `user_id uuid NOT NULL FK auth.users ON DELETE CASCADE`, `session_id uuid NOT NULL`, `created_at timestamptz NOT NULL DEFAULT now()`, `revoked_at timestamptz`. Indeks `(device_id, revoked_at)` dan `UNIQUE (session_id)`. Nol grant klien, RLS aktif.

## 2. Pendaftaran perangkat (Owner saja)

RPC `public.register_device(p_name text, p_token_hash text)` → `jsonb {device_id, name}`.

| Langkah | Aturan |
|---|---|
| Aktor | `auth.uid()` wajib; `private_store_role_of(current_store_id(), uid) = 'owner'` |
| Bukti sandi | `request.jwt.claims.amr` memuat `method=password` dengan `timestamp >= now() - 5 menit` |
| Nama | 1–60 karakter; unik per toko di antara perangkat aktif; `23505` bila bentrok |
| Token | dibuat di Flutter; RPC menerima dan menyimpan hash |
| Rate | 10 aksi daftar/cabut per toko per jam; SQLSTATE `53400`, `DETAIL` berisi detik tunggu |

Klien: minta kata sandi → `signInWithPassword` → panggil RPC. GoTrue menerbitkan sesi sandi baru untuk identitas Owner yang sama.

Alternatif yang dibandingkan:

| Opsi | Biaya | Risiko | Putusan |
|---|---|---|---|
| Klaim `amr` password ≤ 5 menit | 1 request Auth per aksi | Tidak ada sandi di Edge/DB | **Dipilih** |
| Kata sandi di body, verifikasi bcrypt | Sandi melewati Edge dan DB; butuh rate limit sendiri | Permukaan rahasia bertambah | Ditolak |
| Nonce/re-auth GoTrue | 2+ request Auth, kuota 25/5 menit | Memakan anggaran login | Ditolak |

`public.revoke_device(p_device_id uuid)` → `jsonb {ok}`. Aturan sama (Owner + klaim `amr` 5 menit). Efek: `revoked_at=now()`, `revoked_by=uid`; semua baris `registered_device_sessions` perangkat ditandai dan `auth.sessions` terkait dihapus (butir 6).

Daftar: `public.list_devices()` → `[{id, name, created_at, last_used_at}]` untuk perangkat aktif; tanpa token. Owner saja.

## 3. Fungsi login publik

Edge Function `device-login` (deploy `--no-verify-jwt`), handler murni + `index.ts` tipis + pembungkus `_shared`.

Masukan: `{device_token, employee_id, pin}`.
Keluaran sukses: `{token_hash, store_id, must_change_pin}`. Fungsi tidak membuat sesi; klien menukar `token_hash` di perangkatnya sendiri.
Keluaran gagal: `401 {error:"Permintaan masuk ditolak"}` untuk semua sebab; `429 {error:..., retry_after}` untuk batas laju.

Urutan pemeriksaan:

1. Validasi bentuk (token ≥ 32 karakter, employee_id uuid, pin 6 digit). Gagal → `401` seragam.
2. Cari perangkat lewat `token_hash`; tolak bila tidak ada atau sudah dicabut.
3. Batas laju: 25 per 5 menit dan 300 per jam per toko/IP; 25 per 5 menit per perangkat. Kelebihan → `429` + `retry_after`.
4. Kunci massal: 10 akun berbeda atau 15 kegagalan dalam bucket 15 menit → blokir perangkat 15 menit sejak ambang tercapai.
5. Akun Auth dan PIN harus ada. Toko aktif; Owner atau anggota aktif; karyawan tertaut tidak boleh nonaktif.
6. `private_check_pin('account', user_id, pin)` memakai `FOR UPDATE`. Lima PIN salah mengunci akun 15 menit; PIN benar mereset hitungan.
7. Selaraskan toko (butir 3a) sebelum `generateLink({type:'magiclink'})`. Jangan terbitkan tautan bila RPC batas laju atau penyelarasan gagal. `last_used_at` diisi saat bind.

Batas laju tiga lapis:

- Per akun: `user_pins.failed_count` / `locked_until` (PK-06a, sudah atomik). Tidak ada tabel baru.
- Per perangkat: `security_rate_limits(kind='device', key=device_id, window_start, count)`.
- Per toko dan per IP: `security_rate_limits(kind='store'|'ip', key=..., window_start, count)`; IP di-hash, bukan disimpan mentah. 25/5 menit dan 300/jam dihitung dari dua jendela (`5 minutes`, `1 hour`).

PK `security_rate_limits`: `(kind, key, window_seconds, window_start)`. Durasi memisahkan bucket 5 menit dan satu jam yang punya timestamp awal sama. RPC batas laju membersihkan baris lama (>2 jam) untuk `kind/key` yang sama. Tanpa `pg_cron`.

**IP klien.** Ambil entri pertama `x-forwarded-for`; bila kosong, gunakan `cf-connecting-ip`. Jika keduanya kosong, hanya batas toko dan perangkat yang dipakai. Hash: SHA-256 atas `store_id || '|' || ip`, 32 heksadesimal pertama. IP mentah tidak disimpan. Kepercayaan header bergantung gateway; lapisan IP adalah tambahan. Bucket lokal memakai jendela tetap; pengukuran keterkaitan dengan kuota GoTrue masih Fase B.

**3a. Toko aktif.** Bila `profiles.store_id = device.store_id`, lanjut. Bila berbeda tetapi pengguna anggota aktif toko perangkat (multi-cabang), fungsi memindahkan `profiles.store_id` ke toko perangkat sebelum `generateLink`, sehingga izin sesi dihitung pada toko tempat ia masuk. Bila pengguna bukan anggota toko perangkat, `401` seragam. Kasir tetap satu cabang aktif (batas PK-06b); Manajer/Owner multi-cabang berpindah sesuai perangkat yang dipakai. Uji: (a) anggota satu toko cocok → lolos; (b) multi-cabang `profiles.store_id` lain → `profiles.store_id` berubah ke toko perangkat; (c) bukan anggota → `401`; (d) perpindahan gagal di tengah jalan → tidak ada sesi diterbitkan.

**3b. Risiko orang dalam.** Karyawan yang memegang token perangkat dapat memicu 15 kegagalan dan memblokir login semua orang di perangkat itu selama 15 menit. Ini diterima sebagai risiko yang dibatasi, dengan jalan keluar: RPC `unlock_device(p_device_id)` khusus Owner dengan klaim `amr` password ≤ 5 menit, yang mengosongkan hitungan perangkat dan kunci massal (bukan hitungan PIN akun). Tanpa RPC ini, gangguan hanya bisa ditunggu 15 menit.

Anti-enumerasi: penolakan kredensial berbagi status/body `401` sebelum ambang blokir. Untuk token perangkat sah, akun tidak layak atau terkunci menjalankan bcrypt dummy. Ini bukan jaminan durasi identik; PGlite memakai shim `crypt`, sehingga waktu bcrypt nyata perlu diukur di Fase B.

## 4. Daftar nama

Edge Function `device-employees` (tanpa JWT). Masukan `{device_token}`; keluaran `{employees: [{employee_id, name, locked}]}`. `employee_id` di sini adalah ID akun Auth untuk login, bukan ID baris absensi.

- `locked` hanya boolean kasar; tanpa reason, tanpa `locked_until` presisi, tanpa email, tanpa peran.
- Muncul bila: perangkat aktif; akun anggota toko perangkat dan aktif; punya baris `user_pins`; `employees.is_active` bila baris karyawan ada. Akun email Owner/Manajer muncul lewat `store_members`.
- Tanpa `auth.users` scan. Satu query join `registered_devices` → `store_members`/`employees` → `profiles` → `user_pins`.
- Token tidak valid atau dicabut → `401` seragam, daftar kosong tidak dibedakan dari "tidak berhak".

## 5. Sesi

- Edge Function memanggil `admin.generateLink({type:'magiclink', email})` dan mengembalikan `properties.hashed_token` sebagai `token_hash`. Tanpa surel terkirim (spike PK-06s kriteria 8).
- Klien memanggil `supabase.auth.verifyOtp({type:'magiclink', tokenHash})`. **`verifyOtp` dijalankan di klien, bukan di fungsi.** Dasar: batas Auth diukur per IP pemanggil (spike PK-06s: 30 verifikasi/5 menit per IP). Bila fungsi yang memanggil, Auth melihat IP keluar Edge Function sehingga seluruh toko berbagi satu bucket fungsi, dan IP toko tidak lagi menjadi dimensi pembatas. Dengan klien memanggil, kuota tetap per IP toko sesuai anggaran 25/5 menit dan 300/jam.
- Setelah sesi terbentuk, klien memanggil RPC terautentikasi `public.bind_device_session(p_token_hash text)`. RPC membaca `session_id` dari JWT dan mencatat ikatan setelah mencocokkan hash perangkat dan toko aktif. Router Flutter menunggu RPC itu selesai sebelum membuka rute privat.
- Satu sesi per perangkat: `bind_device_session` menandai `revoked_at` untuk baris lain perangkat itu dan menghapus `auth.sessions` lamanya. Klien juga `signOut()` lokal sebelum pindah pengguna.
- Keluar: klien `signOut()`; perangkat tetap terdaftar; router ke daftar nama.
- `must_change_pin` = `user_pins.must_change`; klien menggerbang ke `/change-pin`.
- Bila bind gagal, klien keluar dari sesi baru; token dibuang bila RPC menyatakan token perangkat tidak valid. `401` pada `device-login` juga bisa berarti PIN salah dan tidak menghapus token.

## 6. Pencurian / pencabutan perangkat (KEPUTUSAN PO)

Fakta: sesi karyawan adalah sesi Auth biasa, tidak terikat perangkat. Pencabutan perangkat menghentikan login baru, tetapi pemegang sesi aktif masih memakai refresh token dan JWT hingga kedaluwarsa (± 1 jam dengan `expires_in=3600`).

| Opsi | Dampak | Biaya | Uji hosted |
|---|---|---|---|
| (i) catat `session_id`, hapus `auth.sessions` saat cabut | Refresh mati seketika; JWT sisa tetap berlaku sampai `exp` | 1 tabel + 1 RPC; hapus baris `auth.sessions` butuh hak `postgres`/service_role, belum terbukti di hosted | Cabut → refresh lama 400/401; JWT lama masih lolos sampai `exp`; `registered_device_sessions.revoked_at` terisi |
| (ii) JWT 900 detik (dashboard PO) | Sisa JWT turun dari 3600 ke 900 detik | Refresh lebih sering; endpoint refresh terpisah dari anggaran `verifyOtp` | Ukur `expires_in`, refresh, dan 401 setelah `exp` |
| (iii) RPC sensitif cek `session_id` aktif | JWT curian mati pada panggilan sensitif pertama | 1 lookup terindeks per RPC; perlu daftar RPC | Panggil void/tutup kasir/pengeluaran dengan JWT lama setelah cabut → `42501` |
| (iv) terima risiko sisa | Sisa ≤ 1 jam untuk semua aksi | Nol | Tidak ada |

**Rekomendasi:** (i) wajib, (iii) pada RPC bernilai tinggi, (ii) 900 detik, (iv) dicatat untuk pembacaan.

**Kontrak `private_assert_session_active()`.** Ambil `session_id` dari `request.jwt.claims`. Bila klaim tidak ada atau sesi **tidak tercatat** di `registered_device_sessions`, lolos (sesi email lama, sesi alat lain, service_role). Bila sesi tercatat dan `revoked_at` terisi, tolak `42501`. Bila sesi tercatat dan aktif, lolos. Jadi aturan ini hanya mencabut sesi yang lahir dari perangkat dan sudah dicabut eksplisit.

Penegakan tulis: trigger `BEFORE INSERT OR UPDATE` pada `transactions`, `cash_shifts`, `daily_expenses`, `stock_movements`, `store_members`, `employees`, `stores` dan `user_pins`. RPC `register_device`, `revoke_device`, `unlock_device`, dan `bind_device_session` memanggil helper secara langsung. Ini tidak mengklaim semua RPC ditolak sebelum memasuki tubuh fungsi, terutama replay baca-tanpa-tulis. Pembacaan laporan tidak berubah.

Pencabutan menggunakan `DELETE FROM auth.sessions`; fixture PGlite membuktikan penghapusan baris tiruan, bukan hak atau efek GoTrue hosted. Fallback `admin.signOut(jwt)` belum diimplementasikan: daftar sesi hanya menyimpan `session_id`, bukan JWT pengguna. Bila SQL ditolak di hosted, jangan lanjut rollout sampai fallback atau pilihan (iii)+(ii) disetujui PO.

Batas pengikatan sesi: kontrak PO meloloskan sesi yang tidak tercatat. Penjagaan router tidak menggantikan pengikatan yang ditegakkan server. Sesi GoTrue sudah terbit sebelum RPC bind; ketergantungan pada klien untuk menyelesaikan pengikatan perlu keputusan PO sebelum rollout.

**OPS-ROLLOUT.T1:** JWT 900 detik adalah pengaturan Auth per project (Dashboard → Auth → JWT expiry). Catat sebagai butir wajib rollout; bukan migration.

## 7. Kunci otomatis dan buka kunci

- Kolom `stores.auto_lock_minutes smallint NOT NULL DEFAULT 5 CHECK (auto_lock_minutes IN (0,1,2,5,10,15))`; `0` = mati.
- Baca/tulis lewat `StoreService`; RLS `stores` memakai `store.settings`. Trigger `log_store_auto_lock_change` mencatat perubahan kolom ini.
- Klien: timer diam dari `Listener` pointer/key, nilai dari pengaturan toko; dijalankan ulang pada setiap interaksi.
- Jeda: offline (`connectivity_plus`) → timer berhenti; app lifecycle bukan `resumed` → timer berhenti dan dihitung dari saat kembali.
- Gembok manual di AppBar POS; nonaktif saat offline.
- Overlay kunci menutupi navigator, termasuk rute di luar shell, tanpa membuang layar atau keranjang. Isi: nama pengguna aktif, PIN pad, "Ganti pengguna".
- Buka kunci pengguna sama: `verify_my_pin(p_pin)` (`p_purpose NULL`): hitungan salah bersama `user_pins`, tanpa bukti dan tanpa kuota `verifyOtp`. Setelah 5 salah: tampil "Terkunci 15 menit" + sisa waktu; tombol kirim nonaktif.
- "Ganti pengguna" butuh online: `signOut()` → `/device-login`.

## 8. Penyimpanan aman (KEPUTUSAN PO)

Tambah `flutter_secure_storage` (versi stabil saat implementasi, dikunci di `pubspec.yaml`).

- Android: pengaturan bawaan `flutter_secure_storage` 11 (AES-GCM; kunci dibungkus lewat Android Keystore).
- iOS: Keychain, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (tidak ikut backup, tidak pindah perangkat).
- Hapus aplikasi: Android menghapus Keystore + preferensi; iOS Keychain dapat bertahan. Mitigasi: penanda `installed` di `shared_preferences`; bila penanda tidak ada saat start, hapus kunci perangkat dari secure storage sebelum membaca.
- Kunci yang disimpan: `device_token` saja. Tidak ada PIN, kata sandi, atau refresh token di secure storage (sesi Auth ditangani `supabase_flutter`).
- Alternatif: `shared_preferences` (ditolak, teks biasa), penyimpanan kustom berbasis Keystore/Keychain (ditolak, menambah kode untuk hal yang sudah ada).

## 9. Router dan alur

| Kondisi | Tujuan |
|---|---|
| Belum ada token perangkat | `/login` (email + sandi Owner) |
| Token ada, tanpa sesi | `/device-login` (daftar nama + PIN) |
| Sesi aktif, `must_change_pin` | `/change-pin` (menggerbang semua rute) |
| Sesi aktif, belum punya PIN | `/set-pin` (yang ada) |
| Sesi aktif, lainnya | aplikasi |

`AppAccessState` bertambah `needsDeviceLogin` dan `needsPinChange`. `redirectForAccess` diperluas; `/change-pin` diperlakukan seperti `/set-pin`.

Layar `/device-login` memuat tautan **"Masuk dengan email"** ke `/login` untuk Owner atau pemulihan, dan tautan kembali ke daftar nama setelah sesi baru berakhir. `/login` tetap menyediakan jalan ke `/device-login` bila perangkat sudah terdaftar (tautan "Masuk dengan nama").

Alur pertama: Owner `/login` → onboarding selesai → Pengaturan → Perangkat → daftar (sandi) → keluar → `/device-login` → nama + PIN.

Pemulihan:

- Perangkat dicabut saat sesi aktif: tulis terjaga mengembalikan `42501`. Bila ini terjadi saat buka kunci, klien menghapus token dan keluar. Penanganan global `42501` di seluruh layar belum ada; setelah logout/refresh Auth gagal, daftar nama `401` juga membuang token.
- Token rusak/tidak dikenal: `401` dari `device-employees` atau `bind_device_session` → hapus token, `/login`.
- Perangkat dicabut saat tidak ada sesi: token dihapus saat kegagalan pertama; `/login`; Owner mendaftarkan ulang perangkat.
- Offline: sesi tetap; timer kunci berhenti; ganti pengguna, pendaftaran perangkat, dan buka kunci lintas pengguna nonaktif dengan pesan.
- Owner lupa PIN: `/login` sandi → `recover_my_pin` (klaim `amr` ≤ 15 menit, sudah ada) → `/set-pin` atau `/change-pin`.

## 10. Jalur lama (KEPUTUSAN PO)

| Objek | Nasib | Dampak build lama |
|---|---|---|
| Rute `/access` | **Dipertahankan** di `app_router.dart` dan `route_access_policy.dart` | Tidak ada |
| Menu "Akun Email" | Disembunyikan bila toko tidak punya anggota email non-Owner; tampil bila ada | Tidak ada; hanya visibilitas menu |
| `ManageAccessScreen` | Dipertahankan | Tidak ada |
| Rute `/absensi/karyawan` | Dipensiunkan; redirect ke `/settings/karyawan` | Tidak ada; rute hanya di klien |
| `ManageEmployeesScreen` | Dipensiunkan | Tidak ada |
| `upsert_store_member` | Dipertahankan; pesan S-13 tetap | Build lama tetap menambah anggota email |
| `deactivate_store_member` | Dipertahankan | Build lama tetap menonaktifkan anggota email |
| Test PK-04b | Perbarui hanya untuk `/absensi/karyawan` dan visibilitas menu | Tidak ada |

Dasar mempertahankan `/access`: `update_employee_access` menolak akun email, `upsert_store_member` butuh email, dan `list_team_members` tidak mengembalikan email. Tanpa `/access`, peran akun email tidak dapat diubah dari aplikasi. Penanda yang dipakai: `is_internal` dari `list_team_members`.

**Temuan untuk paket lain:** RPC ubah peran berdasarkan `user_id` untuk akun email (tanpa email dan tanpa `is_internal`) diperlukan sebelum `/access` dapat dipensiunkan penuh. Belum dikerjakan di PK-06c.

`S-13` ditutup sebagai "pesan seragam dipertahankan; jalur email dipertahankan sampai RPC pengganti ada", bukan dihapus.

Akun email yang ada: `store_members` tetap; tidak ada migration yang menghapus atau menonaktifkan.

## 11. Absensi (D-05)

- `/absensi` memakai sesi pengguna aktif; tidak ada lagi pemilihan "siapa Anda" tanpa sesi.
- Daftar dari `list_employees_for_attendance` (sudah ada; izin `attendance.view` atau `attendance.clock`).
- Aksi clock in/out: `employee_clock_in/out(employee_id, pin)`; server memverifikasi PIN karyawan yang dipilih (akun atau legacy) dan izin `attendance.clock` milik pemanggil. Klien tidak membandingkan PIN.
- Manajer yang mencatatkan orang lain memakai PIN orang itu; tidak ada PIN manajer untuk mewakili.

## 12. Pembersihan

| Data | Mekanisme |
|---|---|
| `pin_proofs` kedaluwarsa | Hapus oportunistik di `private_consume_pin_proof` dan `verify_my_pin` (`expires_at < now() - 1 hour`), dibatasi 200 baris |
| `security_rate_limits` | Hapus oportunistik pada setiap tulis untuk `kind/key` yang sama (> 2 jam) |
| `registered_device_sessions` | Pertahankan penanda pencabutan; pembersihan manual menghapus penanda yang berusia lebih dari 30 hari |
| Pembersihan menyeluruh | `public.cleanup_security_records()` (SECURITY DEFINER, hanya service_role), dijalankan manual dengan persetujuan |

Tanpa `pg_cron`.

## 13. Rencana test

Merah dulu tiap lapis; angka perkiraan.

**Target rancangan PGlite: 34 tes baru** (`phase2_16_registered_devices.test.mjs`)

- Tabel, RLS, nol grant `anon`/`authenticated` (5).
- `register_device`/`revoke_device`/`list_devices`: Owner lolos, non-Owner `42501`, AMR tidak sah `42501`, nama ganda `23505`, batas admin `53400` (10).
- Hitungan batas laju atomik: dua pemanggil paralel menghasilkan satu kenaikan (4).
- `bind_device_session`: token valid + sesi tercatat; token salah `42501`; sesi perangkat lain dicabut; sesi tidak tercatat tetap lolos `assert_session_active` (5).
- `private_assert_session_active`: sesi tidak tercatat lolos; sesi tercatat aktif lolos; sesi tercatat dicabut `42501`; tanpa klaim sesi lolos (4).
- `unlock_device`: Owner + `amr` lolos dan mengosongkan hitungan perangkat; non-Owner `42501` (2).
- Kolom `auto_lock_minutes`: default 5, nilai di luar daftar `23514`, UPDATE oleh non-`store.settings` ditolak, trigger log mencatat (4).

**Target rancangan Node: 18 tes** (`supabase/functions/tests/device_login.test.mjs`)

Sukses mengembalikan `token_hash` + `store_id` dan tidak membuat sesi; token tidak valid; token dicabut; karyawan nonaktif; bukan anggota; PIN salah; akun terkunci; `429` per toko; `429` per perangkat; `429` per IP; header IP tidak ada → lapisan IP dilewati; kunci massal; body/status seragam untuk lima sebab; daftar nama tanpa email; daftar menandai `locked`; daftar tanpa token `401`; token mentah tidak pernah ada di log/payload; toko aktif diselaraskan untuk multi-cabang.

**Target rancangan Flutter: 39 tes**

Router: enam keadaan termasuk `needsPinChange` (9). Layar nama + PIN: muat, kosong, galat, terkunci, kirim, tautan "Masuk dengan email" (7). `/change-pin` menggerbang (3). Pengaturan Perangkat: daftar, daftar baru (sandi), cabut, `last_used_at`, non-Owner (6). Kunci otomatis dengan waktu palsu: 1/5/15 menit, mati, reset oleh interaksi (7). Offline + lifecycle (4). Absensi memakai sesi aktif (3).

**Hosted, 24 skenario** sesuai daftar Fase B butir smoke plus: hapus `auth.sessions` lewat SQL berhasil (atau fallback terbukti), `assert_session_active` menolak JWT sesi tercatat yang dicabut dan meloloskan sesi email lama, serta anggaran Auth diukur dari IP klien pada jalur `verifyOtp` klien.

**Hasil lokal:** PGlite 441/441 (25 baru), Edge 51/51 (19 baru), Flutter 890/890, `flutter analyze` bersih, dan `deno check` lulus untuk enam entrypoint Edge. Widget test mencakup daftar nama, penolakan PIN, daftar/cabut perangkat, opsi waktu diam, hak Owner, dan offline. Tes router mencakup gerbang ganti PIN dan jalur email; tes secure storage memakai pengganti plugin. Smoke Auth, klik manual perangkat nyata, Keychain/Keystore, dan pengukuran durasi bcrypt belum dilakukan.

## 14. Dependensi, berkas, risiko

Dependensi baru: `flutter_secure_storage` (produksi). Tidak ada dependensi Python/Node baru.

Berkas baru:

- `supabase/migrations/20261120000000_phase2_16_registered_devices.sql`
- `supabase/tests/phase2_16_registered_devices.test.mjs`
- `supabase/functions/device-login/{index.ts,handler.ts}`
- `supabase/functions/device-employees/{index.ts,handler.ts}`
- `supabase/functions/tests/device_login.test.mjs`
- `lib/features/devices/{screens,providers,services}` + `lib/features/auth/screens/device_login_screen.dart`
- `lib/features/lock/*`, `lib/features/pin/screens/change_pin_screen.dart`

Berkas diubah: `supabase/functions/_shared/*` (hash token, rate-limit mapping, tipe deps), `lib/config/app_router.dart`, `lib/config/app_access.dart`, `lib/config/app_navigation.dart`, `lib/config/route_access_policy.dart`, `lib/services/store_service.dart` (kolom baru), `lib/screens/pos/pos_screen.dart` (gembok), `lib/features/attendance/screens/attendance_screen.dart`, `pubspec.yaml`, test PK-04b terkait rute, dokumen.

Risiko regresi:

| Area | Risiko | Mitigasi |
|---|---|---|
| Login email lama | `AppAccessState` baru salah urutan | Test router enam keadaan + akun email tanpa perangkat |
| Onboarding | `needsDeviceLogin` muncul sebelum onboarding selesai | Urutan: onboarding dulu, perangkat setelah `ready` |
| PK-06b `/access` | Menu "Akun Email" hilang padahal ada anggota email non-Owner | Visibilitas dari `is_internal`; test dengan/tanpa anggota email |
| PK-06b tim/karyawan | Rute `/absensi/karyawan` dipensiunkan | Redirect + test navigasi |
| Shift/POS | overlay kunci menutupi gate buka shift | Overlay di atas shell, state tidak di-reset |
| Build lama | RPC lama tetap; tidak ada pemutusan | Tanpa stub pada paket ini |
| Kuota Auth | `verifyOtp` dari IP klien | Anggaran 25/5 menit, 300/jam, 429 terukur |

Keterbatasan:

- PGlite satu koneksi: atomisitas dua pemanggil paralel hanya bisa dibuktikan di hosted.
- Hapus `auth.sessions` dari SQL belum diuji di hosted; fallback masih terbuka.
- `amr` bergantung pada jam GoTrue; umur di luar -5 hingga 305 detik ditolak.
- `flutter_secure_storage` iOS: perilaku Keychain setelah hapus aplikasi bergantung OS; mitigasi penanda `installed` belum diuji perangkat.
- Android mengecualikan data secure storage dan wrapped key dari backup/transfer. Target Runner iOS memiliki entitlement Keychain; signing perangkat belum diverifikasi.
- Header IP dapat dipalsukan; lapisan IP adalah pertahanan tambahan.
- Tanpa uji perangkat nyata, tanpa UAT.

## 15. Temuan di luar lingkup

- `reset_user_pin` memakai `attendance.manage`, bukan `staff.manage` (warisan PK-06a).
- Bukti PIN belum diwajibkan pada semua RPC sensitif; butir 6 menambah cek sesi, bukan bukti PIN.
- `upsert_store_member` masih memakai `staff.manage`; jalur email dipertahankan.
- RPC ubah peran berdasarkan `user_id` untuk akun email belum ada; prasyarat pensiun penuh `/access`.
- Onboarding/wizard (PK-05), offline penuh/verifikasi PIN lokal (PK-09), foto absensi: di luar lingkup.
- `docs/SESSION_MEMORY.md` belum diperbarui; tidak termasuk paket ini.

---

**Status:** Fase A lokal. Hosted tidak disentuh. Fase B tetap diblokir sampai persetujuan tertulis PO.
