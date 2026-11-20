import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../utils/app_error_message.dart';
import '../../../config/app_theme.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';

/// Low Stock Alert Card (Tablet Dashboard Style)
/// Menampilkan produk aktif dengan stok pada/di bawah `min_stock`,
/// tingkat urgensi restock, dan tombol cepat ke halaman inventori/produk.
class TabletLowStockCard extends ConsumerWidget {
  const TabletLowStockCard({super.key});

  IconData _getProductIcon(Product product) {
    final cat = product.category.toLowerCase();
    if (cat.contains('kopi') ||
        cat.contains('minum') ||
        cat.contains('drink') ||
        cat.contains('coffee')) {
      return Icons.local_cafe_rounded;
    }
    if (cat.contains('makan') || cat.contains('food') || cat.contains('dish')) {
      return Icons.restaurant_rounded;
    }
    if (cat.contains('snack') ||
        cat.contains('camilan') ||
        cat.contains('roti')) {
      return Icons.cookie_rounded;
    }
    return Icons.inventory_2_outlined;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(productsProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: productsAsync.when(
        loading: () => const SizedBox(
          height: 160,
          child: Center(
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.accent,
            ),
          ),
        ),
        error: (err, _) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text(
              userMessage(err),
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppColors.inkMuted,
              ),
            ),
          ),
        ),
        data: (products) {
          final lowStockProducts =
              products.where((product) => product.isLowStock).toList()
                ..sort((a, b) => a.currentStock.compareTo(b.currentStock));

          final count = lowStockProducts.length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Header: Icon + Title + Status Badge ───
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 22,
                          color: AppColors.unpaid,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Peringatan Stok Rendah',
                            style: GoogleFonts.inter(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: count > 0
                            ? AppColors.unpaidSurface
                            : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          count > 0 ? '$count Item Menipis' : 'Semua Stok Aman',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: count > 0
                                ? AppColors.unpaid
                                : const Color(0xFF2E7D32),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ─── Items List ───
              if (lowStockProducts.isEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF2E7D32),
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Semua Stok Bahan & Produk Aman',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tidak ada produk aktif yang berada di bawah ambang batas stok minimum.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: lowStockProducts.take(3).length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = lowStockProducts[index];
                    final criticalThreshold = (item.minStock / 2).floor();
                    final isCritical = item.currentStock <= criticalThreshold;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.unpaidSurface.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.unpaid.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Left Icon in White Box
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0A000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Icon(
                              _getProductIcon(item),
                              size: 20,
                              color: AppColors.unpaid,
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Title & Minimum
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Batas Minimum: ${item.minStock} ${item.unit}',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: AppColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 8),

                          // Sisa & Urgency Tag
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Sisa ${item.currentStock} ${item.unit}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.unpaid,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.currentStock == 0
                                      ? 'Stok Habis'
                                      : (isCritical
                                            ? 'Perlu Restock Segera'
                                            : 'Mendekati Batas'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: isCritical
                                        ? AppColors.unpaid
                                        : AppColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 16),

              // ─── Action Button: Perbarui Stok & PO Bahan ───
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => context.push('/products'),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.border.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.inventory_rounded,
                              size: 17,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Perbarui Stok & PO Bahan',
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accent,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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
