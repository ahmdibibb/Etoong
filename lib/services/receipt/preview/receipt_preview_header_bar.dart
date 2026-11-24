import 'package:flutter/material.dart';

import 'receipt_preview_palette.dart';

/// Bar atas pratinjau struk: tombol tutup, judul jenis struk, format kertas,
/// dan lencana status.
///
/// Dipindah apa adanya dari blok "Header Top Bar" di `ReceiptPreviewDialog`.
/// Tombol tutup memanggil `onClose`; `Navigator.pop` tetap dijalankan dialog
/// supaya urutan navigasinya tidak berubah.
class ReceiptPreviewHeaderBar extends StatelessWidget {
  const ReceiptPreviewHeaderBar({
    super.key,
    required this.effectiveType,
    required this.paperSize,
    required this.statusBadge,
    required this.badgeBg,
    required this.badgeBorder,
    required this.badgeTextColor,
    required this.onClose,
  });

  final String effectiveType;
  final String paperSize;
  final String statusBadge;
  final Color badgeBg;
  final Color badgeBorder;
  final Color badgeTextColor;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: ReceiptPreviewPalette.surface,
        border: Border(bottom: BorderSide(color: ReceiptPreviewPalette.border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.close_rounded,
              color: ReceiptPreviewPalette.navy,
              size: 22,
            ),
            onPressed: onClose,
            tooltip: 'Tutup',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Struk $effectiveType',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: ReceiptPreviewPalette.navy,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Format Kertas $paperSize',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: ReceiptPreviewPalette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: badgeBorder),
            ),
            child: Text(
              statusBadge,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: badgeTextColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
