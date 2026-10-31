# Flutter App Maintenance — Master Prompt
> Stack: Flutter 3.41.8 / Dart 3.11.5 · Riverpod 3 (Notifier/AsyncNotifier, tanpa codegen) · go_router 17 · Supabase (Auth + Postgres + RLS + RPC plpgsql) · 99 file Dart · ±25.250 baris · 4 file test, 52 unit test

---

## INSTRUKSI UMUM

Kamu adalah senior Flutter engineer yang melakukan maintenance pass menyeluruh di repo ini. Kerjakan dalam dua fase besar dan **berhenti total** di antaranya untuk review.

- **FASE 1 — AUDIT TOTAL**: Analisis saja, jangan ubah satu baris kode pun. Kumpulkan semua temuan dan sajikan dalam LAPORAN TERSTRUKTUR di akhir.
- **FASE 2 — EKSEKUSI**: Hanya dijalankan setelah saya membaca laporan dan memberikan approval eksplisit per item.

Aturan yang berlaku di seluruh sesi:
- Confidence < 90% → masukkan ke laporan sebagai "Perlu Review Manual", JANGAN rekomendasikan hapus atau ubah
- Tidak ada rename public API (provider name, method name, parameter name, route name)
- Tidak ada dependency baru yang ditambahkan
- Behaviour aplikasi harus identik sebelum dan sesudah eksekusi
- Setiap perubahan di Fase 2 harus bisa di-review diff-nya satu per satu

---

## ═══════════════════════════════════════════
## FASE 1 — AUDIT TOTAL (JANGAN UBAH APAPUN)
## ═══════════════════════════════════════════

Lakukan seluruh audit berikut secara berurutan. Jangan langsung ke laporan sebelum semua audit selesai diperiksa.

---

### AUDIT 1 — RIVERPOD PROVIDER HEALTH

Periksa seluruh file Dart dan temukan:

**1.1 Provider Tidak Terpakai**
- Provider yang didefinisikan tapi tidak ada satu pun `ref.watch()` / `ref.read()` / `ref.listen()` yang merujuknya dari widget maupun provider lain
- `FutureProvider` / `StreamProvider` yang hasilnya tidak pernah di-handle (tidak ada `.when()`, tidak ada `AsyncValue` handling)
- Provider yang hanya muncul di test file tapi tidak di production code

**1.2 Anti-Pattern Riverpod 3**
- `ref.read(provider)` dipanggil di dalam `build()` method — seharusnya `ref.watch()`
- `ref.watch(provider)` dipanggil di dalam callback / `onPressed` / `initState` — seharusnya `ref.read()`
- `StateNotifier` / `StateProvider` yang masih digunakan — di Riverpod 3 seharusnya sudah menjadi `Notifier` / `AsyncNotifier`
- Provider yang tidak menggunakan `.autoDispose` padahal hidupnya terikat siklus halaman tertentu (bukan global state)
- `ProviderScope` yang di-override di tempat yang tidak perlu

**1.3 Memory & Lifecycle Issues**
- Provider yang membuat objek besar (stream, subscription, controller) tanpa `ref.onDispose()` untuk membersihkannya
- `StreamSubscription` atau `AnimationController` atau `TextEditingController` yang tidak di-cancel / dispose
- Circular dependency antar provider (provider A watch provider B yang watch provider A)
- `ConsumerWidget` yang tidak menggunakan `ref` sama sekali (bisa jadi `StatelessWidget` biasa)

**1.4 Duplikasi Logika Provider**
- Dua atau lebih `AsyncNotifier` / `Notifier` yang melakukan fetch ke tabel Supabase yang sama dengan logic serupa
- State shape yang identik di beberapa provider (bisa di-generalize atau di-extract ke shared repository)
- Method di Notifier yang memanggil Supabase secara langsung (seharusnya lewat repository layer)

---

### AUDIT 2 — SUPABASE, AUTH & SECURITY

**2.1 Auth Guard Coverage (go_router 17)**
- List semua route yang didefinisikan di go_router
- Untuk setiap route, tandai: apakah dilindungi redirect/guard berbasis `SupabaseConfig.client.auth`?
- Flag route yang berdasarkan nama / konteks seharusnya protected tapi tidak ada guard-nya
- Cek apakah ada potensi redirect loop saat token expired (misalnya: guard redirect ke login, tapi login juga ada guard)
- Cek apakah `onAuthStateChange` listener digunakan untuk invalidasi route, dan apakah ada memory leak di sana

