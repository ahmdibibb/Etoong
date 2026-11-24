import 'package:flutter/material.dart';

/// Warna pratinjau struk.
///
/// Nilainya tidak berubah sedikit pun dari konstanta privat yang sebelumnya ada
/// di `receipt_preview.dart`; hanya lokasinya yang pindah supaya widget hasil
/// pemecahan bisa memakainya tanpa mengimpor file dialog.
class ReceiptPreviewPalette {
  const ReceiptPreviewPalette._();

  /// Latar kanvas dialog.
  static const Color bgCanvas = Color(0xFFF1F5F9);

  /// Permukaan bar atas, bilah status printer, dan panel aksi.
  static const Color surface = Colors.white;

  /// Garis pemisah tipis antar panel.
  static const Color border = Color(0xFFE2E8F0);

  /// Tinta utama untuk teks judul dan tombol.
  static const Color navy = Color(0xFF0F172A);

  /// Teks sekunder di luar kertas struk.
  static const Color textMuted = Color(0xFF64748B);

  /// Tinta hitam kertas struk.
  static const Color paperInk = Color(0xFF0F172A);

  /// Tinta abu kertas struk.
  static const Color paperSubInk = Color(0xFF475569);
}
