import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../features/cash_shift/models/shift_close_report.dart';
import '../../providers/settings_provider.dart';
import '../../utils/app_logger.dart';
import '../../utils/date_format.dart';
import 'thermal_text_utils.dart';

/// Cetak laporan tutup kasir ke printer thermal 58 mm / 80 mm.
///
/// Semua angka berasal dari `close_report` beku — printer tidak pernah
/// menghitung ulang. Bila printer tidak siap, fungsi ini mengembalikan `false`
/// dan **tidak** melempar: shift sudah tertutup di server, kegagalan cetak
/// tidak boleh membatalkan apa pun.
class ShiftCloseReportPrinter {
  ShiftCloseReportPrinter._();

  /// Hasil percobaan cetak, dipakai UI untuk menawarkan "Cetak ulang".
  static Future<bool> printBluetooth(
    ShiftCloseReport report,
    SettingsState settings, {
    PostCloseCorrectionsView? corrections,
  }) async {
    return _withPrinter(settings, (bluetooth, cols) async {
      _printHeader(bluetooth, cols, report);
      _printCash(bluetooth, cols, report);
      _printPayments(bluetooth, cols, report);
      _printExpenses(bluetooth, cols, report);
      _printMovements(bluetooth, cols, report);
      _printVoids(bluetooth, cols, report);
      _printSavedOrders(bluetooth, cols, report);
      if (corrections != null && !corrections.isEmpty) {
        _printCorrections(bluetooth, cols, corrections);
      }
      _printNotes(bluetooth, cols, report);
      _printFooter(bluetooth, cols, report);
    });
  }

  /// Cetak daftar barang/jasa terjual saja (kertas terpisah).
  static Future<bool> printItemsSoldBluetooth(
    ShiftCloseReport report,
    SettingsState settings,
  ) async {
    return _withPrinter(settings, (bluetooth, cols) async {
      final storeName = (report.shift.storeName ?? '').trim();
      if (storeName.isNotEmpty) {
        _centered(bluetooth, cols, storeName, size: 1);
      }
      _centered(bluetooth, cols, 'BARANG & JASA TERJUAL', size: 1);
      _centered(bluetooth, cols, 'Shift ${report.shift.shiftNumber}');
      _line(bluetooth, cols);

      if (report.itemsSold.isEmpty) {
        bluetooth.printCustom('Belum ada barang terjual', 0, 1);
      } else {
        for (final line in report.itemsSold.lines) {
          final label =
              '${line.productName}${line.isService ? ' (jasa)' : ''}';
          final qty = '${line.quantity}x';
          for (final row in ThermalText.row(
            label,
            '$qty ${ThermalText.money(line.subtotal)}',
            cols,
          )) {
            bluetooth.printCustom(row, 0, 0);
          }
        }
        _line(bluetooth, cols);
        for (final row in ThermalText.row(
          'Total ${report.itemsSold.totalQuantity} item',
          ThermalText.money(report.itemsSold.totalSubtotal),
          cols,
        )) {
          bluetooth.printCustom(row, 1, 0);
        }
      }
      _line(bluetooth, cols);
      bluetooth.printCustom(
        'Dicetak ${AppDateFormat.dateTimeShortId.format(DateTime.now())}',
        0,
        1,
      );
    });
  }

  // ── Bagian laporan ────────────────────────────────────────────────────────

  static void _printHeader(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    final shift = report.shift;
    final storeName = (shift.storeName ?? '').trim();
    _centered(
      bluetooth,
      cols,
      storeName.isEmpty ? 'ETOONG POS' : storeName,
      size: 1,
    );
    if ((shift.storeAddress ?? '').isNotEmpty) {
      _centered(bluetooth, cols, shift.storeAddress!);
    }
    if ((shift.storePhone ?? '').isNotEmpty) {
      _centered(bluetooth, cols, 'Telp: ${shift.storePhone}');
    }
    _centered(bluetooth, cols, 'LAPORAN TUTUP KASIR', size: 1);
    _line(bluetooth, cols);

    _row(bluetooth, cols, 'No. Shift', shift.shiftNumber);
    if ((shift.registerName ?? '').isNotEmpty) {
      _row(bluetooth, cols, 'Register', shift.registerName!);
    }
    _row(bluetooth, cols, 'Kasir', shift.openedByName ?? '-');
    if ((shift.closedByName ?? '').isNotEmpty) {
      _row(bluetooth, cols, 'Ditutup oleh', shift.closedByName!);
    }
    if (shift.openedAt != null) {
      _row(
        bluetooth,
        cols,
        'Buka',
        AppDateFormat.dateTimeShortId.format(shift.openedAt!),
      );
    }
    if (shift.closedAt != null) {
      _row(
        bluetooth,
        cols,
        'Tutup',
        AppDateFormat.dateTimeShortId.format(shift.closedAt!),
      );
    }
    _line(bluetooth, cols);
  }

