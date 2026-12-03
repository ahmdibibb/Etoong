import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/store_member.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_range.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/permission_gate_screen.dart';
import '../../cash_shift/providers/cash_shift_providers.dart';
import '../../cash_shift/providers/cash_register_status_provider.dart';
import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import '../providers/rekap_kas_providers.dart';
import '../repositories/rekap_kas_repository.dart';
import '../widgets/rekap_kas_compact_content.dart';
import '../widgets/rekap_kas_date_nav_bar.dart';
import '../widgets/rekap_kas_empty_expenses.dart';
import '../widgets/rekap_kas_empty_views.dart';
import '../widgets/rekap_kas_error_views.dart';
import '../widgets/rekap_kas_expense_header.dart';
import '../widgets/rekap_kas_expense_panel.dart';
import '../widgets/rekap_kas_expense_summary_card.dart';
import '../widgets/rekap_kas_expense_tile.dart';
import '../widgets/rekap_kas_open_register_hint.dart';
import '../widgets/cash_in_out_sheet.dart';
import '../widgets/rekap_kas_top_bar.dart';

class RekapKasScreen extends ConsumerStatefulWidget {
  const RekapKasScreen({super.key});

  @override
  ConsumerState<RekapKasScreen> createState() => _RekapKasScreenState();
}

class _RekapKasScreenState extends ConsumerState<RekapKasScreen> {
  bool _isTomorrow(DateTime date) {
    final tomorrow = DateRange.nowJakarta().add(const Duration(days: 1));
    return DateRange.isSameDay(date, tomorrow) || date.isAfter(tomorrow);
  }

  void _shiftDate(DateTime currentDate, int days) {
    final newDate = currentDate.add(Duration(days: days));
    if (newDate.isAfter(DateRange.nowJakarta())) return;
    ref.read(selectedDateProvider.notifier).select(newDate);
  }

