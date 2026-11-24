import 'package:flutter/material.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../config/app_constants.dart';
import 'preview/receipt_dapur_view.dart';
import 'preview/receipt_pembayaran_view.dart';
import 'preview/receipt_preview_header_bar.dart';
import 'preview/receipt_paper.dart';
import 'preview/receipt_preview_actions.dart';
import 'preview/receipt_preview_palette.dart';
import 'preview/receipt_printer_status_bar.dart';
import 'preview/receipt_tagihan_view.dart';
import 'preview/receipt_sample_data.dart';

class ReceiptPreview {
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
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ReceiptPreviewDialog(
        transaction: transaction,
        method: method,
        settings: settings,
        receivedAmount: receivedAmount,
        changeAmount: changeAmount,
        isBill: isBill,
        receiptType: receiptType,
        isPreviewOnly: isPreviewOnly,
        cashierName: cashierName,
        orderName: orderName,
      ),
    );
  }

  /// Shows a sample receipt preview dialog for the Settings screen.
  static void showSampleReceiptDialog(
    BuildContext context,
    SettingsState settings, {
    String receiptType = 'Pembayaran',
  }) {
    if (receiptType == 'Dapur') {
      showReceiptDialog(
        context,
        buildSampleDapurTransaction(),
        'Pesanan Dapur',
        settings,
        receiptType: 'Dapur',
        isPreviewOnly: true,
      );
      return;
    }

    if (receiptType == 'Tagihan') {
      showReceiptDialog(
        context,
        buildSampleTagihanTransaction(settings),
        'Belum Lunas',
        settings,
        isBill: true,
        receiptType: 'Tagihan',
        isPreviewOnly: true,
      );
      return;
    }

    // ─── Sample Struk Pembayaran (Lunas) ───
    final sampleTx = buildSamplePembayaranTransaction(settings);

    showReceiptDialog(
      context,
      sampleTx,
      PaymentMethods.tunaiLabel,
      settings,
      receivedAmount: 120000,
      changeAmount: (120000 - sampleTx.totalAmount).clamp(0, 1000000),
      isBill: false,
      receiptType: 'Pembayaran',
      isPreviewOnly: true,
    );
  }
}

class ReceiptPreviewDialog extends StatelessWidget {
  final Transaction transaction;
  final String method;
  final SettingsState settings;
  final int? receivedAmount;

  /// Selisih uang diterima dan total struk; nilai negatif berarti kurang bayar.
  final int? changeAmount;
  final bool isBill;
  final bool isPreviewOnly;
  final String receiptType;
  final String? cashierName;
  final String? orderName;

  const ReceiptPreviewDialog({
    super.key,
    required this.transaction,
    required this.method,
    required this.settings,
    this.receivedAmount,
    this.changeAmount,
    this.isBill = false,
    this.isPreviewOnly = false,
    this.receiptType = 'Pembayaran',
    this.cashierName,
    this.orderName,
  });

  String get _effectiveType {
    if (receiptType == 'Dapur') return 'Dapur';
    if (isBill || receiptType == 'Tagihan') return 'Tagihan';
    return 'Pembayaran';
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = transaction.resolvedSubtotal;
    final taxAmount = transaction.resolvedTax;
    final isPrinterConfigured =
        settings.printerMacAddress != null &&
        settings.printerMacAddress!.isNotEmpty;
    final totalItemCount = transaction.items.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );
    final effectiveType = _effectiveType;
    final hasCashShortfall =
        PaymentMethods.isCash(method) &&
        receivedAmount != null &&
        (changeAmount ?? 0) < 0;

    // Paper width constraints
    final double maxPaperWidth = settings.paperSize == '80mm' ? 410.0 : 350.0;

    // Header badge values
    final String statusBadge;
    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeTextColor;

    if (effectiveType == 'Dapur') {
      statusBadge = 'Pesanan Dapur';
      badgeBg = const Color(0xFFF8FAFC);
      badgeBorder = const Color(0xFFCBD5E1);
      badgeTextColor = ReceiptPreviewPalette.navy;
    } else if (effectiveType == 'Tagihan' || hasCashShortfall) {
      statusBadge = effectiveType == 'Tagihan' ? 'Belum Lunas' : 'Kurang Bayar';
      badgeBg = const Color(0xFFFFFBEB);
      badgeBorder = const Color(0xFFFDE68A);
      badgeTextColor = const Color(0xFFD97706);
    } else {
      statusBadge = 'Lunas';
      badgeBg = const Color(0xFFF0FDF4);
      badgeBorder = const Color(0xFFBBF7D0);
      badgeTextColor = const Color(0xFF16A34A);
    }

    return Dialog.fullscreen(
      backgroundColor: ReceiptPreviewPalette.bgCanvas,
      child: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            ReceiptPreviewHeaderBar(
              effectiveType: effectiveType,
              paperSize: settings.paperSize,
              statusBadge: statusBadge,
              badgeBg: badgeBg,
              badgeBorder: badgeBorder,
              badgeTextColor: badgeTextColor,
              onClose: () => Navigator.pop(context),
            ),

            // ─── Scrollable Receipt Paper Body ───
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxPaperWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ─── Thermal Paper Container ───
                        ReceiptPaper(
                          child: effectiveType == 'Dapur'
                              ? ReceiptDapurView(
                                  transaction: transaction,
                                  cashierName: cashierName,
                                  orderName: orderName,
                                  totalItemCount: totalItemCount,
                                )
                              : (effectiveType == 'Tagihan'
                                    ? ReceiptTagihanView(
                                        transaction: transaction,
                                        settings: settings,
                                        cashierName: cashierName,
                                        orderName: orderName,
                                        subtotal: subtotal,
                                        taxAmount: taxAmount,
                                        totalItemCount: totalItemCount,
                                      )
                                    : ReceiptPembayaranView(
                                        transaction: transaction,
                                        method: method,
                                        settings: settings,
                                        receivedAmount: receivedAmount,
                                        changeAmount: changeAmount,
                                        cashierName: cashierName,
                                        orderName: orderName,
                                        subtotal: subtotal,
                                        taxAmount: taxAmount,
                                        totalItemCount: totalItemCount,
                                      )),
                        ),

                        const SizedBox(height: 12),

                        // ─── Thermal Printer Status Bar ───
                        ReceiptPrinterStatusBar(
                          printerName: settings.printerName,
                          isConfigured: isPrinterConfigured,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ─── Fixed Bottom Actions ───
            ReceiptPreviewActions(
              transaction: transaction,
              method: method,
              settings: settings,
              receivedAmount: receivedAmount,
              changeAmount: changeAmount,
              isBill: isBill,
              isPreviewOnly: isPreviewOnly,
              effectiveType: effectiveType,
              cashierName: cashierName,
              orderName: orderName,
              subtotal: subtotal,
              taxAmount: taxAmount,
              isPrinterConfigured: isPrinterConfigured,
              maxPaperWidth: maxPaperWidth,
              onDone: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

}