**2.2 Supabase Query Quality**
- Query yang menggunakan `.select()` tanpa kolom spesifik — `select *` adalah anti-pattern, mengambil data yang tidak dipakai
- Query list yang tidak ada `.limit()` — bisa mengambil ribuan row sekaligus
- Loop yang memanggil Supabase di dalam iterasi (N+1 query problem) — harus diganti dengan join atau `.in_()`
- Query tanpa error handling (tidak ada `try/catch`, tidak ada `.catchError()`)
- Query yang tidak ada `.order()` pada list yang urutannya penting

**2.3 RPC & plpgsql**
- List semua pemanggilan `.rpc('nama_fungsi')` di seluruh codebase
- Untuk setiap RPC: apakah bisa diganti query biasa? Apakah parameter-nya dikirim langsung dari input user tanpa validasi di sisi Flutter?
- RPC yang tidak ada di dokumentasi / komentar — potensi orphaned function

**2.4 Session & Token Management**
- Apakah ada manual token storage (SharedPreferences / flutter_secure_storage) yang redundant dengan session Supabase built-in?
- Apakah `onAuthStateChange` subscription di-cancel saat tidak diperlukan?
- Penanganan saat access token expired dan refresh token sudah habis — apakah app gracefully redirect ke login atau crash?
- Apakah ada hardcoded credential / URL / anon key di source code (bukan di `.env` / `dart-define`)?

**2.5 Realtime Subscription**
- List semua `.stream()`, `.subscribe()`, atau `.on()` realtime subscription
- Pastikan semuanya di-unsubscribe di `dispose()` / `ref.onDispose()` / `GoRouter` lifecycle yang tepat
- Subscription yang berjalan terus bahkan saat halaman sudah tidak aktif

---

### AUDIT 3 — DEAD CODE & KEBERSIHAN KODE

**3.1 File, Widget, dan Fungsi Tidak Terpakai**
- File `.dart` yang tidak diimport oleh file manapun (gunakan pencarian reverse import)
- Class / widget yang didefinisikan tapi tidak pernah diinstansiasi
- Function / method yang tidak pernah dipanggil
- Extension method yang tidak digunakan
- Mixin yang tidak diapply ke class manapun

**3.2 Import Tidak Terpakai**
- Baris `import` di setiap file yang tidak ada simbolnya yang dipakai di file tersebut
- Import yang duplikat (import file yang sama dua kali)
- Import yang bisa diganti dengan relative path yang lebih pendek (atau sebaliknya)

**3.3 Kode Yang di-Comment Out**
- Blok kode yang di-comment dengan `//` atau `/* */` yang sudah tidak relevan
- `TODO` / `FIXME` / `HACK` yang sudah lama tidak ditindaklanjuti — list dengan tanggal jika ada

**3.4 Dependency di pubspec.yaml**
- Package yang diimport di `pubspec.yaml` tapi tidak ada satupun `import 'package:...'` di source code
- Package yang versinya terlalu jadul dan sudah ada versi major baru (potensi security / compatibility issue)
- Package yang fungsinya overlap dengan package lain yang sudah ada (duplikasi dependency)
- `dev_dependencies` yang sebenarnya tidak dipakai di proses build / test

**3.5 Env Var, Konstanta, dan Konfigurasi**
- Konstanta yang didefinisikan tapi tidak pernah dipakai
- Hardcoded string / angka yang muncul di lebih dari satu tempat (kandidat untuk dijadikan konstanta)
- Environment variable atau config yang di-define tapi tidak ada kodenya yang membacanya

---

### AUDIT 4 — FILE BESAR & STRUKTUR KODE

**4.1 File Yang Kebesaran**
- List semua file `.dart` yang lebih dari 400 baris
- Khusus `receipt_preview.dart` (1.638 baris): lakukan analisis mendalam:
  - Berapa banyak "tanggung jawab berbeda" yang ada di file ini? (UI, logic, formatting, navigasi, dll)
  - Widget apa saja yang bisa diekstrak menjadi file terpisah? Estimasi ukurannya berapa baris?
  - Logic bisnis apa yang seharusnya tidak ada di widget dan bisa dipindah ke Notifier?
  - Fungsi utility / formatting apa yang bisa dipindah ke `lib/utils/`?
  - Berikan urutan split yang aman (mana yang bisa diekstrak pertama tanpa risiko breaking)

