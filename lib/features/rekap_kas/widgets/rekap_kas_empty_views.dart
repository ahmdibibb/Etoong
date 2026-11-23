import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Kondisi kosong pada mode ringkas Kasir.
class RekapKasCompactEmptyState extends StatelessWidget {
  const RekapKasCompactEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 32,
            color: Color(0xFF64748B),
          ),
          const SizedBox(height: 10),
          Text(
            'Belum ada pengeluaran hari ini',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

/// Penolakan akses ke Rekap Kas.
class RekapKasNoAccessView extends StatelessWidget {
  const RekapKasNoAccessView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: const Center(child: Text('Anda tidak memiliki akses Rekap Kas.')),
    );
  }
}