  static void _printCash(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    final cash = report.cash;
    _row(bluetooth, cols, 'Modal awal', ThermalText.money(cash.openingCash));
    _row(bluetooth, cols, 'Penjualan tunai', ThermalText.money(cash.cashSales));
    _row(bluetooth, cols, 'Kas masuk', ThermalText.money(cash.cashInTotal));
    _row(bluetooth, cols, 'Kas keluar', ThermalText.money(cash.cashOutTotal));
    if (cash.priorShiftVoidCash > 0) {
      _row(
        bluetooth,
        cols,
        'Void shift lain',
        ThermalText.money(cash.priorShiftVoidCash),
      );
    }
    _line(bluetooth, cols);
    _row(
      bluetooth,
      cols,
      'Kas seharusnya',
      ThermalText.money(cash.expectedCash),
      bold: true,
    );
    _row(
      bluetooth,
      cols,
      'Kas dihitung',
      ThermalText.money(cash.closingCash),
      bold: true,
    );
    _row(
      bluetooth,
      cols,
      'Selisih',
      ThermalText.money(cash.cashDifference),
      bold: true,
    );
    if (cash.hasDifference && (cash.differenceReason ?? '').isNotEmpty) {
      for (final line in ThermalText.wrap(
        'Alasan: ${cash.differenceReason}',
        cols,
      )) {
        bluetooth.printCustom(line, 0, 0);
      }
    }
  }

  static void _printPayments(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    _line(bluetooth, cols);
    bluetooth.printCustom('PENDAPATAN', 1, 0);
    for (final method in report.payments.methods) {
      _row(
        bluetooth,
        cols,
        '${method.method} (${method.count}x)',
        ThermalText.money(method.gross),
      );
    }
    _row(
      bluetooth,
      cols,
      'Pajak',
      ThermalText.money(report.payments.totalTax),
    );
  }

  static void _printExpenses(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    _line(bluetooth, cols);
    bluetooth.printCustom('PENGELUARAN', 1, 0);
    _row(
      bluetooth,
      cols,
      'Dana laci',
      ThermalText.money(report.expenses.drawerTotal),
    );
    _row(
      bluetooth,
      cols,
      'Non-laci',
      ThermalText.money(report.expenses.nonDrawerTotal),
    );
    for (final item in report.expenses.items) {
      final label =
          '- ${item.category ?? 'Tanpa kategori'}'
          '${(item.description ?? '').isEmpty ? '' : ': ${item.description}'}';
      for (final line in ThermalText.wrap(label, cols)) {
        bluetooth.printCustom(line, 0, 0);
      }
      for (final row in ThermalText.row(
        '',
        ThermalText.money(item.amount),
        cols,
      )) {
        bluetooth.printCustom(row, 0, 0);
      }
    }
  }

  static void _printMovements(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    if (report.cashMovements.isEmpty) return;
    _line(bluetooth, cols);
    bluetooth.printCustom('KAS MASUK / KELUAR', 1, 0);
    for (final movement in report.cashMovements) {
      final label =
          '${movement.isCashIn ? 'Masuk' : 'Keluar'}'
          '${(movement.reason ?? '').isEmpty ? '' : ': ${movement.reason}'}';
      for (final line in ThermalText.wrap(label, cols)) {
        bluetooth.printCustom(line, 0, 0);
      }
      for (final row in ThermalText.row(
        '',
        ThermalText.money(movement.amount),
        cols,
      )) {
        bluetooth.printCustom(row, 0, 0);
      }
    }
  }

  static void _printVoids(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    _line(bluetooth, cols);
    bluetooth.printCustom('PEMBATALAN', 1, 0);
    _row(
      bluetooth,
      cols,
      'Tunai dibatalkan',
      ThermalText.money(report.voids.voidedCashTotal),
    );
    _row(
      bluetooth,
      cols,
      'Dari shift lain',
      ThermalText.money(report.voids.priorShiftVoidCash),
    );
    for (final item in report.voids.items) {
      final label =
          '- ${item.invoiceNumber}'
          '${item.carried ? ' (shift lain)' : ''}';
      for (final line in ThermalText.wrap(label, cols)) {
        bluetooth.printCustom(line, 0, 0);
      }
      for (final row in ThermalText.row(
        '',
        ThermalText.money(item.totalAmount),
        cols,
      )) {
        bluetooth.printCustom(row, 0, 0);
      }
    }
  }