**4.2 Duplikasi Logika Antar File**
- Fungsi formatting (tanggal, currency, status label) yang ditulis ulang di lebih dari satu file
- Error handling pattern yang berbeda-beda untuk kasus yang sama (tidak konsisten)
- Widget UI yang strukturnya identik atau hampir identik di 2+ tempat (kandidat untuk jadi shared widget)
- Navigation pattern yang tidak konsisten (ada yang pakai `context.push()`, ada yang pakai `context.go()`, dll)

**4.3 Pelanggaran Arsitektur**
- Widget yang langsung memanggil Supabase client (seharusnya lewat provider/notifier)
- Notifier yang mengandung logic formatting / presentasi (seharusnya ada di widget atau utility)
- Model file yang mengandung logika bisnis kompleks (seharusnya di service / repository layer)
- File yang mengimport dari layer yang lebih tinggi (circular layer dependency)

---

### AUDIT 5 — PERFORMA UI & FLUTTER BEST PRACTICES

**5.1 Rebuild Tidak Perlu**
- `ConsumerWidget` yang melakukan `ref.watch()` pada provider besar padahal hanya butuh satu field — seharusnya pakai `.select()`: `ref.watch(provider.select((s) => s.specificField))`
- Widget yang di-rebuild karena parent rebuild, padahal data yang ditampilkannya tidak berubah
- `build()` method yang melakukan komputasi berat (sorting, filtering, mapping list besar) yang seharusnya dikerjakan di Notifier

**5.2 Const Widget**
- Widget yang sudah bisa `const` tapi belum diberi keyword `const`
- `Container`, `Padding`, `SizedBox`, `Text`, `Icon` dengan nilai literal yang tidak menggunakan `const`
- Perkiraan jumlah const yang bisa ditambahkan dan dampak performanya

**5.3 ListView & Scroll Performance**
- `ListView` yang tidak menggunakan `ListView.builder` padahal item-nya banyak (> 20 item)
- `ListView.builder` tanpa `itemExtent` atau `prototypeItem` padahal semua item tingginya sama
- `SingleChildScrollView` yang membungkus `Column` dengan banyak item (harus `ListView`)
- Nested scroll yang berpotensi janky (misal `ListView` di dalam `CustomScrollView` tanpa `shrinkWrap` yang benar)
- Image network yang tidak menggunakan caching

**5.4 Build Method Quality**
- `build()` method yang lebih dari 100 baris — tandai untuk diekstrak ke sub-widget
- Object yang di-create di dalam `build()` tanpa caching (`List`, `Map`, closure, `TextStyle`) — re-created setiap rebuild
- `initState()` yang memanggil async operation tanpa penanganan loading state yang tepat

---

### AUDIT 6 — TEST QUALITY

**6.1 Coverage Gap**
- Buat daftar semua `Notifier` / `AsyncNotifier` — mana yang ada test-nya, mana yang tidak
- Buat daftar semua fungsi di `lib/utils/` — mana yang ada test-nya, mana yang tidak
- Model file yang punya custom `fromJson` / `toJson` / logic parsing — apakah ada test-nya?
- Alur kritis yang tidak ada test: login → session → redirect, error handling saat Supabase timeout, state transitions di Notifier kompleks

**6.2 Kualitas Test Yang Ada**
- Test yang hanya menguji happy path tanpa satu pun edge case atau error case
- Test yang menggunakan hardcoded value yang terlalu spesifik sehingga mudah rusak (fragile test)
- Test yang tidak ada `expect()` assertion — hanya menguji "tidak throw" tanpa verifikasi output
- Test yang tidak melakukan mock Supabase client dengan benar (bisa false positive atau false negative)
- Test yang duplikat dengan test lain (menguji hal yang persis sama)

**6.3 Test Yang Bisa Dihapus**
- Test yang menguji hal trivial seperti getter/setter sederhana tanpa logic
- Test yang selalu pass karena setup-nya salah (false positive — berbahaya karena memberi rasa aman palsu)

---

