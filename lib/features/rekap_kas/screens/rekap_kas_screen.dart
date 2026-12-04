import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/store_member.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';
import '../../../widgets/permission_gate_screen.dart';
import '../../cash_shift/providers/cash_register_status_provider.dart';
import '../../cash_shift/providers/cash_shift_providers.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import '../providers/rekap_kas_providers.dart';
import '../repositories/rekap_kas_repository.dart';
import '../widgets/cash_in_out_sheet.dart';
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
              primary: AppColors.primary,
              onPrimary: AppColors.onPrimary,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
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
    final isTablet = context.isTablet;

    final headerActions = <Widget>[
      if (isTablet && isToday && canRecord)
        FilledButton.icon(
          onPressed: () => _openAddExpense(normalizedDate),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Catat Pengeluaran'),
        ),
      if (canManage)
        IconButton(
          onPressed: () => context.push('/rekap-kas/kategori'),
          icon: const Icon(Icons.category_outlined, size: 21),
          tooltip: 'Kelola Kategori',
          color: AppColors.textPrimary,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            minimumSize: const Size(48, 48),
          ),
        ),
      if (access.can(Perm.reportsView))
        IconButton(
          onPressed: () => context.push('/rekap-kas/riwayat'),
          icon: const Icon(Icons.history_rounded, size: 21),
          tooltip: 'Riwayat Harian',
          color: AppColors.textPrimary,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            minimumSize: const Size(48, 48),
          ),
        ),
    ];

    return AppPage(
      scrollable: false,
      title: 'Rekap Kas',
      subtitle: AppDateFormat.dayDateLongId.format(selectedDate),
      actions: headerActions,
      onRefresh: () async {
        ref.invalidate(dailySummaryProvider(normalizedDate));
        ref.invalidate(reportDataProvider);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: RekapKasDateNavBar(
              selectedDate: selectedDate,
              isToday: isToday,
              isNextDisabled: _isTomorrow(selectedDate) || isToday,
              onPrevDay: () => _shiftDate(selectedDate, -1),
              onNextDay: () => _shiftDate(selectedDate, 1),
              onPickDate: () => _pickDate(selectedDate),
            ),
          ),
          Expanded(
            child: summaryAsync.when(
              data: (summary) => _buildContent(
                summary,
                normalizedDate,
                isToday,
                canDelete: canManage,
                canRecord: canRecord,
                canCashMovement: access.can(Perm.shiftCashMovement),
                occupiedNotice: occupied
                    ? RekapKasRegisterWarningBanner(status: status)
                    : null,
              ),
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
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
    final canCashMovement = ref.watch(canProvider(Perm.shiftCashMovement));

    return AppPage(
      scrollable: false,
      title: 'Pengeluaran Saya Hari Ini',
      subtitle: AppDateFormat.dayDateLongId.format(today),
      onRefresh: () async => ref.invalidate(todayExpensesProvider),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canCashMovement) _cashMovementActions(paddingBottom: 12),
          Expanded(
            child: expensesAsync.when(
              data: (expenses) => RekapKasCompactContent(
                expenses: expenses,
                onRefresh: () async => ref.invalidate(todayExpensesProvider),
                onAdd: occupied
                    ? null
                    : () => _openAddExpense(today, compact: true),
                notice: occupied
                    ? RekapKasRegisterWarningBanner(status: status)
                    : null,
                onDelete: (expense) => _confirmDelete(expense, today),
              ),
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
              error: (err, _) => RekapKasCompactErrorView(
                onRetry: () => ref.invalidate(todayExpensesProvider),
              ),
            ),
          ),
        ],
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
    required bool canCashMovement,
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
              padding: const EdgeInsets.only(right: 10, bottom: 20),
              child: _buildSummaryPanel(
                summary,
                isToday,
                canRecord: canRecord,
                canCashMovement: canCashMovement,
                occupiedNotice: occupiedNotice,
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.only(left: 10, bottom: 20),
              child: RekapKasExpensePanel(
                summary: summary,
                isToday: isToday,
                canDelete: canDelete,
                canRecord: canRecord,
                showEmptyCta: false,
                onAdd: () => _openAddExpense(normalizedDate),
                onDelete: (expense) => _confirmDelete(expense, normalizedDate),
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: () async {
        ref.invalidate(dailySummaryProvider(normalizedDate));
        ref.invalidate(reportDataProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        children: [
          if (occupiedNotice != null) ...[
            occupiedNotice,
            const SizedBox(height: 12),
          ],
          RekapKasExpenseSummaryCard(summary: summary),
          if (canRecord && isToday) ...[
            const SizedBox(height: 12),
            const RekapKasOpenRegisterHint(),
          ],
          if (canRecord && isToday && summary.expenses.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildPrimaryAddButton(normalizedDate),
          ],
          if (canCashMovement) _cashMovementActions(paddingTop: 12),
          const SizedBox(height: 16),

          // ── Section Header: Pengeluaran Operasional ──
          RekapKasExpenseHeader(summary: summary, isToday: isToday),
          const SizedBox(height: 8),

          // ── List Pengeluaran ──
          if (summary.expenses.isEmpty)
            RekapKasEmptyExpenses(
              isToday: isToday,
              canRecord: canRecord,
              showAddCta: true,
              onAdd: () => _openAddExpense(normalizedDate),
            )
          else
            for (var i = 0; i < summary.expenses.length; i++)
              RekapKasExpenseTile.buildItem(
                expense: summary.expenses[i],
                locked: summary.isLocked || !canDelete,
                onDelete: () => _confirmDelete(summary.expenses[i], normalizedDate),
                showBottomDivider: i < summary.expenses.length - 1,
              ),
        ],
      ),
    );
  }

  Widget _buildPrimaryAddButton(DateTime normalizedDate) {
    return FilledButton.icon(
      onPressed: () => _openAddExpense(normalizedDate),
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
      ),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('Catat Pengeluaran'),
    );
  }

  Widget _cashMovementActions({
    double paddingTop = 0,
    double paddingBottom = 0,
  }) {
    final status = ref.watch(cashRegisterStatusProvider);
    final shift = status.shift;
    if (status.mode != CashRegisterMode.open || shift == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: paddingTop, bottom: paddingBottom),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (type, label) in const [
            ('cash_in', 'Kas masuk'),
            ('cash_out', 'Kas keluar'),
          ])
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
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

  // ─── Panel kiri tablet: ringkasan kas & aksi mengikuti tinggi isinya ───
  Widget _buildSummaryPanel(
    DailySummary summary,
    bool isToday, {
    required bool canRecord,
    required bool canCashMovement,
    Widget? occupiedNotice,
  }) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (occupiedNotice != null) ...[
            occupiedNotice,
            const SizedBox(height: 12),
          ],
          RekapKasExpenseSummaryCard(summary: summary),
          if (canRecord && isToday) ...[
            const SizedBox(height: 12),
            const RekapKasOpenRegisterHint(),
          ],
          if (canCashMovement) _cashMovementActions(paddingTop: 12),
        ],
      ),
    );
  }

  Future<bool?> _confirmDelete(
    DailyExpense expense,
    DateTime normalizedDate,
  ) async {
    final textTheme = Theme.of(context).textTheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        ),
        title: Text(
          'Hapus Pengeluaran?',
          style: (textTheme.titleMedium ?? const TextStyle(fontSize: 16))
              .copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
        ),
        content: Text(
          'Yakin ingin menghapus catatan "${expense.description ?? expense.categoryName}" sebesar ${formatCurrency(expense.amount)}?',
          style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
              .copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Batal',
              style: (textTheme.labelLarge ?? const TextStyle(fontSize: 14))
                  .copyWith(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
            ),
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
