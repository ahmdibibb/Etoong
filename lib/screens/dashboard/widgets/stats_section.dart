import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../providers/transaction_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/currency_formatter.dart';

class StatsSection extends ConsumerWidget {
  const StatsSection({super.key});

  static const Color _cardBorder = Color(0xFFF3F4F6); // gray-100
  static const Color _gray400 = Color(0xFF9CA3AF);
  static const Color _gray500 = Color(0xFF6B7280);
  static const Color _posDark = Color(0xFF1A2B48);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final productCountAsync = ref.watch(productCountProvider);
    final dailySalesAsync = ref.watch(dailySalesProvider);
    final todayTotal = ref.watch(todayTotalSalesProvider);

    return Column(
      children: [
        // Main Income Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _cardBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000), // 4% black shadow
                blurRadius: 30,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'PENDAPATAN HARI INI',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                  color: _gray500,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                formatCurrency(todayTotal),
                style: GoogleFonts.inter(
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  color: _posDark,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              dailySalesAsync.when(
                data: (sales) {
                  if (sales.length < 2) return const SizedBox.shrink();
                  final today = (sales.last['total'] as int).toDouble();
                  final yesterday = (sales[sales.length - 2]['total'] as int).toDouble();
                  
                  if (yesterday == 0 && today > 0) {
                    return const Text(
                      '+100.0% dari kemarin',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.green,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  } else if (yesterday == 0) {
                    return const Text(
                      '0.0% dari kemarin',
                      style: TextStyle(
                        fontSize: 14,
                        color: _gray400,
                        fontWeight: FontWeight.w500,
                      ),
                    );
                  }
                  
                  final diff = today - yesterday;
                  final percent = (diff / yesterday * 100).abs().toStringAsFixed(1);
                  final isUp = diff >= 0;
                  
                  return Text(
                    '${isUp ? '+' : '-'}$percent% dari kemarin',
                    style: TextStyle(
                      fontSize: 14,
                      color: isUp ? Colors.green : Colors.red,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                },
                loading: () => const Text('...', style: TextStyle(fontSize: 14, color: _gray400)),
                error: (_, __) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        
        // Secondary Stats Grid
        Row(
          children: [
            Expanded(
              child: todayStatsAsync.when(
                data: (stats) => _smallStatCard(
                  icon: Icons.shopping_bag_outlined,
                  label: 'TRANSAKSI HARI INI',
                  value: '${stats['count']}',
                ),
                loading: () => _smallStatCard(
                  icon: Icons.shopping_bag_outlined,
                  label: 'TRANSAKSI\nHARI INI',
                  value: '...',
                ),
                error: (_, __) => _smallStatCard(
                  icon: Icons.shopping_bag_outlined,
                  label: 'TRANSAKSI\nHARI INI',
                  value: '0',
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: productCountAsync.when(
                data: (count) => _smallStatCard(
                  icon: Icons.inventory_2_outlined,
                  label: 'TOTAL PRODUK',
                  value: '$count',
                ),
                loading: () => _smallStatCard(
                  icon: Icons.inventory_2_outlined,
                  label: 'TOTAL PRODUK',
                  value: '...',
                ),
                error: (_, __) => _smallStatCard(
                  icon: Icons.inventory_2_outlined,
                  label: 'TOTAL PRODUK',
                  value: '0',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _smallStatCard({required IconData icon, required String label, required String value}) {
    // Normalizing label to handle text overflow
    String normalizedLabel = label.replaceAll('\n', ' ');
    if (normalizedLabel.length > 20) {
      normalizedLabel = normalizedLabel.substring(0, 17) + '...';
    }
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000), // 4% black shadow
            blurRadius: 30,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _posDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded( // Added expanded to prevent layout overflow errors
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  normalizedLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _gray500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: GoogleFonts.inter(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: _posDark,
                    height: 1,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
