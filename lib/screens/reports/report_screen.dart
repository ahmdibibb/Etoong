import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../config/app_theme.dart';
import '../../providers/report_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/chart_widgets.dart';
import '../../widgets/transaction_tile.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  int? _tappedBarIndex;
  String _tappedBarLabel = '';
  int _tappedBarValue = 0;

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(reportFilterProvider);
    final reportAsync = ref.watch(reportDataProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Laporan',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _exportPdf(context, ref),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primarySurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.picture_as_pdf,
                          color: AppTheme.primary, size: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Period tabs
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceDim,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _periodTab('Harian', ReportPeriod.daily, filter.period),
                    _periodTab('Mingguan', ReportPeriod.weekly, filter.period),
                    _periodTab('Bulanan', ReportPeriod.monthly, filter.period),
                    Expanded(
                      flex: 0,
                      child: GestureDetector(
                        onTap: () => _pickCustomDateRange(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: filter.period == ReportPeriod.custom ? AppTheme.navyDark : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                            color: filter.period == ReportPeriod.custom ? Colors.white : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Period subtitle
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  _getPeriodSubtitle(filter),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Stats & content
              reportAsync.when(
                data: (report) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Stat cards row
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: AppTheme.shadowSm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _miniStat(
                              Icons.receipt_long,
                              AppTheme.primary,
                              formatCurrencyShort(report.totalSales),
                              'Pendapatan',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 40,
                            color: AppTheme.border,
                          ),
                          Expanded(
                            child: _miniStat(
                              Icons.shopping_bag_outlined,
                              AppTheme.info,
                              '${report.totalTransactions}',
                              'Transaksi',
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Bar chart
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: AppTheme.shadowSm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Grafik Pendapatan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          // Show tapped bar info
                          if (_tappedBarIndex != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppTheme.primarySurface,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$_tappedBarLabel: ',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    formatCurrency(_tappedBarValue),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 180,
                            child: _buildSimpleBarChart(report, filter.period),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Payment method pie chart
                    PaymentMethodPieChart(
                      cashPercentage: report.cashPercentage,
                      edcPercentage: report.edcPercentage,
                      cashTotal: report.cashTotal,
                      edcTotal: report.edcTotal,
                    ),

                    const SizedBox(height: 20),

                    // Transaction history - capped at 5 with "Lihat Semua"
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Riwayat Transaksi',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        if (report.transactions.length > 5)
                          GestureDetector(
                            onTap: () => _showAllTransactions(context, report),
                            child: const Text(
                              'Lihat Semua',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (report.transactions.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Center(
                          child: Column(
                            children: [
                              Icon(Icons.receipt_long_outlined,
                                  size: 48, color: AppTheme.textMuted),
                              SizedBox(height: 8),
                              Text(
                                'Tidak ada transaksi pada periode ini',
                                style: TextStyle(color: AppTheme.textMuted),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: AppTheme.shadowSm,
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          itemCount: report.transactions.length > 5 ? 5 : report.transactions.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            return TransactionTile(
                              transaction: report.transactions[index],
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 24),
                  ],
                ),
                loading: () => const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getPeriodSubtitle(ReportFilterState filter) {
    final df = DateFormat('dd MMM yyyy');
    switch (filter.period) {
      case ReportPeriod.daily:
        return 'Hari ini, ${df.format(filter.endDate)}';
      case ReportPeriod.weekly:
        final start = filter.endDate.subtract(const Duration(days: 6));
        return '${df.format(start)} - ${df.format(filter.endDate)}';
      case ReportPeriod.monthly:
        return DateFormat('MMMM yyyy').format(filter.endDate);
      case ReportPeriod.custom:
        return '${df.format(filter.startDate)} - ${df.format(filter.endDate)}';
    }
  }

  Widget _periodTab(String label, ReportPeriod period, ReportPeriod current) {
    final isSelected = period == current;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _tappedBarIndex = null;
          });
          if (period == ReportPeriod.monthly) {
            _pickMonth(context);
          } else {
            ref.read(reportFilterProvider.notifier).update(
                ref.read(reportFilterProvider).copyWith(period: period, endDate: DateTime.now()));
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.navyDark : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : AppTheme.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniStat(IconData icon, Color color, String value, String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildSimpleBarChart(ReportData report, ReportPeriod period) {
    final Map<String, int> totals = {};
    List<String> labels = [];

    if (period == ReportPeriod.daily) {
      // 10:00 to 23:00
      labels = ['10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20', '21', '22', '23'];
      for (var tx in report.transactions) {
        final hour = tx.createdAt.toLocal().hour;
        if (hour >= 10 && hour <= 23) {
          final label = hour.toString();
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      }
    } else if (period == ReportPeriod.monthly) {
      // Days of the month
      final daysInMonth = DateTime(report.startDate.year, report.startDate.month + 1, 0).day;
      for (int i = 1; i <= daysInMonth; i++) {
        labels.add(i.toString());
      }
      for (var tx in report.transactions) {
        final day = tx.createdAt.toLocal().day.toString();
        totals[day] = ((totals[day] ?? 0) + tx.totalAmount).toInt();
      }
    } else if (period == ReportPeriod.weekly) {
      labels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
      for (var tx in report.transactions) {
        final dayIndex = tx.createdAt.toLocal().weekday - 1;
        final label = labels[dayIndex];
        totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
      }
    } else {
      // Custom - group by date
      final days = report.endDate.difference(report.startDate).inDays + 1;
      if (days <= 14) {
        for (int i = 0; i < days; i++) {
          final d = report.startDate.add(Duration(days: i));
          labels.add('${d.day}/${d.month}');
        }
        for (var tx in report.transactions) {
          final d = tx.createdAt.toLocal();
          final label = '${d.day}/${d.month}';
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      } else {
        labels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
        for (var tx in report.transactions) {
          final dayIndex = tx.createdAt.toLocal().weekday - 1;
          final label = labels[dayIndex];
          totals[label] = ((totals[label] ?? 0) + tx.totalAmount).toInt();
        }
      }
    }

    final maxVal = totals.values.isEmpty
        ? 1
        : totals.values.reduce((a, b) => a > b ? a : b);

    final bool isCompact = labels.length > 10;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: labels.asMap().entries.map((entry) {
        final index = entry.key;
        final label = entry.value;
        final value = totals[label] ?? 0;
        final height = maxVal > 0 ? (value / maxVal) * 140 : 0.0;
        final isTapped = _tappedBarIndex == index;

        return Expanded(
          child: GestureDetector(
            onTap: () {
              setState(() {
                _tappedBarIndex = index;
                _tappedBarLabel = period == ReportPeriod.daily ? 'Jam $label:00' : label;
                _tappedBarValue = value;
              });
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: isCompact ? 10 : 28,
                  height: height.clamp(4, 140).toDouble(),
                  decoration: BoxDecoration(
                    color: isTapped ? AppTheme.navyDark : AppTheme.primary,
                    borderRadius: BorderRadius.circular(isCompact ? 3 : 6),
                  ),
                ),
                const SizedBox(height: 6),
                if (!isCompact || index % 2 == 0 || labels.length <= 14)
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: isCompact ? 7 : 10,
                      color: isTapped ? AppTheme.navyDark : AppTheme.textMuted,
                      fontWeight: isTapped ? FontWeight.w700 : FontWeight.w400,
                    ),
                  )
                else
                  const SizedBox(height: 10),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showAllTransactions(BuildContext context, ReportData report) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle bar
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Semua Transaksi (${report.transactions.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: report.transactions.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    return TransactionTile(
                      transaction: report.transactions[index],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonth(BuildContext context) async {
    final filter = ref.read(reportFilterProvider);
    final now = DateTime.now();

    // Show a simple month picker dialog
    final selectedMonth = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        int selectedYear = filter.endDate.year;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setDialogState(() => selectedYear--);
                  },
                ),
                Text(
                  '$selectedYear',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: selectedYear < now.year
                      ? () {
                          setDialogState(() => selectedYear++);
                        }
                      : null,
                ),
              ],
            ),
            content: SizedBox(
              width: 300,
              height: 200,
              child: GridView.count(
                crossAxisCount: 3,
                childAspectRatio: 2,
                children: List.generate(12, (index) {
                  final month = index + 1;
                  final isDisabled = selectedYear == now.year && month > now.month;
                  final isCurrent = selectedYear == filter.endDate.year && month == filter.endDate.month && filter.period == ReportPeriod.monthly;
                  return GestureDetector(
                    onTap: isDisabled ? null : () {
                      Navigator.pop(ctx, DateTime(selectedYear, month, 15));
                    },
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isCurrent ? AppTheme.navyDark : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent ? AppTheme.navyDark : (isDisabled ? Colors.grey.shade200 : AppTheme.border),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          DateFormat('MMM').format(DateTime(2024, month)),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                            color: isDisabled ? Colors.grey.shade300 : (isCurrent ? Colors.white : AppTheme.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      },
    );

    if (selectedMonth != null) {
      ref.read(reportFilterProvider.notifier).update(
        filter.copyWith(
          period: ReportPeriod.monthly,
          endDate: selectedMonth,
        ),
      );
    }
  }

  Future<void> _pickCustomDateRange(BuildContext context) async {
    final filter = ref.read(reportFilterProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: filter.startDate,
        end: filter.endDate,
      ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.primary,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _tappedBarIndex = null;
      });
      ref.read(reportFilterProvider.notifier).update(filter.copyWith(
            period: ReportPeriod.custom,
            startDate: picked.start,
            endDate: picked.end,
          ));
    }
  }

  Future<void> _exportPdf(BuildContext context, WidgetRef ref) async {
    final reportAsync = ref.read(reportDataProvider);
    final settings = ref.read(settingsProvider);
    final filter = ref.read(reportFilterProvider);

    reportAsync.whenData((report) async {
      final pdf = pw.Document();
      final dateFormat = DateFormat('dd MMM yyyy, HH:mm');

      String periodLabel;
      String periodRange;
      String fileName;

      switch (filter.period) {
        case ReportPeriod.daily:
          periodLabel = 'Laporan Penjualan Harian';
          periodRange = DateFormat('dd MMMM yyyy').format(filter.endDate);
          fileName = 'Laporan_Harian_${DateFormat('yyyyMMdd').format(filter.endDate)}';
          break;
        case ReportPeriod.weekly:
          periodLabel = 'Laporan Penjualan Mingguan';
          final start = filter.endDate.subtract(const Duration(days: 6));
          periodRange = '${DateFormat('dd MMM yyyy').format(start)} - ${DateFormat('dd MMM yyyy').format(filter.endDate)}';
          fileName = 'Laporan_Mingguan_${DateFormat('yyyyMMdd').format(start)}-${DateFormat('yyyyMMdd').format(filter.endDate)}';
          break;
        case ReportPeriod.monthly:
          periodLabel = 'Laporan Penjualan Bulanan';
          periodRange = DateFormat('MMMM yyyy').format(filter.endDate);
          fileName = 'Laporan_Bulanan_${DateFormat('yyyyMM').format(filter.endDate)}';
          break;
        case ReportPeriod.custom:
          periodLabel = 'Laporan Penjualan';
          periodRange = '${DateFormat('dd MMM yyyy').format(filter.startDate)} - ${DateFormat('dd MMM yyyy').format(filter.endDate)}';
          fileName = 'Laporan_${DateFormat('yyyyMMdd').format(filter.startDate)}_${DateFormat('yyyyMMdd').format(filter.endDate)}';
          break;
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (ctx) => [
            pw.Header(
              level: 0,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    periodLabel,
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    settings.storeName.isNotEmpty ? settings.storeName : 'Kedai Kopi Rahasia',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (settings.storeAddress.isNotEmpty)
                    pw.Text(
                      settings.storeAddress,
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  if (settings.storePhone.isNotEmpty)
                    pw.Text(
                      'Telp: ${settings.storePhone}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Periode: $periodRange',
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'Dicetak: ${DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Ringkasan',
                      style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 8),
                  _pdfRow('Total Penjualan',
                      formatCurrency(report.totalSales)),
                  _pdfRow('Jumlah Transaksi',
                      '${report.totalTransactions}'),
                  pw.SizedBox(height: 8),
                  pw.Text('Metode Pembayaran:',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold)),
                  _pdfRow('Tunai',
                      '${report.cashCount} transaksi (${formatCurrency(report.cashTotal)})'),
                  _pdfRow('QRIS/EDC',
                      '${report.edcCount} transaksi (${formatCurrency(report.edcTotal)})'),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text('Detail Transaksi',
                style: pw.TextStyle(
                    fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            if (report.transactions.isEmpty)
              pw.Center(
                child: pw.Text('Tidak ada transaksi pada periode ini',
                    style: const pw.TextStyle(fontSize: 10)),
              )
            else
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 8),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey300),
                cellHeight: 28,
                columnWidths: {
                  0: const pw.FlexColumnWidth(2.5),
                  1: const pw.FlexColumnWidth(2.5),
                  2: const pw.FlexColumnWidth(1.5),
                  3: const pw.FlexColumnWidth(2),
                },
                headers: ['Invoice', 'Tanggal', 'Metode', 'Total'],
                data: report.transactions
                    .map((tx) => [
                          tx.invoiceNumber,
                          dateFormat.format(tx.createdAt.toLocal()),
                          tx.paymentMethod,
                          formatCurrency(tx.totalAmount),
                        ])
                    .toList(),
              ),
          ],
        ),
      );

      await Printing.layoutPdf(
        name: fileName,
        onLayout: (format) async => pdf.save(),
      );
    });
  }

  pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
          pw.Text(value,
              style: pw.TextStyle(
                  fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }
}
