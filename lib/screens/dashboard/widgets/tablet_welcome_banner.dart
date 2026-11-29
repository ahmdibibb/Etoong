import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/date_range.dart';
import '../../../utils/date_format.dart';

/// Top Welcome & Action Banner (Tablet Dashboard Style)
/// Menampilkan sapaan kasir, toko, status shift, tanggal/waktu aktif,
/// dan aksi cepat "Shift Kasir" serta "Buka Kasir POS".
class TabletWelcomeBanner extends ConsumerWidget {
  const TabletWelcomeBanner({super.key});

  String _getGreeting() {
    final hour = DateRange.nowJakarta().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final storeName = ref.watch(
      settingsProvider.select(
        (s) => s.storeName.isEmpty ? 'Toko Utama' : s.storeName,
      ),
    );
    final activeShiftAsync = ref.watch(activeShiftProvider);
    final canSell = canWidget(ref, Perm.posSell);
    final activeShift = activeShiftAsync.value;
    final isShiftOpen = activeShift?.isOpen ?? false;
    final isShiftUnavailable =
        activeShiftAsync.isLoading || activeShiftAsync.hasError;
    final shiftLabel = activeShiftAsync.isLoading
        ? 'Memuat status kasir'
        : activeShiftAsync.hasError
        ? 'Status Tidak Tersedia'
        : isShiftOpen
        ? 'Kasir terbuka'
        : 'Kasir belum dibuka';

    final now = DateRange.nowJakarta();
    final formattedDate = AppDateFormat.dayDateLongNId.format(now);
    final timeStr = AppDateFormat.timeHm.format(now);

    final fullName = profileAsync.when(
      data: (p) => p?.fullName.trim() ?? 'Kasir',
      loading: () => 'Kasir',
      error: (e, s) => 'Kasir',
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 640;

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Greeting and Badges
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    '${_getGreeting()}, $fullName',
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  // Store badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentSurface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      storeName,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                  // Shift badge
                  InkWell(
                    onTap: canSell ? () => context.go('/pos') : null,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isShiftUnavailable
                            ? AppColors.surfaceMuted
                            : isShiftOpen
                            ? const Color(0xFFE0F2FE)
                            : AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isShiftUnavailable
                              ? AppColors.border
                              : isShiftOpen
                              ? const Color(0xFFBAE6FD)
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isShiftUnavailable
                                  ? AppColors.inkMuted
                                  : isShiftOpen
                                  ? AppColors.accentLight
                                  : AppColors.inkMuted,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                shiftLabel,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isShiftUnavailable
                                      ? AppColors.inkMuted
                                      : isShiftOpen
                                      ? const Color(0xFF006877)
                                      : AppColors.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 6),

              // Date & Time
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: AppColors.inkMuted,
                  ),
                  Text(
                    formattedDate,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  Text(
                    '•',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const Icon(
                    Icons.timer_outlined,
                    size: 14,
                    color: AppColors.inkMuted,
                  ),
                  Text(
                    'Tercatat $timeStr WIB',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ],
          );

          final actions = Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              // Button 1: Shift Kasir
              ElevatedButton.icon(
                onPressed: () => context.go('/rekap-kas'),
                icon: const Icon(Icons.lock_clock_outlined, size: 18),
                label: Text(
                  'Rekap Kas',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: AppColors.surfaceMuted,
                  foregroundColor: AppColors.ink,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),

              // Button 2: Buka Kasir POS
              if (canSell)
                ElevatedButton.icon(
                  onPressed: () => context.go('/pos'),
                  icon: const Icon(
                    Icons.point_of_sale_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(
                    'Buka Kasir POS',
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shadowColor: const Color(0x301A7A8A),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [details, const SizedBox(height: 16), actions],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: details),
              const SizedBox(width: 16),
              Flexible(child: actions),
            ],
          );
        },
      ),
    );
  }
}
