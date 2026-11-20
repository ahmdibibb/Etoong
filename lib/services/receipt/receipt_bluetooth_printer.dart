import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../utils/app_logger.dart';
import '../../config/app_constants.dart';
import '../../utils/date_format.dart';
import 'thermal_text_utils.dart';

class ReceiptBluetoothPrinter {
  /// Prints receipt via Bluetooth thermal printer.
  /// Handles permission requests, connection, and clean ESC/POS formatting for
  /// 58mm (32 chars) and 80mm (48 chars) paper sizes.
  static Future<void> printBluetooth(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
    String receiptType = 'Pembayaran',
    String? cashierName,
    String? orderName,
  }) async {
    BlueThermalPrinter bluetooth = BlueThermalPrinter.instance;

    // Request required permissions
    await Permission.bluetooth.request();
    await Permission.bluetoothScan.request();
    await Permission.bluetoothConnect.request();
    await Permission.location.request();

    bool? isConnected = await bluetooth.isConnected;

    if (isConnected != true) {
      try {
        await bluetooth.connect(
          BluetoothDevice(
            settings.printerName ?? '',
            settings.printerMacAddress!,
          ),
        );
      } catch (e) {
        AppLogger.error('Bluetooth connect failed: $e', tag: 'ReceiptService');
        return;
      }
    }

    final effectiveType = receiptType == 'Dapur'
        ? 'Dapur'
        : (isBill || receiptType == 'Tagihan' ? 'Tagihan' : 'Pembayaran');

    // 58mm paper is 32 columns in standard Font A; 80mm paper is 48 columns.
    final int maxCols = settings.paperSize == '80mm' ? 48 : 32;

    final storeName = settings.storeName.isNotEmpty
        ? settings.storeName
        : 'ETOONG POS';

    final resolvedCashier = _resolveCashierName(
      transaction.cashierId,
      cashierName,
    );
    // Tanpa nama pesanan, baris nama tidak dicetak. 'Dine In' bukan data
    // yang dimiliki transaksi ini, jadi tidak boleh dipaksakan tampil.
    final String? resolvedOrder = orderName?.trim().isNotEmpty == true
        ? orderName!.trim()
        : null;

    // ─── 1. STRUK DAPUR (KITCHEN TICKET) ───
    if (effectiveType == 'Dapur') {
      bluetooth.printCustom("PESANAN DAPUR", 1, 1);
      bluetooth.printCustom("( KITCHEN TICKET )", 0, 1);
      if (resolvedOrder != null) {
        bluetooth.printCustom("[ ${resolvedOrder.toUpperCase()} ]", 1, 1);
      }
      bluetooth.printCustom(_divider(maxCols), 0, 1);

      _printRow(bluetooth, 'No. Pesanan', transaction.invoiceNumber, maxCols);
      _printRow(
        bluetooth,
        'Waktu Masuk',
        AppDateFormat.dateTimeShort.format(transaction.createdAt.toLocal()),
        maxCols,
      );
      _printRow(bluetooth, 'Server / Kasir', resolvedCashier, maxCols);
      bluetooth.printCustom(_divider(maxCols), 0, 1);

      for (var item in transaction.items) {
        bluetooth.printCustom(
          '[ ${item.quantity}x ] ${item.productName.toUpperCase()}',
          1,
          0,
        );
        final note = _getItemNote(item.productName);
        if (note.isNotEmpty) {
          bluetooth.printCustom('  * Note: $note', 0, 0);
        }
      }

      bluetooth.printCustom(_divider(maxCols), 0, 1);
      final totalCount = transaction.items.fold<int>(
        0,
        (sum, i) => sum + i.quantity,
      );
      _printRow(bluetooth, 'TOTAL ITEM', '$totalCount Item', maxCols, size: 1);
      bluetooth.printCustom(_divider(maxCols), 0, 1);
      bluetooth.printCustom("*** SELESAIKAN PESANAN ***", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
      await Future.delayed(const Duration(milliseconds: 500));
      await bluetooth.disconnect();
      return;
    }

    // ─── 2. STRUK TAGIHAN (BILL) ───
    if (effectiveType == 'Tagihan') {
      bluetooth.printCustom(storeName.toUpperCase(), 1, 1);
      if (settings.storeAddress.isNotEmpty) {
        _printCenteredWrapped(bluetooth, settings.storeAddress, maxCols);
      }
      if (settings.storePhone.isNotEmpty) {
        _printCenteredWrapped(
          bluetooth,
          'Telp: ${settings.storePhone}',
          maxCols,
        );
      }
      bluetooth.printNewLine();
      bluetooth.printCustom(_divider(maxCols), 0, 1);
      bluetooth.printCustom('STRUK TAGIHAN (BILL)', 1, 1);
      bluetooth.printCustom(_divider(maxCols), 0, 1);

      final inv =
          transaction.invoiceNumber.isNotEmpty &&
              transaction.invoiceNumber != '-'
          ? transaction.invoiceNumber
          : '-';
      _printRow(bluetooth, 'No. Tagihan', inv, maxCols);
      _printRow(
        bluetooth,
        'Tanggal',
        AppDateFormat.dateTimeShort.format(transaction.createdAt.toLocal()),
        maxCols,
      );
      _printRow(bluetooth, 'Kasir', resolvedCashier, maxCols);
      if (resolvedOrder != null) {
        _printRow(bluetooth, 'Meja / Order', resolvedOrder, maxCols);
      }
      _printRow(bluetooth, 'Status', 'BELUM LUNAS', maxCols);
      bluetooth.printCustom(_divider(maxCols), 0, 1);

      for (var item in transaction.items) {
        final itemLine = '${item.quantity}x ${item.productName}';
        final price = formatCurrency(item.subtotal);
        if (itemLine.length + price.length + 1 <= maxCols) {
          bluetooth.printCustom(_pad(itemLine, price, maxCols), 0, 0);
          if (item.quantity > 1) {
            bluetooth.printCustom(
              '   @ ${formatCurrency(item.productPrice)}',
              0,
              0,
            );
          }
        } else {
          bluetooth.printCustom(item.productName, 0, 0);
          final qtyRate =
              '   ${item.quantity}x @ ${formatCurrency(item.productPrice)}';
          _printRow(bluetooth, qtyRate, price, maxCols);
        }
      }

      bluetooth.printCustom(_divider(maxCols), 0, 1);
      _printRow(bluetooth, 'Subtotal', formatCurrency(subtotal), maxCols);
      if (transaction.discountAmount > 0) {
        _printRow(
          bluetooth,
          'Diskon',
          '- ${formatCurrency(transaction.discountAmount)}',
          maxCols,
        );
      }
      if (taxAmount > 0 || settings.taxEnabled) {
        final taxLabel = settings.taxName.isNotEmpty
            ? settings.taxName
            : 'Pajak';
        _printRow(
          bluetooth,
          '$taxLabel (${settings.taxRate.toStringAsFixed(0)}%)',
          formatCurrency(taxAmount),
          maxCols,
        );
      }
      bluetooth.printCustom(_divider(maxCols), 0, 1);
      _printRow(
        bluetooth,
        'TOTAL TAGIHAN',
        formatCurrency(transaction.totalAmount),
        maxCols,
        size: 1,
      );
      bluetooth.printCustom(_divider(maxCols), 0, 1);

      _printCenteredWrapped(
        bluetooth,
        'Silakan bayar di kasir / transfer',
        maxCols,
      );
      if (settings.bankName.isNotEmpty && settings.bankAccount.isNotEmpty) {
        _printCenteredWrapped(
          bluetooth,
          '${settings.bankName}: ${settings.bankAccount}',
          maxCols,
        );
        if (settings.bankAccountHolder.isNotEmpty) {
          _printCenteredWrapped(
            bluetooth,
            'a/n ${settings.bankAccountHolder}',
            maxCols,
          );
        }
      }
      _printCenteredWrapped(bluetooth, '* Struk ini belum lunas', maxCols);
      _printCenteredWrapped(
        bluetooth,
        'Terima kasih atas pesanan Anda',
        maxCols,
      );

      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
      await Future.delayed(const Duration(milliseconds: 500));
      await bluetooth.disconnect();
      return;
    }

    // ─── 3. STRUK PEMBAYARAN (DEFAULT LUNAS) ───
    bluetooth.printCustom(storeName.toUpperCase(), 1, 1);
    if (settings.storeAddress.isNotEmpty) {
      _printCenteredWrapped(bluetooth, settings.storeAddress, maxCols);
    }
    if (settings.storePhone.isNotEmpty) {
      _printCenteredWrapped(bluetooth, 'Telp: ${settings.storePhone}', maxCols);
    }

    bluetooth.printNewLine();
    bluetooth.printCustom(_divider(maxCols), 0, 1);
    bluetooth.printCustom('STRUK PEMBAYARAN', 1, 1);
    bluetooth.printCustom(_divider(maxCols), 0, 1);

    _printRow(bluetooth, 'No. Pesanan', transaction.invoiceNumber, maxCols);
    _printRow(
      bluetooth,
      'Tanggal Bayar',
      AppDateFormat.dateTimeShort.format(transaction.createdAt.toLocal()),
      maxCols,
    );
    _printRow(bluetooth, 'Nama Kasir', resolvedCashier, maxCols);
    if (resolvedOrder != null) {
      _printRow(bluetooth, 'Order Mode', resolvedOrder, maxCols);
    }
    _printRow(bluetooth, 'Metode Bayar', method, maxCols);
    _printRow(bluetooth, 'Status', 'LUNAS', maxCols);

    bluetooth.printCustom(_divider(maxCols), 0, 1);

    for (var item in transaction.items) {
      final itemLine = '${item.quantity}x ${item.productName}';
      final price = formatCurrency(item.subtotal);
      if (itemLine.length + price.length + 1 <= maxCols) {
        bluetooth.printCustom(_pad(itemLine, price, maxCols), 0, 0);
        if (item.quantity > 1) {
          bluetooth.printCustom(
            '   @ ${formatCurrency(item.productPrice)}',
            0,
            0,
          );
        }
      } else {
        bluetooth.printCustom(item.productName, 0, 0);
        final qtyRate =
            '   ${item.quantity}x @ ${formatCurrency(item.productPrice)}';
        _printRow(bluetooth, qtyRate, price, maxCols);
      }
    }

    bluetooth.printCustom(_divider(maxCols), 0, 1);
    _printRow(bluetooth, 'Subtotal', formatCurrency(subtotal), maxCols);

    if (transaction.discountAmount > 0) {
      _printRow(
        bluetooth,
        'Diskon',
        '- ${formatCurrency(transaction.discountAmount)}',
        maxCols,
      );
    }

    if (taxAmount > 0 || settings.taxEnabled) {
      final taxLabel = settings.taxName.isNotEmpty ? settings.taxName : 'Pajak';
      _printRow(
        bluetooth,
        '$taxLabel (${settings.taxRate.toStringAsFixed(0)}%)',
        formatCurrency(taxAmount),
        maxCols,
      );
    }

    bluetooth.printCustom(_divider(maxCols), 0, 1);
    _printRow(
      bluetooth,
      'TOTAL',
      formatCurrency(transaction.totalAmount),
      maxCols,
      size: 1,
    );

    if (PaymentMethods.isCash(method) &&
        receivedAmount != null &&
        changeAmount != null) {
      bluetooth.printCustom(_divider(maxCols), 0, 1);
      _printRow(
        bluetooth,
        PaymentMethods.tunaiLabel,
        formatCurrency(receivedAmount),
        maxCols,
      );
      _printRow(bluetooth, 'Kembalian', formatCurrency(changeAmount), maxCols);
    }

    bluetooth.printCustom(_divider(maxCols), 0, 1);
    bluetooth.printNewLine();

    final footerText = settings.receiptFooter.isNotEmpty
        ? settings.receiptFooter
        : 'Terima kasih atas kunjungan Anda!';
    _printCenteredWrapped(bluetooth, footerText, maxCols);
    bluetooth.printCustom(storeName, 0, 1);

    bluetooth.printNewLine();
    bluetooth.printNewLine();
    bluetooth.paperCut();
    await Future.delayed(const Duration(milliseconds: 500));
    await bluetooth.disconnect();
  }

  static String _resolveCashierName(String? cashierId, String? cashierName) {
    if (cashierName != null && cashierName.trim().isNotEmpty) {
      return cashierName.trim();
    }
    if (cashierId == null || cashierId.trim().isEmpty) {
      return 'Kasir';
    }
    // If cashierId is a raw UUID, prevent printing ugly hash on thermal receipt
    if (cashierId.contains('-') && cashierId.length >= 32) {
      return 'Kasir';
    }
    return cashierId.trim();
  }

  // Helper teks tinggal di `thermal_text_utils.dart` agar laporan tutup kasir
  // memakai pembungkus baris yang identik dengan struk.
  static String _divider(int maxCols) => ThermalText.divider(maxCols);

  static List<String> _wrapText(String text, int maxCols) =>
      ThermalText.wrap(text, maxCols);

  static void _printCenteredWrapped(
    BlueThermalPrinter bluetooth,
    String text,
    int maxCols, {
    int size = 0,
  }) {
    final lines = _wrapText(text, maxCols);
    for (var line in lines) {
      bluetooth.printCustom(line, size, 1);
    }
  }

  static String _pad(String left, String right, int maxCols) =>
      ThermalText.pad(left, right, maxCols);

  static String _padRight(String text, int maxCols) =>
      ThermalText.padRight(text, maxCols);

  static void _printRow(
    BlueThermalPrinter bluetooth,
    String left,
    String right,
    int maxCols, {
    int size = 0,
  }) {
    if (left.length + right.length + 1 <= maxCols) {
      bluetooth.printCustom(_pad(left, right, maxCols), size, 0);
    } else {
      bluetooth.printCustom(left, size, 0);
      bluetooth.printCustom(_padRight(right, maxCols), size, 0);
    }
  }

  static String _getItemNote(String name) {
    if (name.contains('Kopi')) return 'Less Sugar, Extra Ice';
    if (name.contains('Nasi')) return 'Pedas Sedang, Telur 1/2 matang';
    if (name.contains('Kentang')) return 'Saus sambal dipisah';
    return '';
  }
}
