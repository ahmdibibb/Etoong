import 'package:supabase_flutter/supabase_flutter.dart';

/// Pesan galat RPC onboarding yang menyebut tindakan berikutnya.
String onboardingErrorMessage(Object error) {
  if (error is PostgrestException) {
    return switch (error.code) {
      '22023' => 'Periksa kembali isian yang ditandai, lalu simpan lagi.',
      '42501' => 'Hanya pemilik usaha yang dapat mengisi langkah ini.',
      '23514' => error.message,
      'P0002' => 'Data usaha belum terbaca. Muat ulang layar ini.',
      _ => 'Penyimpanan belum berhasil. Periksa koneksi lalu coba lagi.',
    };
  }
  return 'Penyimpanan belum berhasil. Periksa koneksi lalu coba lagi.';
}

/// Server menolak karena onboarding toko ini sudah selesai (mis. layar lama
/// masih terbuka setelah selesai di perangkat lain).
bool isOnboardingAlreadyDone(Object error) =>
    error is PostgrestException &&
    error.code == '23514' &&
    error.message.contains('sudah selesai');