  Future<void> _pickDate(DateTime currentDate) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime(2023),
      lastDate: DateRange.nowJakarta(),
      helpText: 'Pilih Tanggal Rekap Kas',
      confirmText: 'Pilih',
      cancelText: 'Batal',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0F172A),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      ref.read(selectedDateProvider.notifier).select(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accessAsync = ref.watch(storeAccessProvider);

    // Loading/error izin bukan penolakan: tampilkan status yang dapat
    // dipulihkan supaya pengguna tahu harus menunggu atau mencoba lagi.
    if (accessAsync.hasError) {
      return PermissionGateScreen.error(
        onRetry: () => ref.read(storeAccessProvider.notifier).refresh(),
      );
    }
    if (accessAsync.isLoading && !accessAsync.hasValue) {
      return const PermissionGateScreen.loading();
    }

    final access = accessAsync.value;
    if (access == null) {
      return PermissionGateScreen.error(
        onRetry: () => ref.read(storeAccessProvider.notifier).refresh(),
      );
    }

    final canViewReports = access.can(Perm.reportsView);
    final canRecord = access.can(Perm.expensesRecord);
    if (!canViewReports) {
      return canRecord ? _buildCompactScaffold() : const RekapKasNoAccessView();
    }
    return _buildFullScaffold(access);
  }

  Widget _buildFullScaffold(StoreAccess access) {
    final selectedDate = ref.watch(selectedDateProvider);
    final normalizedDate = DateRange.startOfDay(selectedDate);
    final isToday = DateRange.isToday(selectedDate);
    final summaryAsync = ref.watch(dailySummaryProvider(normalizedDate));
    final canManage = access.can(Perm.expensesManage);
    final status = ref.watch(cashRegisterStatusProvider);
    final occupied = status.mode == CashRegisterMode.openByOther;
    final canRecord = access.can(Perm.expensesRecord) && !occupied;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet
                  ? AppTheme.kMaxPageWidth
                  : double.infinity,
            ),
            child: Column(
              children: [
                // ─── Header Top Bar ───
            RekapKasTopBar(
              selectedDate: selectedDate,
              showManageCategory: canManage,
              showHistory: access.can(Perm.reportsView),
            ),
            if (access.can(Perm.shiftCashMovement)) _cashMovementActions(),

            // ─── Date Navigator Strip ───
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: RekapKasDateNavBar(
                selectedDate: selectedDate,
                isToday: isToday,
                isNextDisabled: _isTomorrow(selectedDate) || isToday,
                onPrevDay: () => _shiftDate(selectedDate, -1),
                onNextDay: () => _shiftDate(selectedDate, 1),
                onPickDate: () => _pickDate(selectedDate),
              ),
            ),

            // ─── Main Content ───
            Expanded(
              child: summaryAsync.when(
                data: (summary) => _buildContent(
                  summary,
                  normalizedDate,
                  isToday,
                  canDelete: canManage,
                  canRecord: canRecord,
                  occupiedNotice: occupied
                      ? CashRegisterNotice(status: status)
                      : null,
                ),
                loading: () => const Center(
                  child: CircularProgressIndicator(color: Color(0xFF0F172A)),
                ),
                error: (err, _) => RekapKasErrorView(
                  error: err,
                  onRetry: () {
                    ref.invalidate(dailySummaryProvider(normalizedDate));
                  },
                ),
              ),
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }

  /// Mode ringkas untuk pemegang `expenses.record` tanpa `reports.view`.
  ///
  /// Tidak mengamati `dailySummaryProvider`; RPC ringkasan menolak Kasir
  /// dengan `42501` sehingga provider itu tidak boleh disentuh sama sekali.
  Widget _buildCompactScaffold() {
    final today = DateRange.nowJakarta();
    final expensesAsync = ref.watch(todayExpensesProvider);
    final status = ref.watch(cashRegisterStatusProvider);
    final occupied = status.mode == CashRegisterMode.openByOther;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet
                  ? AppTheme.kMaxPageWidth
                  : double.infinity,
            ),
            child: Column(
              children: [
                RekapKasTopBar(
                  selectedDate: today,
                  title: 'Pengeluaran Saya Hari Ini',
                  showManageCategory: false,
                  showHistory: false,
                ),
                if (ref.watch(canProvider(Perm.shiftCashMovement)))
                  _cashMovementActions(),
                Expanded(
                  child: expensesAsync.when(
                    data: (expenses) => RekapKasCompactContent(
                      expenses: expenses,
                      onRefresh: () async =>
                          ref.invalidate(todayExpensesProvider),
                      onAdd: occupied
                          ? null
                          : () => _openAddExpense(today, compact: true),
                      notice:
                          occupied ? CashRegisterNotice(status: status) : null,
                      onDelete: (expense) => _confirmDelete(expense, today),
                    ),
                    loading: () => const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    error: (err, _) => RekapKasCompactErrorView(
                      onRetry: () => ref.invalidate(todayExpensesProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Main Scrollable Content ───
  Widget _buildContent(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday, {
    required bool canDelete,
    required bool canRecord,
    Widget? occupiedNotice,
  }) {
    // Tablet: ringkasan dan daftar pengeluaran berdampingan supaya kasir tidak
    // perlu menggulir untuk melihat keduanya.
    if (context.isTablet) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 10, 20),
              child: Column(
                children: [
                  ?occupiedNotice,
                  Expanded(
                    child: _buildSummaryPanel(
                      summary,
                      normalizedDate,
                      isToday,
                      canRecord: canRecord,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 20, 20),
              child: RekapKasExpensePanel(
                summary: summary,
                isToday: isToday,
                canDelete: canDelete,
                canRecord: canRecord,
                onAdd: () => _openAddExpense(normalizedDate),
                onDelete: (expense) => _confirmDelete(expense, normalizedDate),
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      color: const Color(0xFF0F172A),
      backgroundColor: Colors.white,
      onRefresh: () async {
        ref.invalidate(dailySummaryProvider(normalizedDate));
        ref.invalidate(reportDataProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          ?occupiedNotice,
          RekapKasExpenseSummaryCard(summary: summary),

          if (canRecord && isToday) const RekapKasOpenRegisterHint(),

          const SizedBox(height: 18),

          // ── Section Header: Pengeluaran Operasional ──
          RekapKasExpenseHeader(
            summary: summary,
            isToday: isToday,
            showAddButton: canRecord,
            onAdd: () => _openAddExpense(normalizedDate),
          ),

          const SizedBox(height: 10),

          // ── List Pengeluaran ──
          if (summary.expenses.isEmpty)
            RekapKasEmptyExpenses(
              isToday: isToday,
              canRecord: canRecord,
              onAdd: () => _openAddExpense(normalizedDate),
            )
          else
            ...summary.expenses.map(
              (e) => RekapKasExpenseTile.buildItem(
                expense: e,
                locked: summary.isLocked || !canDelete,
                onDelete: () => _confirmDelete(e, normalizedDate),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cashMovementActions() {
    final status = ref.watch(cashRegisterStatusProvider);
    final shift = status.shift;
    if (status.mode != CashRegisterMode.open || shift == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (type, label) in const [
            ('cash_in', 'Kas masuk'),
            ('cash_out', 'Kas keluar'),
          ])
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (_) => CashInOutSheet(shift: shift, type: type),
              ),
              child: Text(label),
            ),
        ],
      ),
    );
  }

  void _openAddExpense(DateTime normalizedDate, {bool compact = false}) async {
    final result = await context.push<bool>('/rekap-kas/tambah');
    if (result != true) return;
    if (compact) {
      ref.invalidate(todayExpensesProvider);
    } else {
      ref.invalidate(dailySummaryProvider(normalizedDate));
    }
    ref.invalidate(reportDataProvider);
  }

  // ─── Panel kiri tablet: ringkasan kas + tombol catat ───
  Widget _buildSummaryPanel(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday, {
    required bool canRecord,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              RekapKasExpenseSummaryCard(summary: summary),
              if (canRecord && isToday) const RekapKasOpenRegisterHint(),
            ],
          ),
        ),
        if (isToday && canRecord) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: () => _openAddExpense(normalizedDate),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                'Catat Pengeluaran',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<bool?> _confirmDelete(
    DailyExpense expense,
    DateTime normalizedDate,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Hapus Pengeluaran?',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        content: Text(
          'Yakin ingin menghapus catatan "${expense.description ?? expense.categoryName}" sebesar ${formatCurrency(expense.amount)}?',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: const Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Batal',
              style: GoogleFonts.inter(
                color: const Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Hapus',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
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
        ref.invalidate(shiftSummaryProvider);
        ref.invalidate(shiftHistoryProvider);

        if (mounted) {
          showOutletChangeNotice(
            context,
            ref,
            'pengeluaran',
            fallbackMessage: 'Catatan pengeluaran berhasil dihapus',
            behavior: SnackBarBehavior.floating,
          );
        }
        return true;
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                RekapKasRepository.serverMessage(
                  e,
                  permissionDenied:
                      'Anda tidak memiliki izin menghapus pengeluaran.',
                  notFound: 'Pengeluaran tidak ditemukan.',
                ),
              ),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.error,
            ),
          );
        }
      }
    }
    return false;
  }
}
