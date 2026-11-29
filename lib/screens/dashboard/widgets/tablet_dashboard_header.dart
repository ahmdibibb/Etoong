import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/hamburger_button.dart';

/// Top App Bar untuk Tablet Dashboard (Tablet Dashboard Style).
/// Menampilkan Search Input, Indikator Shift Kasir, Status Printer,
/// Notifikasi Stok Rendah, dan Avatar Profil.
class TabletDashboardHeader extends ConsumerWidget {
  const TabletDashboardHeader({super.key, this.onSearchChanged});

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
    final printerName = ref.watch(
      settingsProvider.select((s) => s.printerName),
    );
    final activeShiftAsync = ref.watch(activeShiftProvider);
    final canSell = canWidget(ref, Perm.posSell);
    final activeShift = activeShiftAsync.value;
    final productsAsync = ref.watch(productsProvider);

    final cashierName = profileAsync.when(
      data: (p) => p?.fullName.trim(),
      loading: () => null,
      error: (e, s) => null,
    );
    final nameDisplay = (cashierName != null && cashierName.isNotEmpty)
        ? cashierName.split(' ').first
        : 'Kasir';
    final initials = _getInitials(cashierName ?? 'K');

    final hasPrinter = printerName != null && printerName.trim().isNotEmpty;
    final printerLabel = hasPrinter
        ? '$printerName Tersimpan'
        : 'Belum Ada Printer';

    final isShiftOpen = activeShift?.isOpen ?? false;
    final isShiftUnavailable =
        activeShiftAsync.isLoading || activeShiftAsync.hasError;
    final shiftTitle = activeShiftAsync.isLoading
        ? 'Memuat status kasir'
        : activeShiftAsync.hasError
        ? 'Status kasir'
        : isShiftOpen
        ? 'Kasir terbuka'
        : 'Kasir belum dibuka';
    final shiftTimeDisplay = activeShiftAsync.isLoading
        ? 'Memuat...'
        : activeShiftAsync.hasError
        ? 'Tidak tersedia'
        : isShiftOpen
        ? '${AppDateFormat.timeHm.format(activeShift!.openedAt)} - Aktif'
        : 'Buka Kasir';

    final lowStockCount =
        productsAsync.value?.where((product) => product.isLowStock).length ?? 0;

    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactTablet = constraints.maxWidth < 660;
          final hasLargeText =
              MediaQuery.textScalerOf(context).scale(11) > 13.5;
          final showPrinterLabel = !isCompactTablet && !hasLargeText;

          return Row(
            children: [
              const AppHamburgerButton(size: 48),
              const SizedBox(width: 12),
              // ─── Search Box (Flexible to prevent tablet portrait overflow) ───
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isCompactTablet ? 180 : 300,
                    minWidth: isCompactTablet ? 100 : 140,
                  ),
                  child: SizedBox(
                    height: 48,
                    child: TextField(
                      onChanged: onSearchChanged,
                      textAlignVertical: TextAlignVertical.center,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AppColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surfaceMuted,
                        hintText: isCompactTablet
                            ? 'Cari...'
                            : 'Cari pesanan, item, atau SKU...',
                        hintStyle: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.inkMuted,
                          fontWeight: FontWeight.w400,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppColors.inkMuted,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.accent,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const Spacer(),

              // ─── Shift Status Pill (Wired to Real Active Shift) ───
              InkWell(
                onTap: canSell ? () => context.go('/pos') : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: BoxConstraints(
                    minHeight: 48,
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isShiftUnavailable || isShiftOpen
                        ? AppColors.surfaceMuted
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isShiftUnavailable || isShiftOpen
                          ? AppColors.border
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isShiftUnavailable
                            ? Icons.sync_rounded
                            : isShiftOpen
                            ? Icons.schedule_rounded
                            : Icons.lock_clock_outlined,
                        size: 16,
                        color: isShiftUnavailable
                            ? AppColors.inkMuted
                            : isShiftOpen
                            ? AppColors.accent
                            : const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isShiftOpen && !isCompactTablet
                                  ? '$shiftTitle • $nameDisplay'
                                  : shiftTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: AppColors.inkMuted,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              isCompactTablet && isShiftOpen
                                  ? 'Aktif'
                                  : shiftTimeDisplay,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isShiftUnavailable
                                    ? AppColors.inkMuted
                                    : isShiftOpen
                                    ? AppColors.ink
                                    : const Color(0xFFB45309),
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // ─── Printer Status Pill (Honest Status & Link to Settings) ───
              InkWell(
                onTap: () => context.push('/settings'),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompactTablet ? 8 : 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hasPrinter
                        ? AppColors.accentSurface
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(20),
                    border: hasPrinter
                        ? null
                        : Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.print_rounded,
                        size: 14,
                        color: hasPrinter
                            ? AppColors.accent
                            : AppColors.inkMuted,
                      ),
                      if (showPrinterLabel) ...[
                        const SizedBox(width: 5),
                        Text(
                          printerLabel,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: hasPrinter
                                ? AppColors.accent
                                : AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // ─── Notifications Bell (Real Low Stock Count) ───
              InkWell(
                onTap: () => context.push('/products'),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  alignment: Alignment.center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.notifications_none_rounded,
                        size: 19,
                        color: AppColors.ink,
                      ),
                      if (lowStockCount > 0)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: AppColors.unpaid,
                              shape: BoxShape.circle,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 8,
                              minHeight: 8,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // ─── Profile Avatar Circle ───
              InkWell(
                onTap: () => context.push('/settings'),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: AppColors.accent,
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
              ),
            ],
          );
        },
      ),
    );
  }
}
