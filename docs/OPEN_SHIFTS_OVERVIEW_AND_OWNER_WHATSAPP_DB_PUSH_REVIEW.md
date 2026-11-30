# Review DB push: laci terbuka dan WhatsApp pemilik

Fase A lokal. Fase B menunggu review dan persetujuan PO.

Migration forward-only: [`20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql`](../supabase/migrations/20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql).

SHA-256: `14fddb2d4d014d56992a71509152066ae35ca051d1eb90c130bea436474e5649`.

## Objek dan akses

| Objek | Perubahan |
|---|---|
| `public.list_open_shifts(uuid[])` | `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`; `EXECUTE` hanya `authenticated` di antara peran API. Memeriksa sesi perangkat dan UID, membatasi organisasi berdasarkan cabang aktif, lalu menyaring cabang aktif dengan `reports.view` atau `shift.manage`. ID asing, tidak aktif, atau tidak berizin diabaikan. |
| Hasil `list_open_shifts` | Cabang, register, shift, ID dan nama pembuka, waktu buka, dan `is_stale`; tanpa email, catatan, atau angka kas. Nama yang menyerupai email tidak digunakan. Urutan: stale lebih dahulu, waktu buka menaik, nama cabang. Tidak ada perubahan grant/policy baca `cash_shifts` atau penulisan data. |
| `public.profiles.whatsapp` | `TEXT NULL`; CHECK `profiles_whatsapp_format` memakai ekspresi regex langsung (`whatsapp IS NULL OR whatsapp COLLATE "C" ~ '^(08\|[+]?62)[0-9]{8,13}$'`) untuk nilai bersih berawalan `08`, `62`, atau `+62` dengan 10–15 digit tanpa spasi atau tanda hubung. Tidak ada backfill. `UPDATE` milik `authenticated` dipersempit ke `full_name`, jadi kolom ini hanya ditulis trigger daftar atau `service_role`. |
| `public.private_normalize_indonesian_phone(text)` | Helper murni `IMMUTABLE STRICT`: menghapus spasi dan tanda hubung, lalu mengembalikan nomor bersih atau `NULL`. `REVOKE ALL` tetap berlaku untuk `PUBLIC`, `anon`, `authenticated`, dan `service_role`. Karena CHECK memakai regex langsung, fungsi ini hanya dijalankan sebagai pemilik fungsi melalui `handle_new_user` dan `private_normalize_employee_profile`, sementara `UPDATE full_name` oleh `authenticated` tetap berhasil. |
| `public.private_normalize_employee_profile(text, text, text, text)` | `CREATE OR REPLACE` versi phase2_26. Memakai helper baru sambil mempertahankan penanganan input dan galat profil karyawan. ACL fungsi yang ada dipertahankan. |
| `public.handle_new_user()` | `CREATE OR REPLACE` versi phase2_15. Menyimpan WhatsApp akun biasa dari `raw_user_meta_data`; normalisasi lunak tidak melempar galat validasi yang dapat membatalkan signup. Deteksi internal tetap memerlukan penanda `etoong_internal` **dan** domain `@etoong.internal`. Bootstrap akun biasa, data nama/email dari build lama, dan ACL trigger tetap berlaku. |

### RLS profil dan kompatibilitas

Baseline `supabase/schema.sql`, policy pengganti di `supabase/archive/legacy_sql/add_tax_store_expense_guards.sql`, dan `supabase/tests/fixtures/phase2_baseline.sql` membatasi SELECT dengan `auth.uid() = id`. Grant SELECT tingkat tabel untuk `authenticated` disimulasikan di PGlite: Pemilik bisa membaca WhatsApp miliknya, Manajer dan akun internal yang menjadi anggota toko mendapat nol baris ketika membaca profil Pemilik, dan percobaan UPDATE WhatsApp sebagai Pemilik ditolak. Tidak diperlukan grant SELECT kolom atau RPC pembaca tambahan.

Build lama tetap bisa mendaftar dengan metadata `full_name` dan tanpa WhatsApp. Nilai WhatsApp saat itu `NULL`; akun yang sudah ada juga tetap `NULL`. Build baru mengirim hanya `whatsapp`; nama kosong saat daftar lalu diisi oleh `save_business_info` ketika pengguna yang telah memverifikasi email menyimpan setup 1/2. PGlite membuktikan kedua jalur dan CHECK menolak penulisan langsung yang salah.

Risiko utama perubahan trigger adalah signup batal bila trigger melempar galat. Tes Auth lokal membuat akun normal dengan WhatsApp valid, huruf, kosong, tanpa metadata WhatsApp, serta akun internal dengan metadata WhatsApp. Nomor salah menjadi `NULL` dan bootstrap toko tetap selesai. `Confirm email` tetap aktif; perubahan D11 adalah paket terpisah karena K3 di H2 bergantung pada klaim `amr` password.

## Urutan rilis dan smoke Fase B

1. Setelah persetujuan PO, ambil backup dan lakukan preflight read-only: riwayat migration, RLS `profiles`, grant profil dan RPC, serta identitas target. Dry-run harus memuat tepat migration di atas. Minta persetujuan push sesuai aturan paket.
2. Terapkan migration dan verifikasi riwayat, fungsi, ACL, CHECK, serta policy di katalog. Tidak ada Edge Function untuk dirilis. Build Flutter baru hanya dirilis setelah migration dan smoke lulus.
3. Di organisasi QA, buka laci di dua cabang. Dengan sesi nyata Pemilik, Manajer, dan Kasir, cek `list_open_shifts` tanpa argumen dan dengan filter cabang, termasuk ID asing. Pemilik mendapat cabang yang diizinkan, Manajer hanya cabang yang ditugaskan dan berizin, Kasir mendapat nol baris. Periksa bentuk respons dan hilangnya laci setelah ditutup; bila fixture memungkinkan, cek stale dan penolakan sesi perangkat yang dicabut.
4. Buat akun QA melalui signup dengan nomor berformat terpisah dan akun dengan payload build lama tanpa WhatsApp. Verifikasi email dengan alur yang ada, baca profil masing-masing, lalu simpan setup 1/2 untuk akun baru. Periksa normalisasi, `NULL` untuk build lama, nama dari setup, dan akses lintas anggota ditolak. Jangan merekam nomor, token, atau email uji pada laporan.
5. Tutup laci QA melalui alur resmi, cabut perangkat uji dan hapus akun/fixture sementara sesuai prosedur QA yang disetujui. Bandingkan jumlah/ID fixture setelah cleanup; catat ledger append-only yang memang tetap ada pada toko QA. Jalankan regresi akun, profil, onboarding, dan laci sebelum rilis Flutter.
