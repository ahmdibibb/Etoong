import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../models/financial_report.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/anchored_select.dart';
import '../../../widgets/app_page.dart';
import '../../../widgets/signed_sales_chart_scale.dart';
import '../../activity_log/models/activity_log_entry.dart';
import '../../devices/providers/device_providers.dart';
import '../../devices/widgets/make_cashier_device_action.dart';
import '../../employees/models/team_member.dart';
import '../../employees/providers/team_providers.dart';
import '../models/business_overview.dart';
import '../models/business_period.dart';
import '../providers/business_overview_provider.dart';

/// Ruang kerja pusat Pemilik (K45): Ringkasan seluruh outlet yang diizinkan.
class BusinessOverviewScreen extends ConsumerStatefulWidget {
  const BusinessOverviewScreen({super.key});

  @override
  ConsumerState<BusinessOverviewScreen> createState() =>
      _BusinessOverviewScreenState();
}

class _BusinessOverviewScreenState
    extends ConsumerState<BusinessOverviewScreen> {
  String? _enteringStoreId;
  BusinessPeriod _kpiPeriod = BusinessPeriod.daily;
  BusinessPeriod _trendPeriod = BusinessPeriod.daily;

  Future<void> _refresh() async {
    ref.invalidate(businessOverviewProvider);
    ref.invalidate(businessFinancialReportProvider);
    ref.invalidate(businessActivityPreviewProvider);
    ref.invalidate(teamListProvider);
    try {
      await ref.read(businessOverviewProvider.future);
    } catch (_) {
      // Galat ditangani state error pada layar.
    }
  }

  Future<void> _enterOutlet(BusinessOverviewStore store) async {
    if (_enteringStoreId != null) return;
    if (ref.read(isOfflineProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sambungkan internet untuk masuk ke outlet.'),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text('Masuk ke outlet ${store.name}?'),
        content: const Text(
          'Data dan transaksi yang Anda lihat berikutnya milik outlet ini.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Masuk outlet'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _enteringStoreId = store.storeId);
    try {
      final branches = ref.read(branchesProvider).asData?.value;
      final currentId = branches
          ?.where((branch) => branch.isCurrent)
          .firstOrNull
          ?.id;
      if (currentId != store.storeId) {
        final error = await ref
            .read(branchesProvider.notifier)
            .switchBranch(store.storeId);
        if (!mounted) return;
        if (error != null) {
          messenger?.showSnackBar(SnackBar(content: Text(error)));
          return;
        }
      }
      ref.read(workspaceProvider.notifier).enterOutlet();
      if (mounted) {
        GoRouter.maybeOf(context)?.go('/dashboard');
        messenger?.showSnackBar(
          SnackBar(content: Text('Anda sekarang di outlet ${store.name}.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _enteringStoreId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(businessOverviewProvider);
    final activityAsync = ref.watch(businessActivityPreviewProvider);
    final teamAsync = ref.watch(teamListProvider);
    final offline = ref.watch(isOfflineProvider);

    return AppPage(
      title: 'Ringkasan Usaha',
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.refresh_rounded),
          onPressed: offline ? null : _refresh,
        ),
      ],
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offline) ...[
            const _OfflineNotice(),
            const SizedBox(height: 16),
          ],
          overviewAsync.when(
            loading: () => const _LoadingState(),
            error: (error, _) => _ErrorState(
              message: userMessage(error),
              onRetry: _refresh,
            ),
            data: (overview) => _buildContent(
              context,
              overview: overview,
              activityAsync: activityAsync,
              team: teamAsync.asData?.value ?? const [],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required BusinessOverview overview,
    required AsyncValue<List<ActivityLogEntry>> activityAsync,
    required List<TeamMember> team,
  }) {
    final totals = overview.totals;
    final hasEmployees = hasEligibleOutletEmployee(team);
    final devicesAsync = ref.watch(registeredDevicesProvider);
    final tokenAsync = ref.watch(deviceTokenProvider);
    final hasRegisteredDevice =
        devicesAsync.asData?.value.isNotEmpty == true ||
        tokenAsync.asData?.value != null;
    final allOnboardingDone = hasEmployees && hasRegisteredDevice;
    final dismissed =
        ref.watch(businessOnboardingDismissedProvider).asData?.value ?? false;
    final showOnboarding = !allOnboardingDone && !dismissed;

    final today = DateRange.startOfDay(
      DateRange.toJakarta(overview.generatedAt),
    );
    final kpis = businessFinancialReportProvider((
      period: _kpiPeriod,
      today: today,
      trend: false,
    ));
    final trend = businessFinancialReportProvider((
      period: _trendPeriod,
      today: today,
      trend: true,
    ));

    final trendReport = ref.watch(trend);
    Widget trendCard({bool stretch = false}) => _SalesTrendCard(
      report: trendReport,
      period: _trendPeriod,
      today: today,
      onChanged: (period) => setState(() => _trendPeriod = period),
      onRetry: () => ref.invalidate(trend),
      stretch: stretch,
    );
    final activityCard = _ActivityPreviewSection(
      activityAsync: activityAsync,
      onSeeAll: () => GoRouter.maybeOf(context)?.go('/activity-log'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              'Ringkasan Kinerja',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: _PeriodPicker(
                key: const ValueKey('business-kpi-period'),
                label: 'Periode penjualan dan transaksi',
                period: _kpiPeriod,
                onChanged: (period) => setState(() => _kpiPeriod = period),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _KpiGrid(totals: totals, sales: ref.watch(kpis).asData?.value.totals),
        if (ref.watch(kpis).isLoading)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(
              semanticsLabel: 'Memuat penjualan dan transaksi',
            ),
          ),
        if (ref.watch(kpis).hasError)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => ref.invalidate(kpis),
              child: const Text('Coba lagi memuat penjualan dan transaksi'),
            ),
          ),
        if (showOnboarding) ...[
          const SizedBox(height: 16),
          _OnboardingChecklistCard(
            hasEmployees: hasEmployees,
            hasRegisteredDevice: hasRegisteredDevice,
            onDismiss: () => ref
                .read(businessOnboardingDismissedProvider.notifier)
                .dismiss(),
            onAddEmployee: () =>
                GoRouter.maybeOf(context)?.push('/settings/karyawan'),
            onOpenPairing: () =>
                GoRouter.maybeOf(context)?.push('/settings/perangkat'),
            onMakeCashier: () => startMakeCashierDeviceFlow(context, ref),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Daftar Outlet (${overview.stores.length})',
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (overview.stores.isEmpty)
          const _SectionCard(
            child: Text(
              'Belum ada outlet aktif yang dapat ditampilkan.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          _StoreListGrid(
            stores: overview.stores,
            enteringStoreId: _enteringStoreId,
            onEnterOutlet: _enterOutlet,
          ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            if (constraints.maxWidth >= 700 && scale < 1.5) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 2, child: trendCard(stretch: true)),
                    const SizedBox(width: 16),
                    Expanded(flex: 1, child: activityCard),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [trendCard(), const SizedBox(height: 16), activityCard],
            );
          },
        ),
      ],
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: AppColors.onWarningSurface),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sedang offline. Ringkasan terbaru butuh koneksi internet.',
              style: TextStyle(color: AppColors.onWarningSurface, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Memuat ringkasan usaha…'),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 36,
            color: AppColors.onErrorSurface,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onRetry,
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.totals, required this.sales});

  final BusinessOverviewTotals totals;
  final FinancialReportTotals? sales;

  @override
  Widget build(BuildContext context) {
    final financial = sales;
    final voidSub = financial != null && financial.voidedCount > 0
        ? '${financial.voidedCount} pembatalan (${formatCurrency(financial.voidedAmount)})'
        : 'Semua outlet';
    final shiftSub = totals.staleOpenShiftCount > 0
        ? '${totals.staleOpenShiftCount} laci lama belum tutup'
        : 'Sedang aktif sekarang';
    final cards = [
      _KpiItem(
        label: 'Penjualan bersih',
        value: financial == null ? '…' : formatCurrency(financial.netSales),
        subtitle: voidSub,
        icon: Icons.payments_outlined,
        accent: AppColors.accent,
      ),
      _KpiItem(
        label: 'Transaksi',
        value: financial == null ? '…' : '${financial.transactionCount}',
        subtitle: 'Total di semua outlet',
        icon: Icons.receipt_long_outlined,
        accent: AppColors.primary,
      ),
      _KpiItem(
        label: 'Laci terbuka',
        value: '${totals.openShiftCount}',
        subtitle: shiftSub,
        icon: Icons.point_of_sale_outlined,
        accent: totals.staleOpenShiftCount > 0
            ? AppColors.onWarningSurface
            : AppColors.textSecondary,
        highlightWarning: totals.staleOpenShiftCount > 0,
      ),
      _KpiItem(
        label: 'Stok menipis',
        value: '${totals.lowStockCount} produk',
        subtitle: totals.lowStockCount > 0
            ? 'Perlu restok segera'
            : 'Stok seluruh outlet aman',
        icon: Icons.inventory_2_outlined,
        accent: totals.lowStockCount > 0
            ? AppColors.onWarningSurface
            : AppColors.success,
        highlightWarning: totals.lowStockCount > 0,
      ),
    ];

    return AppResponsiveGrid(
      minTileWidth: context.isTablet ? 180 : 140,
      spacing: 16,
      maxColumns: 4,
      children: [
        for (final item in cards) _KpiCard(item: item),
      ],
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.highlightWarning = false,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final bool highlightWarning;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.item});

  final _KpiItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: item.highlightWarning ? AppColors.warningSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: item.highlightWarning ? AppColors.warning : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(item.icon, size: 18, color: item.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.label,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.value,
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.subtitle,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: item.highlightWarning
                  ? AppColors.onWarningSurface
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingChecklistCard extends StatelessWidget {
  const _OnboardingChecklistCard({
    required this.hasEmployees,
    required this.hasRegisteredDevice,
    required this.onDismiss,
    required this.onAddEmployee,
    required this.onOpenPairing,
    required this.onMakeCashier,
  });

  final bool hasEmployees;
  final bool hasRegisteredDevice;
  final VoidCallback onDismiss;
  final VoidCallback onAddEmployee;
  final VoidCallback onOpenPairing;
  final VoidCallback onMakeCashier;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Langkah awal perangkat & tim',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'HP ini memantau usaha. Siapkan tim dan perangkat outlet.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup panduan',
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _ChecklistRow(
            icon: hasEmployees
                ? Icons.check_circle_rounded
                : Icons.person_add_alt_1_outlined,
            iconColor: hasEmployees ? AppColors.success : AppColors.accent,
            title: hasEmployees ? 'Karyawan aktif tersedia' : 'Tambah karyawan',
            actionLabel: hasEmployees ? 'Kelola tim' : 'Tambah karyawan',
            onPressed: onAddEmployee,
          ),
          const Divider(height: 8, color: AppColors.border),
          _ChecklistRow(
            icon: hasRegisteredDevice
                ? Icons.check_circle_rounded
                : Icons.qr_code_2_outlined,
            iconColor:
                hasRegisteredDevice ? AppColors.success : AppColors.accent,
            title: hasRegisteredDevice
                ? 'Perangkat tablet outlet sudah terpasang'
                : 'Pasang tablet outlet dengan kode pasang',
            actionLabel: 'Kode pasang',
            onPressed: onOpenPairing,
          ),
          const Divider(height: 8, color: AppColors.border),
          _ChecklistRow(
            icon: Icons.point_of_sale_outlined,
            iconColor: AppColors.textSecondary,
            title: 'Atau pakai HP ini di meja kasir outlet',
            actionLabel: 'Jadikan perangkat ini kasir outlet',
            onPressed: onMakeCashier,
          ),
        ],
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.actionLabel,
    required this.onPressed,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onPressed,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({
    super.key,
    required this.label,
    required this.period,
    required this.onChanged,
    this.useButtons = false,
  });

  final String label;
  final BusinessPeriod period;
  final ValueChanged<BusinessPeriod> onChanged;
  final bool useButtons;

  @override
  Widget build(BuildContext context) {
    if (useButtons) {
      return Semantics(
        label: label,
        child: SegmentedButton<BusinessPeriod>(
          style: SegmentedButton.styleFrom(minimumSize: const Size(48, 48)),
          showSelectedIcon: false,
          segments: [
            for (final choice in BusinessPeriod.values)
              ButtonSegment(value: choice, label: Text(choice.label)),
          ],
          selected: {period},
          onSelectionChanged: (selected) => onChanged(selected.single),
        ),
      );
    }
    return Semantics(
      label: label,
      child: AnchoredSelect<BusinessPeriod>(
        label: '',
        value: period,
        options: [
          for (final choice in BusinessPeriod.values)
            AnchoredSelectOption(value: choice, label: choice.label),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _SalesTrendCard extends StatelessWidget {
  const _SalesTrendCard({
    required this.report,
    required this.period,
    required this.today,
    required this.onChanged,
    required this.onRetry,
    required this.stretch,
  });

  final AsyncValue<FinancialReport> report;
  final BusinessPeriod period;
  final DateTime today;
  final ValueChanged<BusinessPeriod> onChanged;
  final VoidCallback onRetry;
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      'Tren Penjualan Bersih',
      style: GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
    final picker = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: context.isTablet ? 340 : 185),
      child: _PeriodPicker(
        key: const ValueKey('business-trend-period'),
        label: 'Periode tren penjualan',
        period: period,
        useButtons: context.isTablet,
        onChanged: onChanged,
      ),
    );
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stretch)
            // Wrap dry-lays out the segmented control before it has constraints.
            Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 12),
                Flexible(flex: 2, child: SizedBox(height: 56, child: picker)),
              ],
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [title, picker],
            ),
          Text(
            period.trendLabel,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          ...report.when<List<Widget>>(
            loading: () => const [
              LinearProgressIndicator(semanticsLabel: 'Memuat tren penjualan'),
            ],
            error: (_, _) => [
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: onRetry,
                child: const Text('Coba lagi memuat tren penjualan'),
              ),
            ],
            data: (data) {
              final points = period.buckets(data.daily, today);
              final chart = points.any((point) => point.netSales != 0)
                  ? _buildChart(context, points)
                  : null;
              return [
                Text(
                  'Total: ${formatCurrency(data.totals.netSales)} (tanpa pajak)',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                if (chart == null)
                  const Text('Tidak ada penjualan bersih pada periode ini.')
                else if (stretch)
                  Expanded(child: chart)
                else
                  chart,
              ];
            },
          ),
        ],
      ),
    );
  }

  Widget _buildChart(
    BuildContext context,
    List<({DateTime date, int netSales})> points,
  ) {
    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].netSales.toDouble()),
    ];
    final scale = SignedSalesChartScale(spots.map((s) => s.y));
    const days = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
    final month = DateFormat.MMM('id_ID');
    final labels = [
      for (final point in points)
        switch (period) {
          BusinessPeriod.daily => days[point.date.weekday % 7],
          BusinessPeriod.weekly => '${point.date.day}/${point.date.month}',
          BusinessPeriod.monthly => month.format(point.date),
        },
    ];

    // IntrinsicHeight gets the baseline here without measuring fl_chart.
    return SizedBox(
      height: 160,
      width: double.infinity,
      child: LineChart(
        LineChartData(
          minX: -0.5,
          maxX: spots.last.x + 0.5,
          minY: scale.minY,
          maxY: scale.maxY,
          extraLinesData: SignedSalesChartScale.zeroLine,
          clipData: const FlClipData.all(),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => Colors.white,
              tooltipBorder: const BorderSide(color: AppColors.border),
              getTooltipItems: (touched) => [
                for (final spot in touched)
                  LineTooltipItem(
                    '${_bucketLabel(points[spot.spotIndex].date)}\n${formatCurrency(spot.y.toInt())}',
                    const TextStyle(color: AppColors.textPrimary),
                  ),
              ],
            ),
          ),
          titlesData: FlTitlesData(
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: scale.amountTitles(context),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: MediaQuery.textScalerOf(context).scale(14) + 8,
                getTitlesWidget: (value, meta) {
                  if (value % 1 != 0) return const SizedBox.shrink();
                  final idx = value.toInt();
                  if (idx < 0 || idx >= labels.length) {
                    return const SizedBox.shrink();
                  }
                  if (!showSalesDayLabel(
                    context,
                    meta,
                    idx,
                    labels.length,
                    minStep: period != BusinessPeriod.daily && !context.isTablet
                        ? 2
                        : 1,
                  )) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      labels[idx],
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: idx == labels.length - 1
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: false,
              color: AppColors.accent,
              barWidth: 2.5,
              dotData: const FlDotData(show: true),
            ),
          ],
        ),
      ),
    );
  }

  String _bucketLabel(DateTime date) {
    if (period == BusinessPeriod.monthly) {
      return AppDateFormat.monthYearId.format(date);
    }
    final format = AppDateFormat.dateShortId;
    if (period == BusinessPeriod.daily) return format.format(date);
    final sunday = date.add(const Duration(days: 6));
    return '${format.format(date)} s.d.\n${format.format(sunday.isAfter(today) ? today : sunday)}';
  }
}

