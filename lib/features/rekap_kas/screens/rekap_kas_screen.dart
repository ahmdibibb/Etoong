import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../models/store_member.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_drawer.dart';
import '../../../widgets/hamburger_button.dart';
import '../../../screens/access/permission_gate_screen.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import '../providers/rekap_kas_providers.dart';
import '../repositories/rekap_kas_repository.dart';
import '../../../utils/date_format.dart';
import '../../cash_shift/providers/cash_shift_providers.dart';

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
    if (newDate.isAfter(DateRange.nowJakarta())) return;
    ref.read(selectedDateProvider.notifier).select(newDate);
  }

  DateTime _normalizeDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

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
      return canRecord ? _buildCompactScaffold() : _buildNoAccessScaffold();
    }
    return _buildFullScaffold(access);
  }

  Widget _buildFullScaffold(StoreAccess access) {
    final selectedDate = ref.watch(selectedDateProvider);
    final normalizedDate = _normalizeDate(selectedDate);
    final isToday = _isToday(selectedDate);
    final summaryAsync = ref.watch(dailySummaryProvider(normalizedDate));
    final canManage = access.can(Perm.expensesManage);
    final canRecord = access.can(Perm.expensesRecord);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      // Di tablet navigasi sudah ada di rail, drawer tidak dipakai.
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            _buildTopBar(
              selectedDate,
              showManageCategory: canManage,
              showHistory: access.can(Perm.reportsView),
            ),

            // ─── Date Navigator Strip ───
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: _buildDateNavBar(selectedDate, isToday),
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
                ),
                loading: () => const Center(
                  child: CircularProgressIndicator(color: Color(0xFF0F172A)),
                ),
                error: (err, _) => _buildError(err, normalizedDate),
              ),
            ),
          ],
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

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(
              today,
              title: 'Pengeluaran Saya Hari Ini',
              showManageCategory: false,
              showHistory: false,
            ),
            Expanded(
              child: expensesAsync.when(
                data: (expenses) => _buildCompactContent(expenses, today),
                loading: () => const Center(
                  child: CircularProgressIndicator(color: Color(0xFF0F172A)),
                ),
                error: (err, _) => _buildCompactError(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactContent(List<DailyExpense> expenses, DateTime today) {
    return RefreshIndicator(
      color: const Color(0xFF0F172A),
      backgroundColor: Colors.white,
      onRefresh: () async => ref.invalidate(todayExpensesProvider),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: () => _openAddExpense(today, compact: true),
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
          const SizedBox(height: 18),
          Text(
            '${expenses.length} pengeluaran hari ini',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          if (expenses.isEmpty)
            _buildCompactEmptyState()
          else
            ...expenses.map((e) => _buildExpenseItem(e, true, today)),
        ],
      ),
    );
  }

  Widget _buildCompactEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 32,
            color: Color(0xFF64748B),
          ),
          const SizedBox(height: 10),
          Text(
            'Belum ada pengeluaran hari ini',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Gagal Memuat Pengeluaran',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(todayExpensesProvider),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Coba Lagi',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoAccessScaffold() {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: const Center(child: Text('Anda tidak memiliki akses Rekap Kas.')),
    );
  }

  // ─── Header Top Bar ───
  Widget _buildTopBar(
    DateTime selectedDate, {
    String title = 'Rekap Kas',
    bool showManageCategory = true,
    bool showHistory = true,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          const AppHamburgerButton(),
          const SizedBox(width: 10),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  AppDateFormat.dayDateLongId.format(selectedDate),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // Kelola Kategori Button
          if (showManageCategory) ...[
            IconButton(
              onPressed: () => context.push('/rekap-kas/kategori'),
              icon: const Icon(Icons.category_outlined, size: 21),
              tooltip: 'Kelola Kategori',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(38, 38),
              ),
            ),
            const SizedBox(width: 6),
          ],
          // Riwayat Button
          if (showHistory)
            IconButton(
              onPressed: () => context.push('/rekap-kas/riwayat'),
              icon: const Icon(Icons.history_rounded, size: 21),
              tooltip: 'Riwayat Harian',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(38, 38),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Date Navigation Bar ───
  Widget _buildDateNavBar(DateTime selectedDate, bool isToday) {
    final isNextDisabled = _isTomorrow(selectedDate) || isToday;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          // Previous day button
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
            onPressed: () => _shiftDate(selectedDate, -1),
            tooltip: 'Hari Sebelumnya',
            color: const Color(0xFF0F172A),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
          // Center clickable date pill
          Expanded(
            child: InkWell(
              onTap: () => _pickDate(selectedDate),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 15,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 8),
                    // Tanggal dan label boleh menyusut: pada ponsel sempit atau
                    // text scale besar keduanya tidak lagi muat berdampingan.
                    Flexible(
                      child: Text(
                        AppDateFormat.dateShortId.format(selectedDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isToday
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isToday
                                  ? Icons.check_circle_outline
                                  : Icons.lock_outline,
                              size: 11,
                              color: isToday
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFD97706),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                isToday ? 'Hari Ini' : 'Arsip',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isToday
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Next day button
          IconButton(
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 24,
              color: isNextDisabled
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF0F172A),
            ),
            onPressed: isNextDisabled
                ? null
                : () => _shiftDate(selectedDate, 1),
            tooltip: 'Hari Berikutnya',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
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
              child: _buildSummaryPanel(
                summary,
                normalizedDate,
                isToday,
                canRecord: canRecord,
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 20, 20),
              child: _buildExpensePanel(
                summary,
                normalizedDate,
                isToday,
                canDelete: canDelete,
                canRecord: canRecord,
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
          _buildExpenseSummaryCard(summary),

          if (ref.watch(activeShiftProvider).asData?.value == null) ...[
            const SizedBox(height: 10),
            _buildShiftHint(),
          ],

          const SizedBox(height: 18),

          // ── Section Header: Pengeluaran Operasional ──
          _buildExpenseHeader(
            summary,
            normalizedDate,
            isToday,
            showAddButton: canRecord,
          ),

          const SizedBox(height: 10),

          // ── List Pengeluaran ──
          if (summary.expenses.isEmpty)
            _buildEmptyExpensesState(isToday, normalizedDate, canRecord)
          else
            ...summary.expenses.map(
              (e) => _buildExpenseItem(
                e,
                summary.isLocked || !canDelete,
                normalizedDate,
              ),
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
              _buildExpenseSummaryCard(summary),
              if (ref.watch(activeShiftProvider).asData?.value == null) ...[
                const SizedBox(height: 10),
                _buildShiftHint(),
              ],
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

  // ─── Panel kanan tablet: daftar pengeluaran ───
  Widget _buildExpensePanel(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday, {
    required bool canDelete,
    required bool canRecord,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
            child: _buildExpenseHeader(
              summary,
              normalizedDate,
              isToday,
              showAddButton: canRecord,
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: summary.expenses.isEmpty
                  ? [
                      _buildEmptyExpensesState(
                        isToday,
                        normalizedDate,
                        canRecord,
                      ),
                    ]
                  : summary.expenses
                        .map(
                          (e) => _buildExpenseItem(
                            e,
                            summary.isLocked || !canDelete,
                            normalizedDate,
                          ),
                        )
                        .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseHeader(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday, {
    required bool showAddButton,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Judul boleh menyusut: di panel tablet lebarnya hanya setengah layar.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pengeluaran Operasional',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                isToday
                    ? 'Pengeluaran hari ini yang mengurangi saldo kas'
                    : 'Pengeluaran tanggal ${AppDateFormat.dateLongId.format(summary.date)}',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFF64748B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${summary.expenses.length} Item',
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF475569),
                ),
              ),
            ),
            if (showAddButton && isToday && summary.expenses.isNotEmpty) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _openAddExpense(normalizedDate),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Catat',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildExpenseSummaryCard(DailySummary summary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL PENGELUARAN',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF94A3B8),
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatCurrency(summary.totalExpenses),
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.expenses.length} pengeluaran tercatat',
            maxLines: 2,
            style: GoogleFonts.inter(
              fontSize: 11,
              color: const Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _expenseSourceAmount(
                    'Uang laci',
                    summary.drawerExpenses,
                  ),
                ),
                Container(width: 1, height: 38, color: const Color(0xFF334155)),
                const SizedBox(width: 14),
                Expanded(
                  child: _expenseSourceAmount(
                    'Di luar laci',
                    summary.nonDrawerExpenses,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _expenseSourceAmount(String label, int amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(
            fontSize: 11,
            color: const Color(0xFF94A3B8),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatCurrency(amount),
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShiftHint() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: Color(0xFF9A3412),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Buka kasir dulu sebelum mencatat pengeluaran.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: const Color(0xFF9A3412),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Expense Item Tile ───
  Widget _fundSourceBadge(DailyExpense expense) {
    final isDrawer = expense.isDrawerFund;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDrawer ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        expense.fundSourceLabel,
        style: GoogleFonts.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: isDrawer ? const Color(0xFF92400E) : const Color(0xFF475569),
        ),
      ),
    );
  }

  Widget _buildExpenseItem(
    DailyExpense expense,
    bool locked,
    DateTime normalizedDate,
  ) {
    final timeStr = AppDateFormat.timeHm.format(expense.createdAt);
    final iconEmoji = expense.categoryIcon ?? '📦';

    final tile = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          // Emoji avatar box
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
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
                  expense.categoryName ?? 'Pengeluaran Umum',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (expense.description != null &&
                    expense.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    expense.description!.trim(),
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Pukul $timeStr WIB',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                    _fundSourceBadge(expense),
                    if (expense.fundSourceNote?.trim().isNotEmpty == true)
                      Text(
                        expense.fundSourceNote!.trim(),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          // Amount
          // Nominal boleh menyusut: dengan nominal puluhan juta dan text scale
          // besar, teks ini dulu mendorong baris melewati lebar kartu.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '- ${formatCurrency(expense.amount)}',
                maxLines: 1,
                style: GoogleFonts.inter(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFEF4444),
                ),
              ),
            ),
          ),
          if (!locked) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: Color(0xFF94A3B8),
              ),
              onPressed: () => _confirmDelete(expense, normalizedDate),
              tooltip: 'Hapus Pengeluaran',
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
          ],
        ],
      ),
    );

    if (locked) return tile;

    return Dismissible(
      key: Key(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(expense, normalizedDate),
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: const Color(0xFFEF4444),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Catatan pengeluaran berhasil dihapus'),
              behavior: SnackBarBehavior.floating,
            ),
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

  // ─── Empty Expenses State ───
  Widget _buildEmptyExpensesState(
    bool isToday,
    DateTime normalizedDate,
    bool canRecord,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 24,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Belum Ada Pengeluaran',
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isToday
                ? 'Biaya operasional seperti belanja bahan, listrik, atau bensin dapat dicatat di sini.'
                : 'Tidak ada catatan pengeluaran operasional pada tanggal ini.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              color: const Color(0xFF64748B),
              height: 1.4,
            ),
          ),
          if (isToday && canRecord) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () async {
                final result = await context.push<bool>('/rekap-kas/tambah');
                if (result == true) {
                  ref.invalidate(dailySummaryProvider(normalizedDate));
                  ref.invalidate(reportDataProvider);
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                'Catat Pengeluaran Baru',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0F172A),
                side: const BorderSide(color: Color(0xFF0F172A)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Error State ───
  Widget _buildError(Object error, DateTime normalizedDate) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Gagal Memuat Rekap Kas',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              userMessage(error),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                ref.invalidate(dailySummaryProvider(normalizedDate));
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Coba Lagi',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
