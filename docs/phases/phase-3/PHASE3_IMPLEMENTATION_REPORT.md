# ETOONG PHASE 3 IMPLEMENTATION REPORT
## Multi-Register & Mandatory Cash Shift

**Tanggal:** 9 November 2026

**Branch:** `feat/phase3-multi-register`

**Scope:** implementasi dan verifikasi lokal saja

**Hasil:** B1-B5 lokal selesai; hosted, device smoke, dan UAT belum dijalankan

## 1. Ringkasan hasil

Phase 3 menambahkan register logis per cabang dan menjadikan register serta shift kasir aktif sebagai syarat seluruh checkout baru. Implementasi mencakup:

- default register deterministik `REG-01 / Kasir Utama` untuk setiap store;
- maksimal satu shift terbuka per register dan maksimal satu shift aktif per kasir;
- atribusi `register_id` dan `shift_id` pada transaksi baru tanpa mengarang atribusi transaksi historis;
- RPC `_v2` untuk shift, checkout langsung, checkout Saved Order, mutasi kas, ringkasan, dan tutup shift;
- idempotency berbasis payload, actor, register, dan shift;
- replay checkout tetap aman setelah shift ditutup;
- forced close manager dengan counted cash, alasan override, dan audit log;
- binding register lokal yang dipisahkan berdasarkan installation ID, user, dan store;
- guard POS sebelum pembayaran tanpa membersihkan cart;
- cutover RPC mutasi lama menjadi fail-closed dengan pesan upgrade eksplisit.

Tidak ada offline cash sale Phase 4 yang diimplementasikan.

## 2. Implementasi per paket

### B1 - Register foundation

- Menambahkan `public.registers`, RLS SELECT, revoke direct DML, normalized code uniqueness, dan composite foreign keys.
- Menggunakan `register.id = store.id` untuk default register yang replay-safe.
- Menghubungkan shift era single-register ke default register.
- Hanya transaksi dengan shift yang sudah terbukti mendapat register; transaksi historis tanpa shift tetap `NULL`.
- Mengganti unique open-shift store menjadi unique open-shift register dan menambah unique open-shift cashier.

### B2 - Mandatory checkout dan RPC hardening

- Menyimpan engine checkout lama sebagai private `create_transaction_with_items_internal`.
- Menambahkan checkout `_v2` dengan validasi actor, store, register aktif, shift terbuka, dan ownership kasir.
- Menambahkan Saved Order checkout `_v2` melalui guard transaksi yang sama.
- Menolak key sama dengan payload berbeda sebelum write finansial.
- Mengembalikan receipt lama untuk replay sah sebelum memeriksa status shift saat ini.
- Menutup RPC checkout dan open/close/movement lama agar client tanpa register tidak dapat bypass.

### B3 - Rekonsiliasi dan forced close

- Memisahkan cash sales, non-cash turnover, cash-in, cash-out, dan counted cash per shift/register.
- Menambahkan idempotency untuk cash movement dan close.
- Menyimpan snapshot ringkasan pada close; void sesudah close tidak menulis ulang snapshot dan tidak membuat cash-out fiktif.
- Mewajibkan permission `shift.manage` dan alasan override saat manager menutup shift kasir lain.

### B4 - Flutter dan binding perangkat

- Menambahkan `Register`, `RegisterService`, `RegisterBindingStore`, dan Riverpod register providers.
- Binding SharedPreferences memakai installation ID persisten dan key terpisah untuk setiap user/store.
- Binding stale pada scope aktif dibersihkan tanpa menghapus key Saved Order.
- Active shift dimuat berdasarkan register terpilih.
- Cash Shift UI menyediakan konteks register dengan loading, empty, error, dan selected states.
- Checkout Cash, EDC, Transfer, dan Saved Order memakai `registerId` dan shift milik kasir aktif.
- Invoice serta idempotency key dipertahankan selama retry checkout yang sama.
- Layout Cash Shift kembali aman pada 360x640, 390x844, dan 414x896; akar overflow adalah label loading register yang sebelumnya tidak memiliki batas horizontal.

## 3. Keputusan arsitektur final

DEC-01 sampai DEC-08 tetap berlaku tanpa perubahan. Detail implementasi penting:

