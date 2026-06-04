import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'transaction_tile.dart';
import 'transaction_detail_sheet.dart';
import '../../../providers/transaction_provider.dart';

class RecentTransactionsSection extends ConsumerWidget {
  const RecentTransactionsSection({super.key});

  static const Color _posDark = Color(0xFF1A2B48);
  static const Color _cardBorder = Color(0xFFF3F4F6); // gray-100
  static const Color _gray400 = Color(0xFF9CA3AF);
  static const Color _gray500 = Color(0xFF6B7280);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recentTxAsync = ref.watch(recentTransactionsProvider);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Transaksi Terbaru',
              style: GoogleFonts.playfairDisplay(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _posDark,
              ),
            ),
            InkWell(
              onTap: () => context.push('/all-transactions'),
              child: const Text(
                'Lihat Semua',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: _gray500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        recentTxAsync.when(
          data: (transactions) {
            if (transactions.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    'Belum ada transaksi',
                    style: TextStyle(color: _gray400),
                  ),
                ),
              );
            }

            final recent = transactions.take(3).toList();
            return Column(
              children: recent.map((tx) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _cardBorder),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x05000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: TransactionTile(
                      transaction: tx,
                      onTap: () => TransactionDetailSheet.show(context, tx),
                    ),
                  ),
                );
              }).toList(),
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: _posDark)),
          ),
          error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: _gray500))),
        ),
      ],
    );
  }
}