## ═══════════════════════════════════════════════════════
## LAPORAN AKHIR FASE 1 — SAJIKAN SETELAH SEMUA AUDIT SELESAI
## ═══════════════════════════════════════════════════════

Setelah seluruh audit di atas selesai, sajikan hasil dalam format laporan terstruktur berikut. **Ini adalah dokumen yang akan saya baca untuk membuat keputusan eksekusi.**

---

### 📋 RINGKASAN EKSEKUTIF

Berikan gambaran singkat (5–10 kalimat) tentang kondisi keseluruhan codebase:
- Seberapa serius masalah yang ditemukan?
- Area mana yang paling kritis untuk segera diperbaiki?
- Area mana yang kondisinya sudah baik?
- Perkiraan berapa total item yang perlu ditindaklanjuti?

---

### 🔴 TABEL 1 — ITEM KRITIS (Harus Diperbaiki)
> Masalah yang berdampak pada keamanan, stabilitas, atau bisa menyebabkan bug production

| # | File | Lokasi Spesifik | Kategori | Masalah | Dampak Jika Dibiarkan | Confidence |
|---|------|-----------------|----------|---------|----------------------|------------|
| 1 | ...  | ...             | ...      | ...     | ...                  | ...%       |

Kategori: `Security` / `Memory Leak` / `Auth Bug` / `Data Loss Risk` / `Crash Risk` / `N+1 Query`

---

### 🟡 TABEL 2 — DEAD CODE & CLEANUP
> Kode yang tidak terpakai dan aman untuk dihapus (confidence ≥ 90%)

| # | File | Item | Tipe | Alasan Tidak Terpakai | Confidence | Approved? |
|---|------|------|------|----------------------|------------|-----------|
| 1 | ...  | ...  | ...  | ...                  | ...%       | ☐         |

Tipe: `Provider` / `Widget` / `File` / `Function` / `Import` / `Dependency` / `Konstanta`

Kolom **Approved?** — saya akan isi dengan ✅ atau ❌ saat review.

---

### 🟡 TABEL 3 — REFACTOR & PERBAIKAN KODE
> Anti-pattern, duplikasi, dan pelanggaran arsitektur yang perlu diperbaiki

| # | File | Lokasi Spesifik | Masalah | Perbaikan yang Direkomendasikan | Effort (S/M/L) | Priority | Approved? |
|---|------|-----------------|---------|--------------------------------|----------------|----------|-----------|
| 1 | ...  | ...             | ...     | ...                            | ...            | ...      | ☐         |

Priority: `High` / `Med` / `Low` — Effort: `S` (< 30 mnt) / `M` (30–120 mnt) / `L` (> 2 jam)

---

### 🟡 TABEL 4 — FILE BESAR — RENCANA SPLIT
> Khusus file > 400 baris, terutama receipt_preview.dart

| # | File | Baris Saat Ini | Target File Hasil Split | Target Baris | Urutan Aman | Approved? |
|---|------|----------------|------------------------|--------------|-------------|-----------|
| 1 | ...  | ...            | ...                    | ...          | Step 1: ... | ☐         |

---

### 🟢 TABEL 5 — PERFORMA UI
> Optimasi yang meningkatkan performa tapi tidak mengubah behaviour

| # | File | Widget/Method | Masalah Performa | Fix | Impact | Approved? |
|---|------|---------------|------------------|-----|--------|-----------|
| 1 | ...  | ...           | ...              | ... | ...    | ☐         |

---

### ⚪ TABEL 6 — PERLU REVIEW MANUAL (Confidence < 90%)
> Item yang ditemukan tapi tidak cukup yakin untuk direkomendasikan — perlu keputusan manusia

| # | File | Item | Kenapa Tidak Yakin | Yang Perlu Dicek Secara Manual |
|---|------|------|--------------------|-------------------------------|
| 1 | ...  | ...  | ...                | ...                           |

---

### 📊 RINGKASAN TEST COVERAGE

```
Layer               | File Diaudit | Ada Test | Tidak Ada Test | Coverage Est.
--------------------|-------------|----------|----------------|---------------
Model / Entity      | ...         | ...      | ...            | ...%
Utils / Helpers     | ...         | ...      | ...            | ...%
Notifier / Provider | ...         | ...      | ...            | ...%
Repository / Service| ...         | ...      | ...            | ...%
Widget              | ...         | ...      | ...            | ...%
```