  static void _printSavedOrders(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    _line(bluetooth, cols);
    _row(
      bluetooth,
      cols,
      'Transaksi selesai',
      '${report.cash.transactionCount}',
    );
    _row(
      bluetooth,
      cols,
      'Pesanan tersimpan',
      '${report.savedOrders.syncedCount}',
    );
    if (report.savedOrders.hasOrders) {
      _row(
        bluetooth,
        cols,
        'Nilai pesanan',
        ThermalText.money(report.savedOrders.syncedTotal),
      );
    }
  }

  static void _printCorrections(
    BlueThermalPrinter bluetooth,
    int cols,
    PostCloseCorrectionsView corrections,
  ) {
    _line(bluetooth, cols);
    bluetooth.printCustom('KOREKSI SETELAH TUTUP', 1, 0);
    for (final line in ThermalText.wrap(
      'Tidak mengubah laporan beku di atas.',
      cols,
    )) {
      bluetooth.printCustom(line, 0, 0);
    }
    for (final item in corrections.items) {
      final label =
          '- ${item.typeLabel}'
          '${(item.reason ?? '').isEmpty ? '' : ': ${item.reason}'}';
      for (final line in ThermalText.wrap(label, cols)) {
        bluetooth.printCustom(line, 0, 0);
      }
      for (final row in ThermalText.row(
        '',
        ThermalText.money(item.cashImpact),
        cols,
      )) {
        bluetooth.printCustom(row, 0, 0);
      }
    }
    _row(
      bluetooth,
      cols,
      'Efek kas koreksi',
      ThermalText.money(corrections.cashEffect),
      bold: true,
    );
  }

  static void _printNotes(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    if (report.notes.isEmpty) return;
    _line(bluetooth, cols);
    for (final note in report.notes) {
      for (final line in ThermalText.wrap(note, cols)) {
        bluetooth.printCustom(line, 0, 0);
      }
    }
  }

  static void _printFooter(
    BlueThermalPrinter bluetooth,
    int cols,
    ShiftCloseReport report,
  ) {
    _line(bluetooth, cols);
    final generated = report.generatedAt ?? DateTime.now();
    _centered(
      bluetooth,
      cols,
      'Dicetak ${AppDateFormat.dateTimeShortId.format(generated)}',
    );
    bluetooth.printNewLine();
    bluetooth.printNewLine();
  }

  // ── Primitif ──────────────────────────────────────────────────────────────

  static void _row(
    BlueThermalPrinter bluetooth,
    int cols,
    String left,
    String right, {
    bool bold = false,
  }) {
    for (final line in ThermalText.row(left, right, cols)) {
      bluetooth.printCustom(line, bold ? 1 : 0, 0);
    }
  }

  static void _centered(
    BlueThermalPrinter bluetooth,
    int cols,
    String text, {
    int size = 0,
  }) {
    for (final line in ThermalText.wrap(text, cols)) {
      bluetooth.printCustom(line, size, 1);
    }
  }

  static void _line(BlueThermalPrinter bluetooth, int cols) {
    bluetooth.printCustom(ThermalText.divider(cols), 0, 1);
  }

  /// Sambung printer, jalankan [body], lalu putuskan. `false` bila gagal.
  static Future<bool> _withPrinter(
    SettingsState settings,
    Future<void> Function(BlueThermalPrinter bluetooth, int cols) body,
  ) async {
    final mac = settings.printerMacAddress;
    if (mac == null || mac.trim().isEmpty) {
      AppLogger.info(
        'Cetak laporan tutup kasir dilewati: printer belum diatur',
        tag: 'ShiftCloseReportPrinter',
      );
      return false;
    }

    final bluetooth = BlueThermalPrinter.instance;
    try {
      await Permission.bluetooth.request();
      await Permission.bluetoothScan.request();
      await Permission.bluetoothConnect.request();
      await Permission.location.request();

      final isConnected = await bluetooth.isConnected;
      if (isConnected != true) {
        await bluetooth.connect(
          BluetoothDevice(settings.printerName ?? '', mac),
        );
      }

      await body(bluetooth, ThermalText.cols(settings.paperSize));

      await Future<void>.delayed(const Duration(milliseconds: 500));
      await bluetooth.disconnect();
      return true;
    } catch (e) {
      AppLogger.error(
        'Cetak laporan tutup kasir gagal: $e',
        tag: 'ShiftCloseReportPrinter',
      );
      return false;
    }
  }
}
