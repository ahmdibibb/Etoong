import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/hamburger_button.dart';
import '../providers/rekap_kas_providers.dart';
import '../models/daily_summary.dart';
import '../models/daily_expense.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/date_range.dart';

class RekapKasScreen extends ConsumerStatefulWidget {
  const RekapKasScreen({super.key});

  @override
  ConsumerState<RekapKasScreen> createState() => _RekapKasScreenState();
}

class _RekapKasScreenState extends ConsumerState<RekapKasScreen> {
  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isToday(DateTime date) => _isSameDay(date, DateRange.nowJakarta());

  bool _isTomorrow(DateTime date) {
    final tomorrow = DateRange.nowJakarta().add(const Duration(days: 1));
    return _isSameDay(date, tomorrow) || date.isAfter(tomorrow);
  }

  void _shiftDate(DateTime currentDate, int days) {
    final newDate = currentDate.add(Duration(days: days));
    // Tidak bisa navigasi ke hari yang belum terjadi
    if (newDate.isAfter(DateRange.nowJakarta())) return;
    ref.read(selectedDateProvider.notifier).select(newDate);
  }

  DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context) {
    final selectedDate = ref.watch(selectedDateProvider);
    final normalizedDate = _normalizeDate(selectedDate);
    final isToday = _isToday(selectedDate);
    final summaryAsync = ref.watch(dailySummaryProvider(normalizedDate));

    return Scaffold(
      appBar: AppBar(
        leading: const AppHamburgerButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Rekap Kas',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            Text(
              DateFormat('EEEE, dd MMMM yyyy', 'id_ID').format(selectedDate),
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          if (!isToday)
            TextButton.icon(
              onPressed: () {
                ref.read(selectedDateProvider.notifier).goToToday();
              },
              icon: const Icon(Icons.today, size: 18),
              label: const Text('Hari Ini'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.goldBase,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.category_outlined, size: 22),
            tooltip: 'Kelola Kategori',
            onPressed: () => context.push('/rekap-kas/kategori'),
          ),
          IconButton(
            icon: const Icon(Icons.history_rounded, size: 22),
            tooltip: 'Riwayat',
            onPressed: () => context.push('/rekap-kas/riwayat'),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Date navigation bar ──
          _buildDateNavBar(selectedDate, isToday),

          // ── Content ──
          Expanded(
            child: summaryAsync.when(
              data: (summary) =>
                  _buildContent(summary, normalizedDate, isToday),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => _buildError(err, normalizedDate),
            ),
          ),
        ],
      ),
      // FAB: hanya tampil jika hari ini (tidak terkunci)
      floatingActionButton: isToday
          ? FloatingActionButton.extended(
              onPressed: () async {
                final result = await context.push<bool>('/rekap-kas/tambah');
                if (result == true) {
                  ref.invalidate(dailySummaryProvider(normalizedDate));
                  ref.invalidate(reportDataProvider);
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah Pengeluaran'),
              backgroundColor: AppColors.goldBase,
              foregroundColor: Colors.white,
            )
          : null,
    );
  }

  // ── Date Navigation Bar ──
  Widget _buildDateNavBar(DateTime selectedDate, bool isToday) {
    final isNextDisabled = _isTomorrow(selectedDate) || isToday;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
            onPressed: () => _shiftDate(selectedDate, -1),
            tooltip: 'Hari sebelumnya',
          ),
          Expanded(
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DateFormat('dd MMM yyyy', 'id_ID').format(selectedDate),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (!isToday) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withAlpha(30),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock, size: 12, color: AppColors.warning),
                          const SizedBox(width: 4),
                          Text(
                            'Terkunci',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 28,
              color: isNextDisabled ? AppColors.border : null,
            ),
            onPressed: isNextDisabled
                ? null
                : () => _shiftDate(selectedDate, 1),
            tooltip: 'Hari berikutnya',
          ),
        ],
      ),
    );
  }

  // ── Main Content ──
  Widget _buildContent(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday,
  ) {
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dailySummaryProvider(normalizedDate));
        ref.invalidate(reportDataProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Summary Card ──
          _buildSummaryCard(summary),

          const SizedBox(height: 24),

          // ── Pengeluaran section header ──
          Text(
            isToday
                ? 'Pengeluaran Hari Ini'
                : 'Pengeluaran ${DateFormat('dd MMM yyyy', 'id_ID').format(summary.date)}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.expenses.length} item tercatat',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted),
          ),

          const SizedBox(height: 12),

          // ── Expense list ──
          if (summary.expenses.isEmpty)
            _buildEmptyState(isToday)
          else
            ...summary.expenses.map(
              (e) => _buildExpenseItem(e, summary.isLocked, normalizedDate),
            ),

          // Extra padding for FAB
          if (isToday) const SizedBox(height: 80),
        ],
      ),
    );
  }

  // ── Summary Card ──
  Widget _buildSummaryCard(DailySummary summary) {
    final isProfit = summary.netProfit >= 0;
    final hasDiscount = summary.totalDiscount > 0;
    final hasTax = summary.totalTax > 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppColors.cardDecoration(),
      child: Column(
        children: [
          // Pemasukan (subtotal sebelum diskon dan pajak)
          _buildMetricRow(
            icon: Icons.trending_up_rounded,
            iconColor: AppColors.success,
            iconBgColor: AppColors.successDim,
            label: 'Pemasukan',
            value: formatCurrency(summary.totalIncome),
            valueColor: AppColors.success,
            subtitle: '${summary.transactionCount} transaksi POS',
          ),

          // Diskon (hanya tampil jika ada)
          if (hasDiscount) ...[
            const SizedBox(height: 12),
            _buildBreakdownRow(
              label: 'Diskon',
              value: formatCurrency(summary.totalDiscount),
              valueColor: AppColors.warning,
              isNegative: true,
            ),
          ],

          // Pajak (hanya tampil jika ada)
          if (hasTax) ...[
            const SizedBox(height: 12),
            _buildBreakdownRow(
              label: 'Pajak',
              value: formatCurrency(summary.totalTax),
              valueColor: const Color(0xFF4AACCF), // Light blue from design
              isNegative: false,
            ),
          ],

          // Total Masuk Kas (jika ada diskon atau pajak, tampilkan breakdown)
          if (hasDiscount || hasTax) ...[
            const SizedBox(height: 12),
            _buildBreakdownRow(
              label: 'Total masuk kas',
              value: formatCurrency(summary.grossIncome),
              valueColor: const Color(0xFF1A7A8A), // Dark blue/teal from design
              isBold: true,
            ),
          ],

          const SizedBox(height: 16),

          // Pengeluaran
          _buildMetricRow(
            icon: Icons.trending_down_rounded,
            iconColor: AppColors.error,
            iconBgColor: AppColors.error.withAlpha(25),
            label: 'Pengeluaran',
            value: formatCurrency(summary.totalExpenses),
            valueColor: AppColors.error,
            subtitle: '${summary.expenses.length} item tercatat',
          ),

          const SizedBox(height: 16),

          // Divider
          const Divider(height: 1),

          const SizedBox(height: 16),

          // Sisa kas operasional
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isProfit
                      ? AppColors.successDim
                      : AppColors.error.withAlpha(25),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isProfit
                      ? Icons.emoji_events_rounded
                      : Icons.warning_amber_rounded,
                  size: 20,
                  color: isProfit ? AppColors.success : AppColors.error,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Sisa kas operasional',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                formatCurrency(summary.netProfit),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: isProfit ? AppColors.success : AppColors.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Breakdown Row (for discount/tax/total kas) ──
  Widget _buildBreakdownRow({
    required String label,
    required String value,
    required Color valueColor,
    bool isNegative = false,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 52), // Align with metric row text
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 14 : 13,
              fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
              color: isBold ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            '${isNegative ? '- ' : ''}$value',
            style: TextStyle(
              fontSize: isBold ? 16 : 15,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String label,
    required String value,
    required Color valueColor,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: iconBgColor, shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  // ── Expense Item ──
  Widget _buildExpenseItem(
    DailyExpense expense,
    bool locked,
    DateTime normalizedDate,
  ) {
    final timeStr = DateFormat('HH:mm').format(expense.createdAt);
    final iconEmoji = expense.categoryIcon ?? '📦';

    final tile = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: AppColors.cardDecoration(radius: 12),
      child: Row(
        children: [
          // Category icon
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(iconEmoji, style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 12),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.categoryName ?? 'Lain-lain',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (expense.description != null &&
                    expense.description!.isNotEmpty)
                  Text(
                    expense.description!,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(
                  timeStr,
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),

          // Amount
          Text(
            formatCurrency(expense.amount),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );

    // Swipe-to-delete hanya jika tidak terkunci
    if (locked) return tile;

    return Dismissible(
      key: Key(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(expense, normalizedDate),
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      child: tile,
    );
  }

  Future<bool?> _confirmDelete(
    DailyExpense expense,
    DateTime normalizedDate,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengeluaran?'),
        content: Text(
          'Hapus "${expense.description ?? expense.categoryName}" sebesar ${formatCurrency(expense.amount)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final repository = ref.read(rekapKasRepositoryProvider);
        await repository.deleteExpense(expense.id, expense.expenseDate);
        ref.invalidate(dailySummaryProvider(normalizedDate));
        ref.invalidate(reportDataProvider);

        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Pengeluaran dihapus')));
        }
        return true;
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
        }
      }
    }
    return false;
  }

  // ── Empty State ──
  Widget _buildEmptyState(bool isToday) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 48,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(
            'Belum ada pengeluaran',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppColors.textMuted,
            ),
          ),
          if (isToday)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Tap tombol + untuk mencatat pengeluaran',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }

  // ── Error State ──
  Widget _buildError(Object error, DateTime normalizedDate) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            Text(
              'Gagal memuat data',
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
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                ref.invalidate(dailySummaryProvider(normalizedDate));
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
