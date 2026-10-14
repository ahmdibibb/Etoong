import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../providers/kalkulasi_providers.dart';
import '../models/daily_summary.dart';

class KalkulasiHistoryScreen extends ConsumerStatefulWidget {
  const KalkulasiHistoryScreen({super.key});

  @override
  ConsumerState<KalkulasiHistoryScreen> createState() =>
      _KalkulasiHistoryScreenState();
}

class _KalkulasiHistoryScreenState
    extends ConsumerState<KalkulasiHistoryScreen> {
  String _selectedFilter = 'Minggu Ini';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Riwayat & Analitik'),
        actions: [
          PopupMenuButton<String>(
            initialValue: _selectedFilter,
            onSelected: (value) {
              setState(() {
                _selectedFilter = value;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'Minggu Ini',
                child: Text('Minggu Ini'),
              ),
              const PopupMenuItem(
                value: 'Bulan Ini',
                child: Text('Bulan Ini'),
              ),
              const PopupMenuItem(
                value: 'Pilih Bulan',
                child: Text('Pilih Bulan'),
              ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Filter Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.filter_list_rounded,
                    color: AppTheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _selectedFilter,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Weekly/Monthly Chart
            _buildChartSection(),

            const SizedBox(height: 24),

            // Daily List
            _buildDailyList(),
          ],
        ),
      ),
    );
  }

  Widget _buildChartSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Grafik Keuangan',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 20),

          // Simple Bar Chart (7 days)
          SizedBox(
            height: 250,
            child: _buildWeeklyChart(),
          ),

          const SizedBox(height: 16),

          // Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildLegend(AppTheme.success, 'Pemasukan'),
              const SizedBox(width: 24),
              _buildLegend(AppTheme.error, 'Pengeluaran'),
              const SizedBox(width: 24),
              _buildLegend(AppTheme.primary, 'Laba'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildWeeklyChart() {
    // Get last 7 days
    final today = DateTime.now();
    final last7Days = List.generate(7, (index) {
      return today.subtract(Duration(days: 6 - index));
    });

    return FutureBuilder<List<DailySummary>>(
      future: _fetchWeeklySummaries(last7Days),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Gagal memuat grafik',
              style: TextStyle(color: AppTheme.error),
            ),
          );
        }

        final summaries = snapshot.data ?? [];
        if (summaries.isEmpty) {
          return const Center(
            child: Text('Tidak ada data'),
          );
        }

        return BarChart(
          BarChartData(
            alignment: BarChartAlignment.spaceAround,
            maxY: _getMaxValue(summaries) * 1.2,
            barTouchData: BarTouchData(enabled: false),
            titlesData: FlTitlesData(
              show: true,
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (value, meta) {
                    if (value.toInt() >= 0 && value.toInt() < summaries.length) {
                      final date = summaries[value.toInt()].date;
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          DateFormat('E', 'id_ID').format(date).substring(0, 2),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      );
                    }
                    return const Text('');
                  },
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 50,
                  getTitlesWidget: (value, meta) {
                    return Text(
                      formatCurrencyShort(value.toInt()),
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppTheme.textMuted,
                      ),
                    );
                  },
                ),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (value) {
                return FlLine(
                  color: AppTheme.border.withValues(alpha: 0.5),
                  strokeWidth: 1,
                );
              },
            ),
            borderData: FlBorderData(show: false),
            barGroups: summaries.asMap().entries.map((entry) {
              final index = entry.key;
              final summary = entry.value;
              
              return BarChartGroupData(
                x: index,
                barRods: [
                  BarChartRodData(
                    toY: summary.totalIncome.toDouble(),
                    color: AppTheme.success,
                    width: 12,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                  BarChartRodData(
                    toY: summary.totalExpenses.toDouble(),
                    color: AppTheme.error,
                    width: 12,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildDailyList() {
    final today = DateTime.now();
    final last7Days = List.generate(7, (index) {
      return today.subtract(Duration(days: index));
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Rincian Harian',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 12),

        ...last7Days.map((date) => _buildDayCard(date)),
      ],
    );
  }

  Widget _buildDayCard(DateTime date) {
    final summaryAsync = ref.watch(dailySummaryProvider(date));
    final dateFormat = DateFormat('EEEE, dd MMM yyyy', 'id_ID');

    return summaryAsync.when(
      data: (summary) {
        final isProfit = summary.netProfit >= 0;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dateFormat.format(date),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _buildMetric(
                      'Masuk',
                      summary.totalIncome,
                      AppTheme.success,
                    ),
                  ),
                  Expanded(
                    child: _buildMetric(
                      'Keluar',
                      summary.totalExpenses,
                      AppTheme.error,
                    ),
                  ),
                  Expanded(
                    child: _buildMetric(
                      'Laba',
                      summary.netProfit,
                      isProfit ? AppTheme.success : AppTheme.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
      loading: () => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (error, stack) => const SizedBox.shrink(),
    );
  }

  Widget _buildMetric(String label, int amount, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.textMuted,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          formatCurrencyShort(amount),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Future<List<DailySummary>> _fetchWeeklySummaries(
    List<DateTime> dates,
  ) async {
    final repository = ref.read(kalkulasiRepositoryProvider);
    final summaries = <DailySummary>[];

    for (final date in dates) {
      try {
        final summary = await repository.getDailySummary(date);
        summaries.add(summary);
      } catch (e) {
        // Add empty summary on error
        summaries.add(DailySummary(
          date: date,
          totalIncome: 0,
          totalExpenses: 0,
          netProfit: 0,
          transactionCount: 0,
          expenses: [],
        ));
      }
    }

    return summaries;
  }

  double _getMaxValue(List<DailySummary> summaries) {
    double max = 0;
    for (final summary in summaries) {
      if (summary.totalIncome > max) max = summary.totalIncome.toDouble();
      if (summary.totalExpenses > max) max = summary.totalExpenses.toDouble();
    }
    return max > 0 ? max : 100000;
  }
}