1. Register adalah logical drawer, bukan server-side device registry.
2. Binding lokal hanya work context; server tetap memvalidasi setiap request.
3. Semua payment method memakai mandatory shift yang sama.
4. RPC baru memakai suffix `_v2`; mutating RPC lama fail-closed.
5. Closed shift summary adalah snapshot final dan tidak berubah karena void berikutnya.
6. PGlite membuktikan perilaku lokal deterministik, bukan true multi-connection PostgreSQL concurrency.

## 4. Acceptance traceability

| ID | Status lokal | Evidence / batasan |
|---|---|---|
| T01 | PASS | Default register, normalized uniqueness, dan migration replay diuji. |
| T02 | PASS | Dua register satu store dibuka oleh dua kasir berbeda. |
| T03 | PASS lokal | Unique index dan conflict path diuji; true simultaneous connection menunggu hosted gate. |
| T04 | PASS lokal | Cross-tenant request dan direct DML ditolak di PGlite; hosted JWT belum dijalankan. |
| T05 | PASS | No register, no shift, closed shift, dan inactive register ditolak. |
| T06 | PASS | Register/shift mismatch tidak dapat menghasilkan transaksi. |
| T07 | PASS | Saved Order memakai checkout guard `_v2` yang sama. |
| T08 | PASS | Replay identik menghasilkan satu transaksi dan tetap aman setelah close. |
| T09 | PASS | Key sama dengan payload berbeda menghasilkan conflict. |
| T10 | PASS lokal | Lock ordering dan sale-after-close diuji deterministik; hosted two-connection test pending. |
| T11 | PASS | Expected cash register A dan B terisolasi. |
| T12 | PASS | Cash movement dan void semantics sesuai kontrak. |
| T13 | PASS | EDC/non-cash masuk turnover, tidak masuk expected physical cash. |
| T14 | PASS | Forced close tanpa permission/alasan ditolak; audit reason tersimpan. |
| T15 | PASS | Restart binding, stale clear, dan user/store isolation diuji. |
| T16 | PASS | Register dengan open shift tidak dapat dinonaktifkan. |
| T17 | PASS | Transaksi legacy tanpa bukti tetap `register_id = NULL`. |
| T18 | PASS lokal | Direct DML ditolak; valid RPC path lulus. |
| T19 | NOT RUN | Membutuhkan hosted JWT dan dua koneksi PostgreSQL. |
| T20 | PASS | UI menolak checkout tanpa binding/shift; Saved Order state tidak dihapus. |
| T21 | PASS scope boundary | Online close final; provisional/offline close tidak diimplementasikan sebelum Phase 4. |
| T22 | PASS lokal | Migration replay, fresh build, dan fresh smoke lulus. |

## 5. Verification evidence

| Gate | Hasil |
|---|---|
| `flutter test` | 319/319 pass. |
| Cash Shift provider targeted | 1/1 pass. |
| `test/layout/phase2_layout_test.dart` | 24/24 pass. |
| `test/layout/phase3_responsive_test.dart` | 36/36 pass. |
| B4 model/binding/POS guard targeted | 8/8 pass. |
| `flutter analyze` | No issues found. |
| `npm.cmd test` | 122/122 pass. |
| `npm.cmd run build:fresh` | 32 sources; 30 public tables; 88 public functions; 47 RPC references; pass. |
| `npm.cmd run smoke:fresh` | Register shift, direct sale, Saved Order sale, stock, dan ledger flow pass. |
| Migration integrity | Included in 122-test SQL suite; pass. |
| `git diff --check` | Pass; hanya line-ending conversion warnings dari Git for Windows. |
| Changed-file secret scan | 29 changed/untracked files scanned; 0 potential matches. |

Full Flutter run masih mencetak diagnostic overflow baseline dari Rekap Kas dan Attendance. Test suite tetap 0 failure, dan file tersebut tidak diubah oleh Phase 3. Diagnostic ini dicatat sebagai debt terpisah, bukan dianggap selesai oleh Phase 3.

## 6. Belum dijalankan

- hosted migration/deployment;
- hosted JWT tenant tests;
- hosted two-connection concurrency tests;
- Android atau real-device interactive smoke;
- staging fixture creation/cleanup;
- product-owner UAT dan independent final audit.

Tidak ada hosted mutation, worktree, commit, push, atau merge dalam tahap ini.
