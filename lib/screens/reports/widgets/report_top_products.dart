import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/luxury_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';

class ReportTopProducts extends StatelessWidget {
  final ReportData report;

  const ReportTopProducts({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final products = report.productSales;
    if (products.isEmpty) {
      return const SizedBox.shrink();
    }

    final displayCount = products.length > 5 ? 5 : products.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 3.5,
                    height: 15,
                    decoration: BoxDecoration(
                      color: AppColors.stitchPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Produk Terlaris',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.stitchTextDark,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.stitchChipBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Top 5 Terjual',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.stitchPrimary,
                      ),
                    ),
                  ),
                  if (products.length > 5) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _showAllProductSales(context, products),
                      child: Text(
                        'Lihat Semua',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.stitchPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Product List Card
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            decoration: AppColors.cardDecoration(radius: 16),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: displayCount,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: AppColors.stitchBorder.withValues(alpha: 0.7),
              ),
              itemBuilder: (context, index) {
                final product = products[index];
                return _buildProductTile(product, index + 1);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProductTile(ProductSalesSummary product, int rank) {
    Color rankBg;
    Color rankTextColor;

    if (rank == 1) {
      rankBg = AppColors.stitchWarningFixed;
      rankTextColor = AppColors.stitchOnWarningFixed;
    } else if (rank == 2) {
      rankBg = AppColors.stitchContainerLow;
      rankTextColor = AppColors.stitchPrimary;
    } else if (rank == 3) {
      rankBg = AppColors.stitchChipBg;
      rankTextColor = const Color(0xFF004E5A);
    } else {
      rankBg = AppColors.stitchSurface2;
      rankTextColor = AppColors.stitchTextMuted;
    }

    final totalSold = report.totalProductsSold;
    final volPercent = totalSold > 0
        ? (product.totalQuantity / totalSold * 100).toStringAsFixed(1)
        : '0';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          // Rank Badge
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: rankBg, shape: BoxShape.circle),
            child: Center(
              child: Text(
                '$rank',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: rankTextColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Product Name & Quantity Sold
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.productName,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.stitchTextDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${product.totalQuantity} Terjual',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.stitchTextMuted,
                  ),
                ),
              ],
            ),
          ),

          // Total Revenue & Volume Percentage
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCurrency(product.totalRevenue),
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.stitchTextDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$volPercent% vol',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.stitchPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAllProductSales(
    BuildContext context,
    List<ProductSalesSummary> products,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.stitchBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Semua Produk (${products.length})',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.stitchTextDark,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: AppColors.stitchTextMuted,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.stitchBorder),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  itemCount: products.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: AppColors.stitchBorder.withValues(alpha: 0.5),
                  ),
                  itemBuilder: (context, index) {
                    return _buildProductTile(products[index], index + 1);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
