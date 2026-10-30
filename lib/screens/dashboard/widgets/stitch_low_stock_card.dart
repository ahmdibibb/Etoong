import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';

/// Low Stock Alert Card (Stitch POS Style)
/// Menampilkan daftar produk dengan stok di bawah batas minimum (<= 10 unit),
/// tingkat urgensi restock, dan tombol cepat ke halaman inventori/produk.
class StitchLowStockCard extends ConsumerWidget {
  const StitchLowStockCard({super.key});

  IconData _getProductIcon(Product product) {
    final cat = product.category.toLowerCase();
    if (cat.contains('kopi') || cat.contains('minum') || cat.contains('drink') || cat.contains('coffee')) {
      return Icons.local_cafe_rounded;
    }
    if (cat.contains('makan') || cat.contains('food') || cat.contains('dish')) {
      return Icons.restaurant_rounded;
    }
    if (cat.contains('snack') || cat.contains('camilan') || cat.contains('roti')) {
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
        border: Border.all(color: AppColors.stitchBorder),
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
              color: AppColors.stitchPrimary,
            ),
          ),
        ),
        error: (err, _) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text(
              'Gagal memuat status stok: $err',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppColors.stitchTextSecondary,
              ),
            ),
          ),
        ),
        data: (products) {
          // Filter produk yang aktif track_stock dan stoknya <= 10
          final lowStockProducts = products
              .where((p) => p.trackStock && p.currentStock <= 10)
              .toList()
            ..sort((a, b) => a.currentStock.compareTo(b.currentStock));

          final count = lowStockProducts.length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── Header: Icon + Title + Status Badge ───
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 22,
                        color: AppColors.stitchUnpaid,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Peringatan Stok Rendah',
                        style: GoogleFonts.inter(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stitchTextDark,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: count > 0 ? AppColors.stitchUnpaidBg : const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      count > 0 ? '$count Item Menipis' : 'Semua Stok Aman',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: count > 0 ? AppColors.stitchUnpaid : const Color(0xFF2E7D32),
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
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.stitchSurface2,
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
                          color: AppColors.stitchTextDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tidak ada produk aktif yang berada di bawah ambang batas stok minimum.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: AppColors.stitchTextSecondary,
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
                  separatorBuilder: (context, index) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = lowStockProducts[index];
                    final isCritical = item.currentStock <= 3;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.stitchUnpaidBg.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.stitchUnpaid.withValues(alpha: 0.15),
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
                              color: AppColors.stitchUnpaid,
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
                                    color: AppColors.stitchTextDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Batas Minimum: 10 Unit',
                                  style: GoogleFonts.inter(
                                    fontSize: 11.5,
                                    color: AppColors.stitchTextSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Sisa & Urgency Tag
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Sisa ${item.currentStock} Unit',
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.stitchUnpaid,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.currentStock == 0
                                    ? 'Stok Habis'
                                    : (isCritical ? 'Perlu Restock Segera' : 'Mendekati Batas'),
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: isCritical
                                      ? AppColors.stitchUnpaid
                                      : AppColors.stitchTextSecondary,
                                ),
                              ),
                            ],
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
                      color: AppColors.stitchSurface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.stitchBorder.withValues(alpha: 0.5)),
                    ),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.inventory_rounded,
                            size: 17,
                            color: AppColors.stitchPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Perbarui Stok & PO Bahan',
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.stitchPrimary,
                            ),
                          ),
                        ],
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

