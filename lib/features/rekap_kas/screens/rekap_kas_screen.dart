import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_drawer.dart';
import '../../../widgets/hamburger_button.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import '../providers/rekap_kas_providers.dart';
import '../../../utils/date_format.dart';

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
    final selectedDate = ref.watch(selectedDateProvider);
    final normalizedDate = _normalizeDate(selectedDate);
    final isToday = _isToday(selectedDate);
    final summaryAsync = ref.watch(dailySummaryProvider(normalizedDate));

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      // Di tablet navigasi sudah ada di rail, drawer tidak dipakai.
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            _buildTopBar(selectedDate, isToday),

            // ─── Date Navigator Strip ───
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: _buildDateNavBar(selectedDate, isToday),
            ),

            // ─── Main Content ───
            Expanded(
              child: summaryAsync.when(
                data: (summary) =>
                    _buildContent(summary, normalizedDate, isToday),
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

  // ─── Header Top Bar ───
  Widget _buildTopBar(DateTime selectedDate, bool isToday) {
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
                  'Rekap Kas',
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
          // Riwayat Button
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
    bool isToday,
  ) {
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
              child: _buildSummaryPanel(summary, normalizedDate, isToday),
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 20, 20),
              child: _buildExpensePanel(summary, normalizedDate, isToday),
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
          // ── Hero Sisa Kas Card ──
          _buildHeroCashCard(summary),

          const SizedBox(height: 12),

          // ── Rincian Arus Kas (Breakdown Table) ──
          _buildCashFlowBreakdownCard(summary),

          const SizedBox(height: 18),

          // ── Section Header: Pengeluaran Operasional ──
          _buildExpenseHeader(
            summary,
            normalizedDate,
            isToday,
            showAddButton: true,
          ),

          const SizedBox(height: 10),

          // ── List Pengeluaran ──
          if (summary.expenses.isEmpty)
            _buildEmptyExpensesState(isToday, normalizedDate)
          else
            ...summary.expenses.map(
              (e) => _buildExpenseItem(e, summary.isLocked, normalizedDate),
            ),
        ],
      ),
    );
  }

  // ─── Hero Sisa Kas Operasional Card ───
  void _openAddExpense(DateTime normalizedDate) async {
    final result = await context.push<bool>('/rekap-kas/tambah');
    if (result == true) {
      ref.invalidate(dailySummaryProvider(normalizedDate));
      ref.invalidate(reportDataProvider);
    }
  }

  // ─── Panel kiri tablet: ringkasan kas + tombol catat ───
  Widget _buildSummaryPanel(
    DailySummary summary,
    DateTime normalizedDate,
    bool isToday,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _buildHeroCashCard(summary),
              const SizedBox(height: 12),
              _buildCashFlowBreakdownCard(summary),
            ],
          ),
        ),
        if (isToday) ...[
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
    bool isToday,
  ) {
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
              showAddButton: false,
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: summary.expenses.isEmpty
                  ? [_buildEmptyExpensesState(isToday, normalizedDate)]
                  : summary.expenses
                        .map(
                          (e) => _buildExpenseItem(
                            e,
                            summary.isLocked,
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

  // ─── Hero Sisa Kas Operasional Card ───
  Widget _buildHeroCashCard(DailySummary summary) {
    final isSurplus = summary.netProfit >= 0;
    final int effectiveGross = summary.grossIncome > 0
        ? summary.grossIncome
        : (summary.totalIncome - summary.totalDiscount + summary.totalTax);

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: isSurplus
                            ? const Color(0xFF34D399)
                            : const Color(0xFFF87171),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'SISA KAS OPERASIONAL',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF94A3B8),
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isSurplus
                      ? const Color(0x2610B981)
                      : const Color(0x26EF4444),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isSurplus ? 'SURPLUS KAS' : 'DEFISIT KAS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isSurplus
                        ? const Color(0xFF34D399)
                        : const Color(0xFFF87171),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            formatCurrency(summary.netProfit),
            style: GoogleFonts.inter(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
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
                // Inflow
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.arrow_downward_rounded,
                            size: 13,
                            color: Color(0xFF34D399),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Kas Masuk (Gross)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFF94A3B8),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatCurrency(effectiveGross),
                          maxLines: 1,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF34D399),
                          ),
                        ),
                      ),
                      Text(
                        '${summary.transactionCount} transaksi POS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 38,
                  color: const Color(0xFF334155),
                ),
                const SizedBox(width: 14),
                // Outflow
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.arrow_upward_rounded,
                            size: 13,
                            color: Color(0xFFF87171),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Kas Keluar (Biaya)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFF94A3B8),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatCurrency(summary.totalExpenses),
                          maxLines: 1,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFF87171),
                          ),
                        ),
                      ),
                      Text(
                        '${summary.expenses.length} item tercatat',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Rincian Arus Kas Card ───
  Widget _buildCashFlowBreakdownCard(DailySummary summary) {
    final hasDiscount = summary.totalDiscount > 0;
    final hasTax = summary.totalTax > 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rincian Pendapatan POS',
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          _buildRowItem(
            label: 'Penjualan Subtotal',
            value: formatCurrency(summary.totalIncome),
            valueColor: const Color(0xFF0F172A),
          ),
          if (hasDiscount) ...[
            const SizedBox(height: 8),
            _buildRowItem(
              label: 'Diskon Diberikan',
              value: '- ${formatCurrency(summary.totalDiscount)}',
              valueColor: const Color(0xFFD97706),
            ),
          ],
          if (hasTax) ...[
            const SizedBox(height: 8),
            _buildRowItem(
              label: 'Pajak Terkumpul',
              value: '+ ${formatCurrency(summary.totalTax)}',
              valueColor: const Color(0xFF0284C7),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: Color(0xFFE2E8F0)),
          ),
          _buildRowItem(
            label: 'Total Masuk Kas',
            value: formatCurrency(
              summary.grossIncome > 0
                  ? summary.grossIncome
                  : (summary.totalIncome - summary.totalDiscount + summary.totalTax),
            ),
            valueColor: const Color(0xFF0F172A),
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildRowItem({
    required String label,
    required String value,
    required Color valueColor,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: isBold ? 13 : 12.5,
              fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
              color: isBold ? const Color(0xFF0F172A) : const Color(0xFF64748B),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              maxLines: 1,
              style: GoogleFonts.inter(
                fontSize: isBold ? 14 : 13,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Expense Item Tile ───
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
            child: Text(
              iconEmoji,
              style: const TextStyle(fontSize: 20),
            ),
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
                Text(
                  'Pukul $timeStr WIB',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF94A3B8),
                  ),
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
          style: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF475569)),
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
              content: Text('Gagal menghapus: $e'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
    return false;
  }

  // ─── Empty Expenses State ───
  Widget _buildEmptyExpensesState(bool isToday, DateTime normalizedDate) {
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
          if (isToday) ...[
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
            const Icon(Icons.error_outline_rounded, size: 44, color: AppColors.error),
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
              '$error',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                ref.invalidate(dailySummaryProvider(normalizedDate));
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text('Coba Lagi', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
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
