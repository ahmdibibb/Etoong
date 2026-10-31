/// Feature flags untuk mengontrol ketersediaan modul dalam aplikasi.
///
/// Status per 2026-10-30: kedua modul **sengaja** dimatikan di production
/// karena sedang dalam masa pemeliharaan. Router mengalihkan pengguna ke
/// `/dashboard` dan drawer menandainya `isLocked`, jadi tidak ada jalan
/// masuk selama flag bernilai `false`. Nyalakan kembali dengan mengubah
/// nilainya menjadi `true` setelah pemeliharaan selesai.
class FeatureFlags {
  /// Kunci sementara modul Rekap Kas.
  /// Set ke `true` untuk mengaktifkan kembali setelah pemeliharaan selesai.
  static const bool isRekapKasEnabled = false;

  /// Kunci sementara modul Absensi Karyawan.
  /// Set ke `true` untuk mengaktifkan kembali setelah pemeliharaan selesai.
  static const bool isAbsensiEnabled = false;
}
