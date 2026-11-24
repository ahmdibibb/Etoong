import 'package:flutter/material.dart';

import 'receipt_preview_palette.dart';

/// Bilah status printer di bawah kertas struk: nama printer dan status
/// terhubung atau siap cetak.
///
/// Dipindah apa adanya dari blok "Thermal Printer Status Bar" di
/// `ReceiptPreviewDialog`.
class ReceiptPrinterStatusBar extends StatelessWidget {
  const ReceiptPrinterStatusBar({
    super.key,
    required this.printerName,
    required this.isConfigured,
  });

  final String? printerName;
  final bool isConfigured;

  @override
  Widget build(BuildContext context) {
    return
    // ─── Thermal Printer Status Bar ───
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ReceiptPreviewPalette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ReceiptPreviewPalette.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.print_outlined,
                size: 16,
                color: ReceiptPreviewPalette.navy,
              ),
              const SizedBox(width: 8),
              Text(
                printerName?.isNotEmpty == true
                    ? printerName!
                    : 'Printer Thermal',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ReceiptPreviewPalette.navy,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isConfigured
                      ? const Color(0xFF16A34A)
                      : const Color(0xFF94A3B8),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                isConfigured ? 'Terhubung' : 'Siap Cetak',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isConfigured
                      ? const Color(0xFF16A34A)
                      : ReceiptPreviewPalette.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
