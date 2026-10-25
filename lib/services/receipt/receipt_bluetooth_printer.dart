import 'package:intl/intl.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../utils/app_logger.dart';

class ReceiptBluetoothPrinter {
  /// Prints receipt via Bluetooth thermal printer.
  /// Handles permission requests, connection, and ESC/POS formatting for
  /// Pembayaran, Tagihan, and Dapur receipts.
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

    String storeName = settings.storeName.isNotEmpty
        ? settings.storeName
        : 'KOPRAS POS';

    // ─── 1. STRUK DAPUR (KITCHEN TICKET) ───
    if (effectiveType == 'Dapur') {
      bluetooth.printCustom("PESANAN DAPUR", 2, 1);
      bluetooth.printCustom("( KITCHEN TICKET )", 1, 1);
      bluetooth.printCustom("[ MEJA #04 - DINE IN ]", 2, 1);
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom(
        _pad('No. Pesanan', transaction.invoiceNumber),
        0,
        0,
      );
      bluetooth.printCustom(
        _pad(
          'Waktu Masuk',
          DateFormat('HH:mm:ss WIB').format(transaction.createdAt.toLocal()),
        ),
        0,
        0,
      );
      bluetooth.printCustom(
        _pad('Server', transaction.cashierId ?? 'Kasir 1'),
        0,
        0,
      );
      bluetooth.printCustom("--------------------------------", 0, 1);

      for (var item in transaction.items) {
        bluetooth.printCustom(
          '[ ${item.quantity}x ] ${item.productName}',
          1,
          0,
        );
        final note = _getItemNote(item.productName);
        if (note.isNotEmpty) {
          bluetooth.printCustom('  * Note: $note', 0, 0);
        }
      }

      bluetooth.printCustom("--------------------------------", 0, 1);
      final totalCount = transaction.items.fold<int>(
        0,
        (sum, i) => sum + i.quantity,
      );
      bluetooth.printCustom(_pad('TOTAL ITEM', '$totalCount Item'), 1, 0);
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom("*** SELESAIKAN PESANAN ***", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
      await bluetooth.disconnect();
      return;
    }

    // ─── 2. STRUK TAGIHAN (BILL) ───
    if (effectiveType == 'Tagihan') {
      bluetooth.printCustom(storeName, 2, 1);
      if (settings.storeAddress.isNotEmpty) {
        bluetooth.printCustom(settings.storeAddress, 0, 1);
      }
      if (settings.storePhone.isNotEmpty) {
        bluetooth.printCustom(settings.storePhone, 0, 1);
      }
      bluetooth.printNewLine();
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom('BILL TAGIHAN', 1, 1);
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom(
        _pad('No. Tagihan', transaction.invoiceNumber),
        0,
        0,
      );
      bluetooth.printCustom(
        _pad(
          'Tanggal',
          DateFormat(
            'dd MMM yyyy, HH:mm',
          ).format(transaction.createdAt.toLocal()),
        ),
        0,
        0,
      );
      bluetooth.printCustom(_pad('Meja / Order', 'Dine In #04'), 0, 0);
      bluetooth.printCustom(
        _pad('Kasir', transaction.cashierId ?? 'Kasir Utama'),
        0,
        0,
      );
      bluetooth.printCustom("--------------------------------", 0, 1);

      for (var item in transaction.items) {
        final itemLine = '${item.quantity}x ${item.productName}';
        final price = formatCurrency(item.subtotal);
        if (itemLine.length + price.length > 30) {
          bluetooth.printCustom(itemLine, 0, 0);
          bluetooth.printCustom(_padRight(price), 0, 2);
        } else {
          bluetooth.printCustom(_pad(itemLine, price), 0, 0);
        }
      }

      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom(_pad('Subtotal', formatCurrency(subtotal)), 0, 0);
      if (taxAmount > 0) {
        bluetooth.printCustom(
          _pad(
            'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
            formatCurrency(taxAmount),
          ),
          0,
          0,
        );
      }
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom(
        _pad('TOTAL TAGIHAN', formatCurrency(transaction.totalAmount)),
        2,
        0,
      );
      bluetooth.printCustom("--------------------------------", 0, 1);
      bluetooth.printCustom("Silakan bayar di kasir / transfer", 0, 1);
      if (settings.bankName.isNotEmpty && settings.bankAccount.isNotEmpty) {
        bluetooth.printCustom(
          "${settings.bankName}: ${settings.bankAccount}",
          0,
          1,
        );
        if (settings.bankAccountHolder.isNotEmpty) {
          bluetooth.printCustom("a/n ${settings.bankAccountHolder}", 0, 1);
        }
      }
      bluetooth.printCustom("Terima kasih atas pesanan Anda", 0, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
      await bluetooth.disconnect();
      return;
    }

    // ─── 3. STRUK PEMBAYARAN (DEFAULT LUNAS) ───
    bluetooth.printCustom(storeName, 2, 1);
    if (settings.storeAddress.isNotEmpty) {
      bluetooth.printCustom(settings.storeAddress, 0, 1);
    }
    if (settings.storePhone.isNotEmpty) {
      bluetooth.printCustom(settings.storePhone, 0, 1);
    }

    bluetooth.printNewLine();
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom('STRUK PEMBAYARAN', 1, 1);
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(_pad('Metode Pembayaran', method), 0, 0);
    bluetooth.printCustom(_pad('No. Pesanan', transaction.invoiceNumber), 0, 0);
    bluetooth.printCustom(
      _pad(
        'Tanggal Bayar',
        DateFormat(
          'dd MMM yyyy, HH:mm',
        ).format(transaction.createdAt.toLocal()),
      ),
      0,
      0,
    );
    bluetooth.printCustom(
      _pad('Nama Kasir', transaction.cashierId ?? 'Kasir'),
      0,
      0,
    );

    bluetooth.printCustom("--------------------------------", 0, 1);

    for (var item in transaction.items) {
      final itemLine = '${item.quantity}x ${item.productName}';
      final price = formatCurrency(item.subtotal);

      if (itemLine.length + price.length > 30) {
        bluetooth.printCustom(itemLine, 0, 0);
        bluetooth.printCustom(_padRight(price), 0, 2);
      } else {
        bluetooth.printCustom(_pad(itemLine, price), 0, 0);
      }
    }

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(_pad('Subtotal', formatCurrency(subtotal)), 1, 0);

    if (transaction.discountAmount > 0) {
      bluetooth.printCustom(
        _pad('Diskon', '- ${formatCurrency(transaction.discountAmount)}'),
        1,
        0,
      );
    }

    if (taxAmount > 0 || settings.taxEnabled) {
      bluetooth.printCustom(
        _pad(
          taxAmount > 0
              ? 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)'
              : 'Pajak',
          formatCurrency(taxAmount),
        ),
        1,
        0,
      );
    }

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(
      _pad('TOTAL', formatCurrency(transaction.totalAmount)),
      2,
      0,
    );

    if (method == 'Tunai' && receivedAmount != null && changeAmount != null) {
      bluetooth.printNewLine();
      bluetooth.printCustom(
        _pad('Tunai', formatCurrency(receivedAmount)),
        0,
        0,
      );
      bluetooth.printCustom(
        _pad('Kembalian', formatCurrency(changeAmount)),
        0,
        0,
      );
    }

    bluetooth.printNewLine();
    bluetooth.printCustom(
      settings.receiptFooter.isNotEmpty
          ? settings.receiptFooter
          : "Terima kasih atas kunjungan Anda!",
      0,
      1,
    );
    bluetooth.printCustom(storeName, 1, 1);
    bluetooth.printNewLine();
    bluetooth.printNewLine();
    bluetooth.paperCut();

    await bluetooth.disconnect();
  }

  static String _getItemNote(String name) {
    if (name.contains('Kopi')) return 'Less Sugar, Extra Ice';
    if (name.contains('Nasi')) return 'Pedas Sedang, Telur 1/2 matang';
    if (name.contains('Kentang')) return 'Saus sambal dipisah';
    return '';
  }

  /// Pads a left-right label pair to fill 32-char thermal printer width.
  static String _pad(String left, String right) {
    int space = 32 - left.length - right.length;
    if (space > 0) return left + (' ' * space) + right;
    return '$left $right';
  }

  /// Right-aligns text for 32-char thermal printer width.
  static String _padRight(String text) {
    int space = 32 - text.length;
    if (space > 0) return (' ' * space) + text;
    return text;
  }
}
