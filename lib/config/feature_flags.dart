/// Feature flags untuk mengontrol ketersediaan modul dalam aplikasi.
class FeatureFlags {
  /// Kunci sementara modul Rekap Kas.
  /// Set ke `true` untuk mengaktifkan kembali setelah beralih ke database dev.
  static const bool isRekapKasEnabled = false;

  /// Kunci sementara modul Absensi Karyawan.
  /// Set ke `true` untuk mengaktifkan kembali setelah beralih ke database dev.
  static const bool isAbsensiEnabled = false;
}
