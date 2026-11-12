import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../providers/rekap_kas_providers.dart';
import '../models/daily_summary.dart';
import '../../../utils/date_format.dart';

class RiwayatScreen extends ConsumerWidget {
  const RiwayatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summariesAsync = ref.watch(recentSummariesProvider(30));

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Riwayat Rekap Kas',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: summariesAsync.when(
        data: (summaries) => _buildList(context, ref, summaries),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => _buildError(context, ref, err),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    List<DailySummary> summaries,
  ) {
    if (summaries.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history, size: 48, color: AppColors.textMuted),
            SizedBox(height: 12),
            Text(
              'Belum ada riwayat',
              style: TextStyle(fontSize: 15, color: AppColors.textMuted),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(recentSummariesProvider(30));
      },
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: summaries.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final summary = summaries[index];
          return _buildDayCard(context, ref, summary);
        },
      ),
    );
  }

  Widget _buildDayCard(
    BuildContext context,
    WidgetRef ref,
    DailySummary summary,
  ) {
    final dateStr = AppDateFormat.dayDateLongId.format(summary.date);
    final isProfit = summary.netProfit >= 0;

    return GestureDetector(
      onTap: () {
        // Set selected date dan kembali ke halaman utama
        ref.read(selectedDateProvider.notifier).select(summary.date);
        Navigator.of(context).pop();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: AppColors.cardDecoration(radius: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date header
            Row(
              children: [
                const Icon(
                  Icons.calendar_today,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dateStr,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (summary.isToday)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.goldBase.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Hari Ini',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.goldBase,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // Income · Expense
            Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Masuk ${formatCurrency(summary.totalIncome)}',
                  style: const TextStyle(fontSize: 13, color: AppColors.success),
                ),
                const Text('·', style: TextStyle(color: AppColors.textMuted)),
                Text(
                  'Keluar ${formatCurrency(summary.totalExpenses)}',
                  style: const TextStyle(fontSize: 13, color: AppColors.error),
                ),
              ],
            ),

            const SizedBox(height: 4),

            // Net profit · transaction count
            Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Sisa ${formatCurrency(summary.netProfit)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isProfit ? AppColors.success : AppColors.error,
                  ),
                ),
                Text(
                  '· ${summary.transactionCount} trx',
                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context, WidgetRef ref, Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            const Text(
              'Gagal memuat riwayat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(recentSummariesProvider(30)),
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Backward compatibility alias
typedef RiwayatRekapKasScreen = RiwayatScreen;
