import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';

/// Top App Bar untuk Tablet Dashboard (Stitch POS Style).
/// Menampilkan Search Input, Indikator Shift Kasir, Status Printer,
/// Notifikasi, dan Avatar Profil.
class StitchTabletHeader extends ConsumerWidget {
  const StitchTabletHeader({
    super.key,
    this.onSearchChanged,
  });

  final ValueChanged<String>? onSearchChanged;

  String _getInitials(String name) {
    if (name.trim().isEmpty) return 'K';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);

    final cashierName = profileAsync.when(
      data: (p) => p?.fullName.trim(),
      loading: () => null,
      error: (e, s) => null,
    );
    final nameDisplay = (cashierName != null && cashierName.isNotEmpty)
        ? cashierName.split(' ').first
        : 'Kasir';
    final initials = _getInitials(cashierName ?? 'K');

    final hasPrinter = settings.printerName != null && settings.printerName!.isNotEmpty;
    final printerLabel = hasPrinter ? '${settings.printerName} Siap' : 'Printer Siap';

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppColors.stitchBorder, width: 1),
        ),
      ),
      child: Row(
        children: [
          // ─── Search Box ───
          SizedBox(
            width: 320,
            height: 42,
            child: TextField(
              onChanged: onSearchChanged,
              textAlignVertical: TextAlignVertical.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.stitchTextDark,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: AppColors.stitchSurface2,
                hintText: 'Cari pesanan, item, atau SKU (F2)...',
                hintStyle: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppColors.stitchTextMuted,
                  fontWeight: FontWeight.w400,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: AppColors.stitchTextMuted,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.stitchBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.stitchBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.stitchPrimary, width: 1.5),
                ),
              ),
            ),
          ),

          const Spacer(),

          // ─── Shift Status Pill ───
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.stitchSurface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.stitchBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 17,
                  color: AppColors.stitchPrimary,
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Shift 1 • $nameDisplay',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.stitchTextMuted,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      '08:30 - 16:30',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.stitchTextDark,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // ─── Printer Status Pill ───
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.stitchChipBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.print_rounded,
                  size: 15,
                  color: AppColors.stitchPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  printerLabel,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.stitchPrimary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // ─── Notifications Bell ───
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.stitchSurface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.stitchBorder),
            ),
            alignment: Alignment.center,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.notifications_none_rounded,
                  size: 20,
                  color: AppColors.stitchTextDark,
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.stitchUnpaid,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // ─── Profile Avatar Circle ───
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.stitchPrimary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

