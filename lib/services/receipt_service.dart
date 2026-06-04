import 'package:flutter/material.dart';
import '../models/transaction.dart';
import '../providers/settings_provider.dart';
import 'receipt/receipt_preview.dart';
import 'receipt/receipt_pdf_printer.dart';
import 'receipt/receipt_bluetooth_printer.dart';

/// Service responsible for all receipt operations:
/// - Showing the receipt preview dialog
/// - Generating PDF receipts for system printing
/// - Printing via Bluetooth thermal printer
class ReceiptService {
  /// Shows a full-screen receipt preview dialog with print/done actions.
  static void showReceiptDialog(
    BuildContext context,
    Transaction transaction,
    String method,
    SettingsState settings, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) {
    ReceiptPreview.showReceiptDialog(
      context,
      transaction,
      method,
      settings,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
    );
  }

  /// Routes to Bluetooth or system PDF printing based on settings.
  static Future<void> printReceipt(
    Transaction transaction,
    SettingsState settings,
    String method, {
    int? receivedAmount,
    int? changeAmount,
    bool isBill = false,
  }) async {
    final int subtotal =
        transaction.items.fold<int>(0, (sum, item) => sum + item.subtotal);
    final int taxAmount = transaction.totalAmount - subtotal;

    // Route to Bluetooth if configured
    if (settings.printerMacAddress != null &&
        settings.printerMacAddress!.isNotEmpty) {
      await ReceiptBluetoothPrinter.printBluetooth(
        transaction,
        settings,
        method,
        subtotal,
        taxAmount,
        receivedAmount: receivedAmount,
        changeAmount: changeAmount,
        isBill: isBill,
      );
      return;
    }

    // Fallback: system PDF print dialog
    await ReceiptPdfPrinter.printPdf(
      transaction,
      settings,
      method,
      subtotal,
      taxAmount,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
    );
  }
}
