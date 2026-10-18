import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/luxury_theme.dart';
import '../../../providers/transaction_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/currency_formatter.dart';

class StatsSection extends ConsumerWidget {
  const StatsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final productCountAsync = ref.watch(productCountProvider);
    final todayTotal = ref.watch(todayTotalSalesProvider);

    return Row(
      children: [
        // 1. Penjualan Card
        _buildStatCard(
          icon: Icons.payments_rounded,
          label: 'Penjualan',
          value: formatCurrency(todayTotal),
        ),
        const SizedBox(width: 8),

        // 2. Transaksi Card
        todayStatsAsync.when(
          data: (stats) => _buildStatCard(
            icon: Icons.receipt_long_rounded,
            label: 'Transaksi',
            value: '${stats['count'] ?? 0} Pesanan',
          ),
          loading: () => _buildStatCard(
            icon: Icons.receipt_long_rounded,
            label: 'Transaksi',
            value: '...',
          ),
          error: (_, _) => _buildStatCard(
            icon: Icons.receipt_long_rounded,
            label: 'Transaksi',
            value: '0 Pesanan',
          ),
        ),
        const SizedBox(width: 8),

        // 3. Katalog Card
        productCountAsync.when(
          data: (count) => _buildStatCard(
            icon: Icons.inventory_2_rounded,
            label: 'Katalog',
            value: '$count Produk',
          ),
          loading: () => _buildStatCard(
            icon: Icons.inventory_2_rounded,
            label: 'Katalog',
            value: '...',
          ),
          error: (_, _) => _buildStatCard(
            icon: Icons.inventory_2_rounded,
            label: 'Katalog',
            value: '0 Produk',
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.stitchBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.stitchChipBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 18,
                color: AppColors.stitchPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.stitchTextMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.stitchTextDark,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
