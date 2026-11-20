# PK-06c: Perangkat Terdaftar, Masuk Nama + PIN, Kunci Otomatis

**Fase:** A0 disetujui PO. Fase A selesai lokal; Fase B disetujui dan selesai pada `Etoong Dev` (push, deploy, smoke tulis 9/9).
**Bergantung pada:** PK-06a, PK-06b, PK-06s (GO bersyarat).
**Menutup:** A-03, D-13, D-17, sisa S-13, sisa D-05.
**Batas klaim:** bukti lokal dan bukti smoke hosted dipisahkan di [dokumen review](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md).

## Keputusan PO (disetujui)

| Butir | Keputusan | Catatan |
|---|---|---|
| 2 | Klaim `amr` password ≤ 5 menit, toleransi skew umur ≥ -5 detik | Bukan kata sandi di body |
| 6 | Ikat sesi di server; hapus `auth.sessions`; jaga penulisan; JWT 900 detik | Cabut perangkat meski penghapusan sesi Auth gagal; tolak sesi internal tak tercatat (kecuali AMR sandi) dan semua sesi tercatat yang dicabut; 900 detik = OPS-ROLLOUT.T1 |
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

`public.revoke_device(p_device_id uuid)` → `jsonb {ok, sessions_deleted}`. Aturan sama (Owner + klaim `amr` 5 menit). Perangkat dan sesi terdaftarnya ditandai dicabut walaupun penghapusan baris Auth gagal (butir 6).

Daftar: `public.list_devices()` → `[{id, name, created_at, last_used_at}]` untuk perangkat aktif; tanpa token. Owner saja.

## 3. Fungsi login publik

Edge Function `device-login` (deploy `--no-verify-jwt`), handler murni + `index.ts` tipis + pembungkus `_shared`.

Masukan: `{device_token, employee_id, pin}`.
Keluaran sukses: `{access_token, refresh_token, expires_at, store_id, must_change_pin}`. `expires_at` memakai epoch detik.
Keluaran gagal: `401 {error:"Permintaan masuk ditolak"}` untuk penolakan kredensial; `429 {error, retry_after}` untuk batas laju; `500` generik untuk galat internal tanpa kredensial sesi.

Urutan pemeriksaan:

1. Validasi bentuk (token ≥ 32 karakter, employee_id uuid, pin 6 digit). Gagal → `401` seragam.
2. Cari perangkat lewat `token_hash`; tolak bila tidak ada atau sudah dicabut.
3. Batas laju: 25 per 5 menit dan 300 per jam per toko/IP; 25 per 5 menit per perangkat. Kelebihan → `429` + `retry_after`.
4. Kunci massal: 10 akun berbeda atau 15 kegagalan dalam bucket 15 menit → blokir perangkat 15 menit sejak ambang tercapai.
5. Akun Auth dan PIN harus ada. Toko aktif; Owner atau anggota aktif; karyawan tertaut tidak boleh nonaktif.
6. `private_check_pin('account', user_id, pin)` memakai `FOR UPDATE`. Lima PIN salah mengunci akun 15 menit; PIN benar mereset hitungan.
7. Selaraskan toko (butir 3a) sebelum `generateLink({type:'magiclink'})`. Bila batas laju atau penyelarasan gagal, jangan buat tautan. Tukar hash di server, lalu isi `last_used_at` bersama pencatatan sesi (butir 5).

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

1. Edge Function memanggil `admin.generateLink({type:'magiclink', email})` tanpa mengirim surel. Klien anon internal, tanpa persist/auto-refresh, memanggil `verifyOtp` dengan `properties.hashed_token`. Hash dan detail Auth tidak dikembalikan ke Flutter.
2. Fungsi mengambil `session_id` dari access token yang diterima langsung dari GoTrue. RPC `private_device_bind_session(device_id, user_id, session_id)` hanya dapat dipanggil `service_role`. RPC mengunci baris perangkat (`FOR UPDATE`, juga menserialisasi dengan `revoke_device`), memeriksa perangkat dan keanggotaan, mencatat sesi baru, mencabut catatan sesi lama sekaligus menghapus baris Auth lama, dan memperbarui `last_used_at` dalam satu transaksi.
3. Fungsi mengembalikan sesi hanya setelah RPC berhasil mencatatnya. Bila hanya penghapusan baris Auth lama yang ditolak, RPC tetap sukses, catatan sesi lama dicabut, dan respons memuat `sessions_deleted: false`; fungsi mencatatnya sebagai peristiwa internal tanpa rahasia dan tidak meneruskannya ke Flutter. Bila pencatatan sesi baru sendiri gagal, RPC galat dan respons `500` tidak memuat token. Penerbitan GoTrue berada di luar transaksi SQL: sesi yang sudah diterbitkan tetapi gagal dicatat tidak dikirim ke klien.
4. Flutter memakai `auth.setSession(refreshToken)` tanpa `verifyOtp` atau RPC ikat dari klien. Router tetap membaca status PIN dari server untuk menggerbang `/change-pin`. Keluar atau ganti pengguna tetap kembali ke daftar nama; token perangkat tidak dibuang. `401` login saja tidak menghapus token perangkat karena juga dipakai untuk PIN salah.

