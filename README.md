# Etoong

Aplikasi kasir (POS) Flutter dengan backend Supabase.

- Entry point: `lib/main.dart` (aplikasi & router di `lib/app.dart`)
- Database: `supabase/schema.sql` + `supabase/migrations/`
- Catatan riwayat perbaikan: `docs/PROJECT_NOTES.md`

## Menjalankan

```bash
cp .env.example .env   # isi SUPABASE_URL & SUPABASE_ANON_KEY
flutter pub get
flutter run --dart-define-from-file=.env
```