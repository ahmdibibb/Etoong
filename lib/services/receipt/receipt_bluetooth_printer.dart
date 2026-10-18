import 'package:intl/intl.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../utils/currency_formatter.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../utils/app_logger.dart';

class ReceiptBluetoothPrinter {
  /// Prints receipt via Bluetooth thermal printer.
  /// Handles permission requests, connection, and ESC/POS formatting.
  static Future<void> printBluetooth(
    Transaction transaction,
    SettingsState settings,
    String method,
    int subtotal,
    int taxAmount, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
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

    String storeName = settings.storeName.isNotEmpty
        ? settings.storeName
        : 'Etoong';

    bluetooth.printCustom(storeName, 2, 1);
    if (settings.storeAddress.isNotEmpty) {
      bluetooth.printCustom(settings.storeAddress, 0, 1);
    }
    if (settings.storePhone.isNotEmpty) {
      bluetooth.printCustom(settings.storePhone, 0, 1);
    }

    bluetooth.printNewLine();
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(isBill ? 'BILL TAGIHAN' : 'STRUK PEMBAYARAN', 1, 1);
    bluetooth.printCustom("--------------------------------", 0, 1);
    bluetooth.printCustom(
      _pad('Metode Pembayaran', isBill ? '-' : method),
      0,
      0,
    );
    bluetooth.printCustom(
      _pad('No. Pesanan', isBill ? '-' : transaction.invoiceNumber),
      0,
      0,
    );
    bluetooth.printCustom(
      _pad(
        isBill ? 'Tanggal Tagihan' : 'Tanggal Bayar',
        DateFormat(
          'dd MMM yyyy, HH:mm',
        ).format(transaction.createdAt.toLocal()),
      ),
      0,
      0,
    );
    bluetooth.printCustom(_pad('Nama Kasir', 'Kasir'), 0, 0);

    bluetooth.printCustom("--------------------------------", 0, 1);

    for (var item in transaction.items) {
      // Format: quantity x name (wrap if needed)
      final itemLine = '${item.quantity}x ${item.productName}';
      final price = formatCurrency(item.subtotal);

      // If line is too long, print name on separate line
      if (itemLine.length + price.length > 30) {
        bluetooth.printCustom(itemLine, 0, 0);
        bluetooth.printCustom(_padRight(price), 0, 2); // Right align price
      } else {
        bluetooth.printCustom(_pad(itemLine, price), 0, 0);
      }
    }

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(_pad('Subtotal', formatCurrency(subtotal)), 1, 0);

    // Discount (Phase 3)
    if (transaction.discountAmount > 0) {
      bluetooth.printCustom(
        _pad('Diskon', '- ${formatCurrency(transaction.discountAmount)}'),
        1,
        0,
      );
    }

    // Tax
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

    bluetooth.printCustom("--------------------------------", 0, 1);

    bluetooth.printCustom(
      _pad('Total', formatCurrency(transaction.totalAmount)),
      1,
      0,
    );

    if (!isBill &&
        method == 'Tunai' &&
        receivedAmount != null &&
        changeAmount != null) {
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
    bluetooth.printCustom("Terima kasih atas pembelian Anda", 0, 1);
    bluetooth.printCustom(storeName, 1, 1);
    bluetooth.printNewLine();
    bluetooth.printNewLine();
    bluetooth.paperCut();

    await bluetooth.disconnect();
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
