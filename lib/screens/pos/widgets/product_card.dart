import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../models/product.dart';
import '../../../utils/currency_formatter.dart';

class ProductCard extends StatelessWidget {
  final Product product;
  final int quantity;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;
  final bool showQuantityControls;

  /// stores.inventory_enabled — jika false, badge stok tidak pernah tampil.
  final bool inventoryEnabled;

  const ProductCard({
    super.key,
    required this.product,
    this.quantity = 0,
    this.onAdd,
    this.onRemove,
    this.onTap,
    this.showQuantityControls = true,
    this.inventoryEnabled = false,
  });

  /// Badge & pembatasan hanya berlaku bila toko + produk sama-sama
  /// mengaktifkan pelacakan stok.
  bool get _stockTracked => inventoryEnabled && product.trackStock;

  bool get _outOfStock => _stockTracked && product.currentStock <= 0;

  /// Kuantitas di keranjang sudah menyentuh sisa stok: tombol `+` dimatikan.
  bool get _atStockLimit => _stockTracked && quantity >= product.currentStock;

  @override
  Widget build(BuildContext context) {
    final bool isSelected = quantity > 0;
    final catLower = product.category.toLowerCase().trim();
    final stockTracked = _stockTracked;
    final outOfStock = _outOfStock;
    final lowStock = stockTracked && !outOfStock && product.currentStock <= 5;

    // Contextual badge colors and icons by category (anti-slop hierarchy for no-image cards)
    Color badgeBg;
    Color badgeText;
    IconData catIcon;

    if (catLower.contains('minuman') || catLower.contains('drink') || catLower.contains('kopi')) {
      badgeBg = const Color(0xFFEFF6FF); // Soft blue
      badgeText = const Color(0xFF1D4ED8);
      catIcon = Icons.local_cafe_rounded;
    } else if (catLower.contains('makanan') || catLower.contains('food')) {
      badgeBg = const Color(0xFFFEF3C7); // Warm amber
      badgeText = const Color(0xFFB45309);
      catIcon = Icons.restaurant_rounded;
    } else if (catLower.contains('snack') || catLower.contains('cemilan')) {
      badgeBg = const Color(0xFFDCFCE7); // Mint green
      badgeText = const Color(0xFF15803D);
      catIcon = Icons.cookie_outlined;
    } else {
      badgeBg = const Color(0xFFF1F5F9); // Neutral slate
      badgeText = const Color(0xFF475569);
      catIcon = Icons.label_outline_rounded;
    }

    final categoryLabel = product.category.isNotEmpty ? product.category : 'Umum';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: outOfStock ? null : (onTap ?? onAdd),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: outOfStock
                ? const Color(0xFFF1F5F9)
                : isSelected
                ? const Color(0xFFF8FAFC)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
              width: isSelected ? 1.5 : 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── Top Row: Category Tag & Selected Indicator ───
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(catIcon, size: 11, color: badgeText),
                            const SizedBox(width: 4),
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 80),
                                child: Text(
                                  categoryLabel,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: badgeText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (stockTracked || isSelected) ...[
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (stockTracked) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: outOfStock
                                        ? const Color(0xFFFEE2E2)
                                        : lowStock
                                        ? const Color(0xFFFFEDD5)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    outOfStock
                                        ? 'Stok Habis'
                                        : 'Sisa: ${product.currentStock}',
                                    style: GoogleFonts.inter(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: outOfStock
                                          ? const Color(0xFFB91C1C)
                                          : lowStock
                                          ? const Color(0xFFC2410C)
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                                if (isSelected) const SizedBox(width: 4),
                              ],
                              if (isSelected)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F172A),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '$quantity',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 6),

                // ─── Product Name ───
                Text(
                  product.name,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                const Spacer(),

                // ─── Bottom Row: Price (Left) + Quick Add / Stepper (Right) ───
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Price
                    Expanded(
                      child: Text(
                        formatCurrency(product.price),
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Add Button / Stepper Controls (side-by-side with price)
                    if (showQuantityControls && !outOfStock) _buildControls(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    if (quantity == 0) {
      return GestureDetector(
        onTap: onAdd,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.add_rounded,
            size: 17,
            color: Colors.white,
          ),
        ),
      );
    }

    // Stepper capsule when quantity > 0
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Decrement
          GestureDetector(
            onTap: onRemove,
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Icon(
                Icons.remove_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
          // Quantity
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Text(
              '$quantity',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          // Increment — dimatikan bila keranjang sudah mencapai sisa stok
          GestureDetector(
            onTap: _atStockLimit ? null : onAdd,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Icon(
                Icons.add_rounded,
                size: 14,
                color: _atStockLimit
                    ? const Color(0xFF94A3B8)
                    : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