**Kuota Auth.** Setiap pelanggan memakai project Supabase sendiri. Bucket Auth dinilai di dalam project; bila Auth membedakan IP, jalur server berarti bucket untuk IP keluar fungsi di project itu, bukan bucket bersama lintas pelanggan. Bila beberapa toko atau cabang memakai project yang sama, mereka bisa berbagi kuota Auth. Anggaran aplikasi tetap 25/5 menit per toko/perangkat/IP (IP bila tersedia) dan 300/jam per toko/IP. `429` dari `generateLink` atau `verifyOtp` diteruskan sebagai `429` generik dengan `retry_after: 300` (nilai konservatif aplikasi, bukan pengukuran GoTrue). `setSession` juga melakukan refresh, dengan kuota Auth terpisah.

## 6. Pencurian / pencabutan perangkat (KEPUTUSAN PO)

Pencabutan perangkat menghentikan login baru. `revoke_device` juga menandai semua sesi aktifnya dicabut dan mencoba menghapus masing-masing baris dari `auth.sessions`. Galat `DELETE` diisolasi per sesi sehingga tidak membatalkan penandaan. Jika ada galat, `ok: true, sessions_deleted: false` dan layar Perangkat memperingatkan Owner. Tidak ada perubahan DDL/grant pada skema `auth`.

**Kontrak `private_assert_session_active()`.** Cek `session_id` di klaim JWT. Catatan yang dicabut selalu ditolak dengan `42501`, termasuk jika ada AMR `password`. Catatan aktif lolos. Bila tidak ada catatan (termasuk bila `session_id` tidak ada), email dengan akhiran `@etoong.internal` ditolak `42501` kecuali ada AMR `password`. Akun email biasa tanpa catatan dan panggilan tanpa identitas pengguna tetap lolos. Pengecualian AMR ini tidak menggantikan pemeriksaan umur sandi pada RPC admin perangkat.

Penegakan tulis: trigger `BEFORE INSERT OR UPDATE` pada `transactions`, `cash_shifts`, `daily_expenses`, `stock_movements`, `store_members`, `employees`, `stores`, dan `user_pins`. RPC `register_device`, `revoke_device`, dan `unlock_device` memanggil helper langsung. Ini bukan penjagaan seluruh RPC, DELETE, replay baca-tanpa-tulis, atau pembacaan laporan.

**Risiko sisa.** Jika penghapusan Auth berhasil, JWT yang sudah terbit masih bisa dipakai di jalur tak terjaga sampai `exp`. Jika gagal, JWT lama juga bisa berlaku sampai `exp`, dan refresh yang masih diterima bisa memperpanjang akses di jalur tak terjaga. Tidak ada fallback `admin.signOut(jwt)` pada pencabutan atau ganti pengguna: server menyimpan `session_id`, bukan JWT. Ganti pengguna tetap berhasil meski penghapusan baris Auth lama ditolak, tetapi baris lama bisa bertahan sampai GoTrue menolak refresh. PGlite membuktikan transaksi database aplikasi dan penolakan hak, bukan izin hosted atau penolakan refresh GoTrue. Buktikan keduanya sebelum rollout.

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
- Token rusak/tidak dikenal: `401` dari `device-employees` → hapus token, `/login`.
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

Merah dulu tiap lapis. Angka aktual dicatat di dokumen review.

**PGlite** (`phase2_16_registered_devices.test.mjs`)

