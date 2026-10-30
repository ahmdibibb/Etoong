import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/date_range.dart';

/// Top Welcome & Action Banner (Stitch POS Style)
/// Menampilkan sapaan kasir, toko, status shift, tanggal/waktu aktif,
/// dan aksi cepat "Catat Kas Keluar" serta "Buka Kasir POS".
class StitchWelcomeBanner extends ConsumerWidget {
  const StitchWelcomeBanner({super.key});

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
    final settings = ref.watch(settingsProvider);

    final now = DateRange.nowJakarta();
    final formattedDate = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(now);
    final timeStr = DateFormat('HH:mm').format(now);

    final fullName = profileAsync.when(
      data: (p) => p?.fullName.trim() ?? 'Kasir',
      loading: () => 'Kasir',
      error: (e, s) => 'Kasir',
    );
    final storeName = settings.storeName.isNotEmpty ? settings.storeName : 'Toko Utama';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stitchBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ─── Left Details ───
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Greeting and Badges
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${_getGreeting()}, $fullName',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stitchTextDark,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Store badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.stitchChipBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        storeName,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.stitchPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Shift badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.stitchSurface2,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.stitchBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.stitchAccent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Shift Pagi - Kasir Aktif',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF006877),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // Date & Time
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: AppColors.stitchTextMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      formattedDate,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '•',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.timer_outlined,
                      size: 14,
                      color: AppColors.stitchTextMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Tercatat $timeStr WIB',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400,
                        color: AppColors.stitchTextMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          // ─── Right Action Buttons ───
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Button 1: Catat Kas Keluar
              ElevatedButton.icon(
                onPressed: () => context.push('/rekap-kas/tambah'),
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 18,
                ),
                label: Text(
                  'Catat Kas Keluar',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.stitchSurface2,
                  foregroundColor: AppColors.stitchTextDark,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.stitchBorder),
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // Button 2: Buka Kasir POS
              ElevatedButton.icon(
                onPressed: () => context.push('/pos'),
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
                  backgroundColor: AppColors.stitchPrimary,
                  foregroundColor: Colors.white,
                  elevation: 1,
                  shadowColor: const Color(0x301A7A8A),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

