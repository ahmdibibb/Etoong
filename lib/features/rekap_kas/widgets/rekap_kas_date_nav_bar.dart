import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../utils/date_format.dart';

/// Strip navigasi tanggal Rekap Kas.
class RekapKasDateNavBar extends StatelessWidget {
  const RekapKasDateNavBar({
    super.key,
    required this.selectedDate,
    required this.isToday,
    required this.isNextDisabled,
    required this.onPrevDay,
    required this.onNextDay,
    required this.onPickDate,
  });

  final DateTime selectedDate;
  final bool isToday;
  final bool isNextDisabled;
  final VoidCallback onPrevDay;
  final VoidCallback onNextDay;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          // Previous day button
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
            onPressed: onPrevDay,
            tooltip: 'Hari Sebelumnya',
            color: const Color(0xFF0F172A),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
          // Center clickable date pill
          Expanded(
            child: InkWell(
              onTap: onPickDate,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 15,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 8),
                    // Tanggal dan label boleh menyusut: pada ponsel sempit atau
                    // text scale besar keduanya tidak lagi muat berdampingan.
                    Flexible(
                      child: Text(
                        AppDateFormat.dateShortId.format(selectedDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isToday
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isToday
                                  ? Icons.check_circle_outline
                                  : Icons.lock_outline,
                              size: 11,
                              color: isToday
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFD97706),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                isToday ? 'Hari Ini' : 'Arsip',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isToday
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Next day button
          IconButton(
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 24,
              color: isNextDisabled
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF0F172A),
            ),
            onPressed: isNextDisabled ? null : onNextDay,
            tooltip: 'Hari Berikutnya',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
        ],
      ),
    );
  }
}
