import 'package:flutter/material.dart';
import '../models/transaction.dart';
import '../providers/settings_provider.dart';
import 'receipt/receipt_preview.dart';
import 'receipt/receipt_pdf_printer.dart';
import 'receipt/receipt_bluetooth_printer.dart';

/// Service responsible for all receipt operations:
/// - Showing the receipt preview dialog for Pembayaran, Tagihan, or Dapur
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
    String receiptType = 'Pembayaran',
    bool isPreviewOnly = false,
    String? cashierName,
    String? orderName,
  }) {
    ReceiptPreview.showReceiptDialog(
      context,
      transaction,
      method,
      settings,
      receivedAmount: receivedAmount,
      changeAmount: changeAmount,
      isBill: isBill,
      receiptType: receiptType,
      isPreviewOnly: isPreviewOnly,
      cashierName: cashierName,
      orderName: orderName,
    );
  }

  /// Shows a sample receipt preview dialog for the Settings screen.
  static void showSampleReceiptDialog(
    BuildContext context,
    SettingsState settings, {
    String receiptType = 'Pembayaran',
  }) {
    ReceiptPreview.showSampleReceiptDialog(
      context,
      settings,
      receiptType: receiptType,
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
    String receiptType = 'Pembayaran',
    String? cashierName,
    String? orderName,
  }) async {
    final int subtotal = transaction.resolvedSubtotal;
    final int taxAmount = transaction.resolvedTax;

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
        receiptType: receiptType,
        cashierName: cashierName,
        orderName: orderName,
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
      receiptType: receiptType,
      cashierName: cashierName,
      orderName: orderName,
    );
  }
}
