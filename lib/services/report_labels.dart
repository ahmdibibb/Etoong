import '../models/financial_report.dart';
import '../models/report_filter.dart';
import '../utils/date_format.dart';

/// Label periode & nama berkas yang dipakai bersama oleh layar Laporan, PDF,
/// dan Excel.
///
/// Sebelumnya label periode ditulis ulang di tiap permukaan ekspor sehingga
/// judul PDF dan nama berkas Excel bisa menyebut rentang yang berbeda dari
/// yang sedang tampil di layar. Satu sumber di sini mencegah itu.
class ReportLabels {
  ReportLabels._();

  /// Judul laporan sesuai periode.
  static String periodTitle(ReportFilterState filter) {
    switch (filter.period) {
      case ReportPeriod.daily:
        return 'Laporan Keuangan Harian';
      case ReportPeriod.weekly:
        return 'Laporan Keuangan Mingguan';
      case ReportPeriod.monthly:
        return 'Laporan Keuangan Bulanan';
      case ReportPeriod.custom:
        return 'Laporan Keuangan';
    }
  }

  /// Rentang tanggal yang tercetak di header laporan.
  static String periodRange(ReportFilterState filter) {
    final range = resolveReportRange(filter);
    if (range.start == range.end) {
      return AppDateFormat.dateLongId.format(range.start);
    }
    return '${AppDateFormat.dateShortId.format(range.start)} - '
        '${AppDateFormat.dateShortId.format(range.end)}';
  }

  /// Nama berkas tanpa ekstensi, memuat periode dan cakupan.
  static String fileStem(ReportFilterState filter, {String? storeLabel}) {
    final range = resolveReportRange(filter);
    final start = AppDateFormat.compactDate.format(range.start);
    final end = AppDateFormat.compactDate.format(range.end);
    final scope = filter.scope == ReportScope.organization
        ? 'SemuaCabang'
        : 'Cabang';
    final period = start == end ? start : '${start}_$end';
    return 'Laporan_Etoong_${scope}_$period';
  }
}
