import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Pengingat bahwa kasir harus dibuka sebelum mencatat pengeluaran.
class RekapKasShiftHint extends StatelessWidget {
  const RekapKasShiftHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: Color(0xFF9A3412),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Buka kasir dulu sebelum mencatat pengeluaran.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF9A3412),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
