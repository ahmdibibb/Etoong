import 'package:flutter/material.dart';

import '../../../models/transaction.dart';
import '../../../providers/settings_provider.dart';
import '../receipt_bluetooth_printer.dart';
import '../receipt_pdf_printer.dart';
import 'receipt_preview_palette.dart';

/// Panel aksi tetap di bawah pratinjau struk: cetak thermal, simpan PDF, dan
/// tombol selesai.
///
/// Dipindah apa adanya dari blok "Fixed Bottom Actions" di
/// `ReceiptPreviewDialog`. Panggilan printer tetap memakai service yang sama
/// dengan argumen yang sama, dan `Navigator.pop` dijalankan dialog lewat
/// `onDone` supaya urutan navigasinya tidak berubah.
class ReceiptPreviewActions extends StatelessWidget {
  const ReceiptPreviewActions({
    super.key,
    required this.transaction,
    required this.method,
    required this.settings,
    required this.receivedAmount,
    required this.changeAmount,
    required this.isBill,
    required this.isPreviewOnly,
    required this.effectiveType,
    required this.cashierName,
    required this.orderName,
    required this.subtotal,
    required this.taxAmount,
    required this.isPrinterConfigured,
    required this.maxPaperWidth,
    required this.onDone,
  });

  final Transaction transaction;
  final String method;
  final SettingsState settings;
  final int? receivedAmount;
  final int? changeAmount;
  final bool isBill;
  final bool isPreviewOnly;
  final String effectiveType;
  final String? cashierName;
  final String? orderName;
  final int subtotal;
  final int taxAmount;
  final bool isPrinterConfigured;
  final double maxPaperWidth;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: ReceiptPreviewPalette.surface,
        border: Border(top: BorderSide(color: ReceiptPreviewPalette.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxPaperWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Action Row 1: Cetak Thermal & Simpan PDF
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        if (isPreviewOnly) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isPrinterConfigured
                                    ? 'Mengirim tes cetak $effectiveType ke ${settings.printerName}...'
                                    : 'Printer bluetooth belum diatur. Menyiapkan simulasi cetak.',
                              ),
                            ),
                          );
                          if (isPrinterConfigured) {
                            ReceiptBluetoothPrinter.printBluetooth(
                              transaction,
                              settings,
                              method,
                              subtotal,
                              taxAmount,
                              receivedAmount: receivedAmount,
                              changeAmount: changeAmount,
                              isBill: isBill,
                              receiptType: effectiveType,
                              cashierName: cashierName,
                              orderName: orderName,
                            );
                          }
                        } else {
                          ReceiptBluetoothPrinter.printBluetooth(
                            transaction,
                            settings,
                            method,
                            subtotal,
                            taxAmount,
                            receivedAmount: receivedAmount,
                            changeAmount: changeAmount,
                            isBill: isBill,
                            receiptType: effectiveType,
                            cashierName: cashierName,
                            orderName: orderName,
                          );
                        }
                      },
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text(
                        'Cetak Thermal',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ReceiptPreviewPalette.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        ReceiptPdfPrinter.printPdf(
                          transaction,
                          settings,
                          method,
                          subtotal,
                          taxAmount,
                          receivedAmount: receivedAmount,
                          changeAmount: changeAmount,
                          isBill: isBill,
                          receiptType: effectiveType,
                          cashierName: cashierName,
                          orderName: orderName,
                        );
                      },
                      icon: const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                        color: ReceiptPreviewPalette.navy,
                      ),
                      label: const Text(
                        'Simpan PDF',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: ReceiptPreviewPalette.navy,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFF8FAFC),
                        side: const BorderSide(
                          color: ReceiptPreviewPalette.border,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Action Row 2: Selesai / Tutup
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: onDone,
                  icon: Icon(
                    isPreviewOnly
                        ? Icons.close_rounded
                        : Icons.done_all_rounded,
                    size: 17,
                    color: ReceiptPreviewPalette.textMuted,
                  ),
                  label: Text(
                    isPreviewOnly
                        ? 'Tutup Pratinjau'
                        : 'Selesai & Transaksi Baru',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ReceiptPreviewPalette.textMuted,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
