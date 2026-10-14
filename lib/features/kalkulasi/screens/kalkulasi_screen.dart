import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/hamburger_button.dart';
import '../../../widgets/app_drawer.dart';
import '../providers/kalkulasi_providers.dart';
import '../widgets/summary_card.dart';
import '../models/daily_expense.dart';

class KalkulasiScreen extends ConsumerStatefulWidget {
  const KalkulasiScreen({super.key});

  @override
  ConsumerState<KalkulasiScreen> createState() => _KalkulasiScreenState();
}

class _KalkulasiScreenState extends ConsumerState<KalkulasiScreen> {
  DateTime _selectedDate = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(dailySummaryProvider(_selectedDate));

    return Scaffold(
      backgroundColor: AppTheme.background,
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: () => openAppDrawer(context),
          tooltip: 'Buka Menu',
        ),
        title: const Text('Kalkulasi Harian'),
        actions: [
          // Date picker button
          IconButton(
            icon: const Icon(Icons.calendar_month_rounded),
            onPressed: () => _selectDate(context),
            tooltip: 'Pilih Tanggal',
          ),
          // History button
          IconButton(
            icon: const Icon(Icons.history_rounded),
            onPressed: () {
              context.push('/kalkulasi/riwayat');
            },
            tooltip: 'Riwayat',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dailySummaryProvider(_selectedDate));
        },
        child: summaryAsync.when(
          data: (summary) => _buildContent(context, summary),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 64,
                  color: AppTheme.error.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 16),
                Text(
                  'Gagal memuat data',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  error.toString(),
                  style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () {
                    ref.invalidate(dailySummaryProvider(_selectedDate));
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final result = await context.push('/kalkulasi/tambah');
          if (result == true && mounted) {
            // Refresh summary after adding expense
            ref.invalidate(dailySummaryProvider(_selectedDate));
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Pengeluaran'),
        backgroundColor: AppTheme.primary,
      ),
    );
  }

  Widget _buildContent(BuildContext context, summary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary Card
          SummaryCard(summary: summary),

          const SizedBox(height: 24),

          // Breakdown Pengeluaran Section
          if (summary.expenses.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Rincian Pengeluaran',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(
                  '${summary.expenses.length} item',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Grouped by category
            ...summary.expensesByCategory.entries.map((entry) {
              final categoryName = entry.key;
              final categoryExpenses = entry.value;
              final categoryTotal = summary.getTotalForCategory(categoryName);
              final categoryIcon = categoryExpenses.first.categoryIcon ?? '📦';

              return _buildCategoryGroup(
                context,
                categoryName: categoryName,
                categoryIcon: categoryIcon,
                expenses: categoryExpenses,
                total: categoryTotal,
              );
            }),
          ] else ...[
            // Empty state
            Center(
              child: Container(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_rounded,
                      size: 80,
                      color: AppTheme.textMuted.withValues(alpha: 0.3),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Belum ada pengeluaran hari ini',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap tombol + di bawah untuk menambah pengeluaran',
                      style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 100), // Space for FAB
        ],
      ),
    );
  }

  Widget _buildCategoryGroup(
    BuildContext context, {
    required String categoryName,
    required String categoryIcon,
    required List<DailyExpense> expenses,
    required int total,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.border),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.errorSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(categoryIcon, style: const TextStyle(fontSize: 22)),
          ),
        ),
        title: Text(
          categoryName,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Text(
          '${expenses.length} item',
          style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatCurrency(total),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.error,
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.expand_more_rounded),
          ],
        ),
        children: expenses.map((expense) {
          return _buildExpenseItem(context, expense);
        }).toList(),
      ),
    );
  }

  Widget _buildExpenseItem(BuildContext context, DailyExpense expense) {
    final timeFormat = DateFormat('HH:mm', 'id_ID');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (expense.description != null &&
                    expense.description!.isNotEmpty) ...[
                  Text(
                    expense.description!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  timeFormat.format(expense.createdAt),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatCurrency(expense.amount),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.error,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('id', 'ID'),
    );

    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }
}