- Tabel, RLS, nol grant `anon`/`authenticated` (5).
- `register_device`/`revoke_device`/`list_devices`: Owner lolos, non-Owner `42501`, AMR tidak sah `42501`, nama ganda `23505`, batas admin `53400` (10).
- Hitungan batas laju atomik: dua pemanggil paralel menghasilkan satu kenaikan (4).
- Pencatatan sesi: tepat satu catatan per login; ganti pengguna mencabut sesi lama; penolakan hapus Auth tidak membatalkan login, menandai sesi lama dicabut, dan menyisakan tepat satu catatan aktif; grant khusus `service_role`; RPC ikat klien tidak ada.
- Penjagaan tulis: sesi internal tanpa catatan `42501`; sesi tercatat aktif, AMR sandi tanpa catatan dan akun email tanpa catatan lolos; sesi tercatat yang dicabut selalu `42501`.
- Pencabutan perangkat: simulasikan penolakan hak `DELETE` dan verifikasi penandaan perangkat/sesi tetap tersimpan dengan `sessions_deleted: false`.
- Sesi lama yang dicabut ditolak `42501` pada penulisan terjaga walau baris `auth.sessions`-nya masih ada.
- `unlock_device`: Owner + `amr` lolos dan mengosongkan hitungan perangkat; non-Owner `42501` (2).
- Kolom `auto_lock_minutes`: default 5, nilai di luar daftar `23514`, UPDATE oleh non-`store.settings` ditolak, trigger log mencatat (4).

**Edge Function** (`supabase/functions/tests/device_login.test.mjs`)

Sukses mengembalikan lima field sesi setelah `verifyOtp` dan pencatatan, tanpa `token_hash`. Galat Auth/pencatatan dan JWT tanpa `session_id` tidak mengembalikan token. Auth `429` dipetakan ke `429` generik. Tes lama tetap memeriksa penolakan seragam, bcrypt dummy pada jalur yang memerlukannya, batas toko/perangkat/IP, kunci massal, roster tanpa email, dan penyelarasan toko.

**Flutter**

Router: gerbang PIN awal dan jalur email. Layar nama + PIN: muat, kosong, galat, terkunci, kirim, tautan "Masuk dengan email". Tes service memastikan refresh token dipakai lewat `setSession` tanpa RPC untuk mengikat sesi. Layar Perangkat: daftar, daftar baru dengan sandi, cabut, peringatan kegagalan penghapusan Auth, `last_used_at`, non-Owner. Kunci otomatis, offline, lifecycle, dan absensi memakai sesi aktif.

**Hosted:** sudah dijalankan pada `Etoong Dev` (Fase B, disetujui PO). Hasil **9/9 lulus**; bukti per butir, angka batas laju, dan ambang GoTrue ada di [dokumen review](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md#fase-b-push-hosted-deploy-fungsi-dan-smoke-tulis). Yang terbukti hosted: hak SQL nyata (baris `auth.sessions` benar-benar terhapus dan refresh lama ditolak GoTrue), penjagaan JWT internal/dicabut, batas aplikasi 429 pada login ke-26, dan ambang GoTrue 429 pada verifikasi ke-31 diukur terpisah lewat `/auth/v1/verify` langsung.

**Bukti lokal:** perintah dan keluaran gate dicatat di [dokumen review](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md). Belum dilakukan: `OPS-ROLLOUT.T1` (JWT 900 detik), klik manual perangkat nyata, Keychain/Keystore, pengukuran durasi bcrypt, dan UAT. Jalur `sessions_deleted: false` hanya terbukti di fixture PGlite karena `postgres` punya hak `DELETE` di hosted.

## 14. Dependensi, berkas, risiko

Dependensi baru: `flutter_secure_storage` (produksi). Tidak ada dependensi Python/Node baru.

Berkas baru:

- `supabase/migrations/20261120000000_phase2_16_registered_devices.sql`
- `supabase/tests/phase2_16_registered_devices.test.mjs`
- `supabase/functions/device-login/{index.ts,handler.ts}`
- `supabase/functions/device-employees/{index.ts,handler.ts}`
- `supabase/functions/tests/device_login.test.mjs`
- `lib/features/devices/{screens,providers,services}`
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
| Kuota Auth | IP keluar fungsi bisa berbagi bucket antar cabang dalam satu project | Anggaran aplikasi 25/5 menit dan 300/jam; ukur `429` jalur server di Fase B |

Keterbatasan:

- PGlite satu koneksi: atomisitas dua pemanggil paralel hanya bisa dibuktikan di hosted.
- Hapus `auth.sessions` dari SQL belum diuji di hosted. Fallback pencabutan teruji lokal, tetapi tidak menjamin refresh berhenti.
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