**Test kritis yang paling dibutuhkan (top 5):**
1. ...
2. ...
3. ...
4. ...
5. ...

**Test yang direkomendasikan untuk dihapus:**
1. ...

---

### 🗺️ URUTAN EKSEKUSI YANG DIREKOMENDASIKAN

Jika saya menyetujui semua item, ini urutan pengerjaan yang paling aman (dari risiko terendah ke tertinggi):

**Gelombang 1 — Zero Risk (tidak ada perubahan logic)**
- [ ] Hapus unused import
- [ ] Hapus file yang tidak terpakai
- [ ] Tambah `const` pada widget
- [ ] Hapus kode yang di-comment out

**Gelombang 2 — Low Risk (perubahan kecil, mudah di-verify)**
- [ ] Hapus unused provider
- [ ] Fix `ref.read()` / `ref.watch()` anti-pattern
- [ ] Tambah `.limit()` pada query tanpa limit
- [ ] Tambah kolom spesifik pada `select()`

**Gelombang 3 — Medium Risk (perubahan structural, perlu test setelahnya)**
- [ ] Fix N+1 query
- [ ] Extract utility functions dari file besar
- [ ] Migrate `StateNotifier` ke `Notifier`
- [ ] Tambah `ref.onDispose()` untuk subscription leak

**Gelombang 4 — High Risk (perubahan arsitektur, butuh review dan test menyeluruh)**
- [ ] Split file besar (`receipt_preview.dart` dan file > 400 baris lainnya)
- [ ] Extract repository layer dari Notifier
- [ ] Perbaikan auth guard dan session handling

---

### ⛔ BERHENTI DI SINI

**Laporan di atas adalah akhir dari Fase 1.**

Saya akan membaca laporan ini, mengisi kolom "Approved?" di setiap tabel, dan memberitahu kamu item mana saja yang disetujui untuk dieksekusi.

Jangan mulai Fase 2 sebelum ada pesan eksplisit dari saya berisi daftar nomor item yang di-approve.

---

## ═══════════════════════════════════════════
## FASE 2 — EKSEKUSI (TUNGGU APPROVAL DULU)
## ═══════════════════════════════════════════

> **Blok ini hanya dibaca setelah saya memberikan daftar item yang di-approve.**

Saat eksekusi, ikuti aturan berikut tanpa pengecualian:

**Aturan Eksekusi:**
1. Kerjakan satu item per giliran — tampilkan diff sebelum/sesudah, lalu tunggu konfirmasi "lanjut" sebelum ke item berikutnya
2. Setiap perubahan harus disertai summary: file yang diubah, apa yang berubah, apakah ada breaking change, test mana yang perlu diupdate
3. Jika saat mengeksekusi satu item kamu menemukan bahwa perubahannya ternyata lebih kompleks dari yang diaudit — berhenti, laporkan, dan minta keputusan ulang
4. Tidak ada "sambil jalan" cleanup — hanya kerjakan yang sudah ada di daftar approved
5. Urutan wajib mengikuti Gelombang 1 → 2 → 3 → 4 dari rekomendasi di laporan

**Template Summary Per Item:**
```
✅ Item #[nomor] selesai
File diubah   : [path file]
Perubahan     : [deskripsi singkat]
Breaking change: Tidak ada / [jelaskan]
Test impacted  : [list test yang perlu diupdate, atau "Tidak ada"]
Siap lanjut ke item berikutnya? Ketik "lanjut #[nomor berikutnya]"
```

**Untuk split file besar (Gelombang 4), urutan wajib:**
```
Step 1 — Extract fungsi utility ke lib/utils/[nama]_utils.dart
         → Tidak ada Flutter import, pure Dart
         → Commit dan verifikasi sebelum lanjut

Step 2 — Extract sub-widget terkecil ke lib/widgets/[modul]/[nama]_widget.dart
         → Mulai dari yang paling sedikit dependency-nya
         → Verifikasi tampilan identik sebelum lanjut

Step 3 — Pindahkan business logic ke Notifier yang sesuai
         → Widget hanya boleh render, tidak compute
         → Verifikasi behaviour identik sebelum lanjut

Step 4 — File induk menjadi orchestrator
         → Hanya import dan compose, target < 300 baris
         → Final review dan verifikasi menyeluruh
```