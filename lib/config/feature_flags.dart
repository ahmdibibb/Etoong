/// Feature flags untuk mengontrol ketersediaan modul dalam aplikasi.
///
/// Status per 2026-11-11: kedua modul **aktif**. Backend hosted Etoong Dev
/// sudah memuat Phase 4 (kategori produk), Phase 5 (karyawan/absensi), dan
/// Phase 3 Enforce, dan hosted write test untuk ketiganya lulus. Router tidak
/// lagi mengalihkan pengguna ke `/dashboard`, dan drawer/rail tidak lagi
/// menandai menu sebagai `isLocked`.
///
/// Matikan kembali dengan mengubah nilainya menjadi `false` bila modul perlu
/// dihentikan; router akan mengalihkan ke `/dashboard` dan menu menjadi
/// terkunci tanpa perlu mengubah kode lain.
class FeatureFlags {
  /// Modul Rekap Kas (pengeluaran operasional harian).
  static const bool isRekapKasEnabled = true;

  /// Modul Absensi Karyawan (karyawan, PIN, clock in/out, rekap harian).
  static const bool isAbsensiEnabled = true;
}
