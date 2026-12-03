import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../utils/date_format.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';

/// Bar atas Rekap Kas: judul, tanggal, dan aksi kategori/riwayat.
class RekapKasTopBar extends StatelessWidget {
  const RekapKasTopBar({
    super.key,
    required this.selectedDate,
    this.title = 'Rekap Kas',
    this.showManageCategory = true,
    this.showHistory = true,
  });

  final DateTime selectedDate;
  final String title;
  final bool showManageCategory;
  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    final horizontalPad = context.isTablet ? 24.0 : 16.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, 6),
      child: Row(
        children: [
          if (!context.isTablet) ...[
            const AppHamburgerButton(),
            const SizedBox(width: 10),
          ],
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  AppDateFormat.dayDateLongId.format(selectedDate),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // Kelola Kategori Button
          if (showManageCategory) ...[
            IconButton(
              onPressed: () => context.push('/rekap-kas/kategori'),
              icon: const Icon(Icons.category_outlined, size: 21),
              tooltip: 'Kelola Kategori',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(48, 48),
              ),
            ),
            const SizedBox(width: 6),
          ],
          // Riwayat Button
          if (showHistory)
            IconButton(
              onPressed: () => context.push('/rekap-kas/riwayat'),
              icon: const Icon(Icons.history_rounded, size: 21),
              tooltip: 'Riwayat Harian',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(48, 48),
              ),
            ),
        ],
      ),
    );
  }
}
