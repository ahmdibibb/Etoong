import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/app_navigation.dart';
import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../features/purchasing/providers/purchasing_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/connectivity_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/stock_opname_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../utils/date_range.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_bar_navigation_lead.dart';
import '../../widgets/hamburger_button.dart';
import 'widgets/cashier_dashboard_view.dart';
import 'widgets/open_shifts_overview_card.dart';
import 'widgets/dashboard_cash_register_status.dart';
import 'widgets/recent_transactions_section.dart';
import 'widgets/revenue_chart_section.dart';
import 'widgets/stats_section.dart';
import 'widgets/tablet_low_stock_card.dart';
import 'widgets/tablet_metrics_row.dart';
import 'widgets/tablet_payment_methods_card.dart';
import 'widgets/tablet_recent_transactions_card.dart';
import 'widgets/tablet_dashboard_header.dart';
import 'widgets/tablet_weekly_sales_chart_card.dart';
import 'widgets/tablet_welcome_banner.dart';
import 'widgets/warehouse_dashboard_view.dart';
import '../../utils/date_format.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final AppLifecycleListener _lifecycle;

  bool _isWarehouseRole(String role) =>
      role == StoreRole.warehouse || role == StoreRole.staff;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshCashRegister);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshCashRegisterIfAuthorized();
    });
  }

  Future<void> _refreshCashRegisterIfAuthorized() async {
    try {
      final access = ref.read(storeAccessProvider);
      if (access.hasError) return;
      final role = access.hasValue
          ? access.requireValue.role
          : (await ref.read(storeAccessProvider.future)).role;
      if (!mounted || _isWarehouseRole(role)) return;
      if (!ref.read(isOfflineProvider) &&
          !ref.read(activeShiftProvider).isLoading) {
        ref.invalidate(activeShiftProvider);
      }
    } catch (_) {
      // Izin gagal dibaca ditangani state permission screen.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refreshCashRegister() {
    final role = ref.read(currentRoleProvider);
    if (!_isWarehouseRole(role) && !ref.read(isOfflineProvider)) {
      ref.invalidate(activeShiftProvider);
    }
  }

  String _getGreeting() {
    final hour = DateRange.nowJakarta().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  Future<void> _refresh() async {
    final role = ref.read(currentRoleProvider);
    if (_isWarehouseRole(role)) {
      if (ref.read(canProvider(Perm.purchasingReceive)) ||
          ref.read(canProvider(Perm.purchasingManage))) {
        ref.invalidate(purchaseInvoicesProvider);
      }
      if (ref.read(canProvider(Perm.opnameCount))) {
        ref.invalidate(stockOpnameSessionsProvider);
      }
      if (ref.read(canProvider(Perm.inventoryView))) {
        ref.invalidate(stockMovementsProvider);
      }
    } else {
      if (!ref.read(isOfflineProvider)) {
        ref.invalidate(openShiftsOverviewProvider);
        ref.invalidate(activeShiftProvider);
      }
      ref.invalidate(todayStatsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(dailySalesProvider);
    }
    ref.invalidate(profileProvider);
    ref.invalidate(productCountProvider);
    ref.invalidate(settingsProvider);
    ref.invalidate(productsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(activeProductsProvider);
    if (products.hasValue && products.requireValue.isEmpty) {
      return _buildEmptyDashboard(context, ref);
    }
    final accessAsync = ref.watch(storeAccessProvider);
    if (!accessAsync.hasValue && !accessAsync.hasError) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final role = ref.watch(currentRoleProvider);
    if (role == StoreRole.cashier) {
      return CashierDashboardView(onRefresh: _refresh);
    }
    if (_isWarehouseRole(role)) {
      return WarehouseDashboardView(onRefresh: _refresh);
    }
    if (context.isTablet) {
      return _buildTabletScreen(context, ref);
    }
    return _buildMobileScreen(context, ref);
  }

  Widget _buildEmptyDashboard(BuildContext context, WidgetRef ref) {
    final canCreateProduct = canWidget(ref, Perm.productsManage);
    final role = ref.watch(currentRoleProvider);
    final showPos =
        (role == StoreRole.owner || role == StoreRole.manager) &&
        canWidget(ref, Perm.posSell);
    return Scaffold(
      backgroundColor: AppColors.bg,
      // Tanpa tombol menu, akun yang belum punya produk tidak bisa membuka
      // Pengaturan atau Produk dari layar ini.
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const OpenShiftsOverviewCard(),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 64,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    'Tambahkan produk pertama',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.headlineSmall,
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Toko Anda sudah siap. Tambahkan produk untuk mulai '
                                    'menerima transaksi di POS.',
                                    textAlign: TextAlign.center,
                                  ),
                                  if (canCreateProduct) ...[
                                    const SizedBox(height: 24),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size(48, 50),
                                        ),
                                        onPressed: () =>
                                            context.push('/products/create'),
                                        icon: const Icon(Icons.add),
                                        label: const Text('Tambah produk'),
                                      ),
                                    ),
                                  ],
                                  if (showPos) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: () => context.go('/pos'),
                                      icon: const Icon(
                                        Icons.point_of_sale_outlined,
                                      ),
                                      label: const Text('Buka Kasir POS'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // TABLET SCREEN (Tablet Dashboard Design)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildTabletScreen(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ─── 1. Top Fixed Header Bar (Search, Statuses, Notifications, Profile) ───
            const TabletDashboardHeader(),
            const Divider(height: 1, thickness: 1, color: AppColors.border),

            // ─── 2. Scrollable Body Content ───
            Expanded(
              child: RefreshIndicator(
                color: AppColors.accent,
                backgroundColor: Colors.white,
                onRefresh: _refresh,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppTheme.kMaxPageWidth,
                    ),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // A. Welcome Greeting & Action CTAs
                          const TabletWelcomeBanner(),
                          const SizedBox(height: 20),
                          const OpenShiftsOverviewCard(),

                          // B. 4 Key Stat Metric Cards Row (Responsive Grid)
                          const TabletMetricsRow(),
                          const SizedBox(height: 24),

                          // C. Adaptive Two-Column (Landscape >= 820) or Stacked Column (< 820)
                          LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth < 820 ||
                                  MediaQuery.textScalerOf(context).scale(16) >=
                                      24) {
                                return const Column(
                                  children: [
                                    TabletWeeklySalesChartCard(),
                                    SizedBox(height: 20),
                                    TabletPaymentMethodsCard(),
                                    SizedBox(height: 20),
                                    TabletRecentTransactionsCard(),
                                    SizedBox(height: 20),
                                    TabletLowStockCard(),
                                  ],
                                );
                              }
                              return const Column(
                                children: [
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: 7,
                                          child: TabletWeeklySalesChartCard(
                                            stretch: true,
                                          ),
                                        ),
                                        SizedBox(width: 20),
                                        Expanded(
                                          flex: 5,
                                          child: TabletRecentTransactionsCard(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(height: 20),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 7,
                                        child: TabletPaymentMethodsCard(),
                                      ),
                                      SizedBox(width: 20),
                                      Expanded(
                                        flex: 5,
                                        child: TabletLowStockCard(),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════════
  // MOBILE SCREEN (Original Unchanged Phone UI)
  // ═════════════════════════════════════════════════════════════════════════════
  Widget _buildMobileScreen(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final fullName = profileAsync.asData?.value?.fullName.trim() ?? '';
    final storeName = ref.watch(settingsProvider.select((s) => s.storeName));

    final now = DateRange.nowJakarta();
    final formattedDate = AppDateFormat.dayDateLongNId.format(now);
    final topPadding = MediaQuery.of(context).padding.top;
    final headerBannerHeight = topPadding + 205.0;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: RefreshIndicator(
          color: AppColors.onPrimary,
          backgroundColor: AppColors.primary,
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // ─── 1. Navy Header Backdrop (Scrolls with page & covers overscroll) ───
                Positioned(
                  top: -400,
                  left: 0,
                  right: 0,
                  height: 400 + headerBannerHeight,
                  child: Container(color: AppColors.primary),
                ),

                // ─── 2. Content Column ───
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: topPadding + 8),

                      // ─── Top App Bar on Dark Header ───
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                AppHamburgerButton(
                                  size: 48,
                                  backgroundColor: AppColors.onPrimary
                                      .withValues(alpha: 0.12),
                                  iconColor: AppColors.onPrimary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ETOONG',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.onPrimary,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                      Text(
                                        storeName.isNotEmpty
                                            ? storeName
                                            : 'Toko Utama',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          color: AppColors.onPrimary.withValues(
                                            alpha: 0.78,
                                          ),
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Avatar profil: jalan pintas ke drawer di ponsel.
                          InkWell(
                            onTap: () => openAppDrawer(context),
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusFull,
                            ),
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: AppColors.onPrimary.withValues(
                                  alpha: 0.15,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.onPrimary.withValues(
                                    alpha: 0.22,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: profileAsync.when(
                                data: (profile) {
                                  final name = profile?.fullName.trim() ?? '';
                                  if (name.isEmpty) {
                                    return const Icon(
                                      Icons.person_outline_rounded,
                                      color: AppColors.onPrimary,
                                      size: 18,
                                    );
                                  }
                                  return Text(
                                    _getInitials(name),
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.onPrimary,
                                    ),
                                  );
                                },
                                loading: () => const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.onPrimary,
                                  ),
                                ),
                                error: (_, _) => const Icon(
                                  Icons.person_outline_rounded,
                                  color: AppColors.onPrimary,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      Text(
                        formattedDate,
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                          color: AppColors.onPrimary.withValues(alpha: 0.78),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        fullName.isEmpty
                            ? _getGreeting()
                            : '${_getGreeting()}, $fullName',
                        style: GoogleFonts.inter(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: AppColors.onPrimary,
                          letterSpacing: -0.4,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),

                      const SizedBox(height: 18),

                      const Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DashboardCashRegisterChip(),
                          DashboardCloseRegisterButton(),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // ─── Floating Hero Card (StatsSection overlapping header into body) ───
                      const StatsSection(),

                      const SizedBox(height: 20),
                      const OpenShiftsOverviewCard(),

                      // ─── Quick Actions Row ───
                      _buildQuickActions(context, ref),

                      const SizedBox(height: 22),

                      // ─── Tren Penjualan 7 Hari ───
                      const RevenueChartSection(),

                      const SizedBox(height: 22),

                      // ─── Transaksi Terakhir ───
                      const RecentTransactionsSection(),

                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context, WidgetRef ref) {
    final accessAsync = ref.watch(storeAccessProvider);
    final shortcuts = accessAsync.hasError
        ? const <DashboardShortcut>[]
        : dashboardShortcutsFor(accessAsync.value);
    if (shortcuts.isEmpty) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final shortcut in shortcuts)
          Expanded(
            child: _quickActionItem(
              context: context,
              icon: shortcut.icon,
              label: shortcut.label,
              onTap: () => context.push(shortcut.route),
            ),
          ),
      ],
    );
  }

  Widget _quickActionItem({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border, width: 1),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: AppColors.primary),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
