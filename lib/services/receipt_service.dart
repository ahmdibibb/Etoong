import 'package:flutter/material.dart';
import '../models/transaction.dart';
import '../providers/settings_provider.dart';
import 'receipt/receipt_preview.dart';
import 'receipt/receipt_pdf_printer.dart';

/// Service responsible for all receipt operations:
/// - Showing the receipt preview dialog for Pembayaran, Tagihan, or Dapur
/// - Generating PDF receipts for system printing
/// - Sharing PDF receipts via native device share sheet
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

  /// Shares receipt as PDF via native device share sheet.
  static Future<void> shareReceiptPdf(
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
    await ReceiptPdfPrinter.shareReceiptPdf(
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