class _StoreListGrid extends StatelessWidget {
  const _StoreListGrid({
    required this.stores,
    required this.enteringStoreId,
    required this.onEnterOutlet,
  });

  final List<BusinessOverviewStore> stores;
  final String? enteringStoreId;
  final ValueChanged<BusinessOverviewStore> onEnterOutlet;

  @override
  Widget build(BuildContext context) {
    return AppResponsiveGrid(
      minTileWidth: context.isTablet ? 280 : 140,
      spacing: 16,
      maxColumns: 3,
      children: [
        for (final store in stores)
          _StoreOverviewCard(
            store: store,
            entering: enteringStoreId == store.storeId,
            busyAny: enteringStoreId != null,
            onEnter: () => onEnterOutlet(store),
          ),
      ],
    );
  }
}

class _StoreOverviewCard extends StatelessWidget {
  const _StoreOverviewCard({
    required this.store,
    required this.entering,
    required this.busyAny,
    required this.onEnter,
  });

  final BusinessOverviewStore store;
  final bool entering;
  final bool busyAny;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 20,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  store.name,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _MiniMetric(
                label: 'Hari ini',
                value: formatCurrency(store.netSalesToday),
              ),
              _MiniMetric(
                label: 'Transaksi',
                value: '${store.transactionCountToday}',
              ),
              _MiniMetric(
                label: 'Laci aktif',
                value: store.staleOpenShiftCount > 0
                    ? '${store.openShiftCount} (${store.staleOpenShiftCount} lama)'
                    : '${store.openShiftCount}',
                warn: store.staleOpenShiftCount > 0,
              ),
              _MiniMetric(
                label: 'Stok menipis',
                value: '${store.lowStockCount}',
                warn: store.lowStockCount > 0,
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: busyAny ? null : onEnter,
            child: entering
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Membuka outlet',
                    ),
                  )
                : const Text('Masuk outlet', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    this.warn = false,
  });

  final String label;
  final String value;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: warn ? AppColors.onWarningSurface : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _ActivityPreviewSection extends StatelessWidget {
  const _ActivityPreviewSection({
    required this.activityAsync,
    required this.onSeeAll,
  });

  final AsyncValue<List<ActivityLogEntry>> activityAsync;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Log aktivitas terbaru',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: onSeeAll,
                    child: const Text(
                      'Lihat semua',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          activityAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (_, _) => const Text(
              'Log aktivitas belum dapat dimuat.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const Text(
                  'Belum ada aktivitas tercatat.',
                  style: TextStyle(color: AppColors.textSecondary),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < items.length && i < 5; i++) ...[
                    if (i > 0)
                      const Divider(height: 12, color: AppColors.border),
                    _ActivityPreviewRow(entry: items[i]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActivityPreviewRow extends StatelessWidget {
  const _ActivityPreviewRow({required this.entry});

  final ActivityLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final activity = describeActivity(entry);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            activity.sentence,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (activity.detail case final detail?)
            Text(
              detail,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
