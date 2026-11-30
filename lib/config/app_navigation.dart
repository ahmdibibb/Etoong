import 'package:flutter/material.dart';

import '../models/branch.dart';
import '../models/store_member.dart';
import 'feature_flags.dart';
import 'permissions.dart';
import 'route_access_policy.dart';

enum AppDestinationGroup { main, management, quick, footer }

enum AppDestinationAction { navigate, logout }

class NavigationContext {
  const NavigationContext({
    required this.access,
    required this.branches,
    this.isRekapKasEnabled = true,
    this.isAttendanceEnabled = true,
    this.hasEmailMembers = false,
    this.isCashierMode = false,
  });

  final StoreAccess? access;
  final List<Branch>? branches;
  final bool isRekapKasEnabled;
  final bool isAttendanceEnabled;
  final bool hasEmailMembers;
  final bool? isCashierMode;
}

class AppDestination {
  const AppDestination({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.group,
    this.route,
    this.patterns = const [],
    this.anyOf = const {},
    this.allOf = const {},
    this.feature,
    this.requiresBranchContext = false,
    this.isPush = false,
    this.action = AppDestinationAction.navigate,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final AppDestinationGroup group;
  final String? route;
  final List<RoutePattern> patterns;
  final Set<String> anyOf;
  final Set<String> allOf;
  final AppFeature? feature;
  final bool requiresBranchContext;
  final bool isPush;
  final AppDestinationAction action;

  bool matches(Uri uri) => patterns.any((pattern) => pattern.matches(uri));

  bool isVisible(NavigationContext context) {
    if (action == AppDestinationAction.logout) return true;
    final access = context.access;
    if (access == null) return false;

    final hasAny =
        anyOf.isEmpty || anyOf.any((permission) => access.can(permission));
    final hasAll = allOf.every(access.can);
    if (!hasAny || !hasAll) return false;
    if (route == '/access' && !context.hasEmailMembers) return false;

    if (requiresBranchContext) {
      final branches = context.branches;
      if (branches == null) return false;
      // K35: Pemilik akses Cabang di semua mode perangkat; peran lain hanya mode pemilik.
      final isOwner = context.access?.role == StoreRole.owner;
      if (!isOwner && context.isCashierMode != false) return false;
      return branches.length > 1 || branches.any((branch) => branch.canManage);
    }

    return true;
  }

  bool isLocked(NavigationContext context) {
    return switch (feature) {
      AppFeature.rekapKas => !context.isRekapKasEnabled,
      AppFeature.attendance => !context.isAttendanceEnabled,
      null => false,
    };
  }
}

class VisibleAppDestination {
  const VisibleAppDestination({
    required this.destination,
    required this.isLocked,
  });

  final AppDestination destination;
  final bool isLocked;
}

const appDestinations = <AppDestination>[
  AppDestination(
    icon: Icons.dashboard_outlined,
    activeIcon: Icons.dashboard_rounded,
    label: 'Beranda',
    route: '/dashboard',
    patterns: [RoutePattern('/dashboard'), RoutePattern('/')],
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.point_of_sale_outlined,
    activeIcon: Icons.point_of_sale_rounded,
    label: 'Kasir',
    route: '/pos',
    patterns: [RoutePattern('/pos'), RoutePattern('/cart')],
    anyOf: {Perm.posSell},
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.inventory_2_outlined,
    activeIcon: Icons.inventory_2_rounded,
    label: 'Produk',
    route: '/products',
    patterns: [
      RoutePattern('/products'),
      RoutePattern('/products/create'),
      RoutePattern('/products/edit/:id'),
    ],
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.local_shipping_outlined,
    activeIcon: Icons.local_shipping_rounded,
    label: 'Pembelian',
    route: '/purchasing',
    patterns: [
      RoutePattern('/purchasing'),
      RoutePattern('/purchasing/create'),
      RoutePattern('/purchasing/:id'),
      RoutePattern('/purchasing/:id/edit'),
    ],
    anyOf: {Perm.purchasingManage, Perm.purchasingReceive},
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.fact_check_outlined,
    activeIcon: Icons.fact_check_rounded,
    label: 'Opname',
    route: '/stock-opname',
    patterns: [
      RoutePattern('/stock-opname'),
      RoutePattern('/stock-opname/:id'),
      RoutePattern('/stock-opname/:id/review'),
    ],
    anyOf: {Perm.opnameCount},
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.swap_vert_circle_outlined,
    activeIcon: Icons.swap_vert_circle_rounded,
    label: 'Mutasi',
    route: '/inventory',
    patterns: [RoutePattern('/inventory')],
    anyOf: {Perm.inventoryView},
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.account_balance_wallet_outlined,
    activeIcon: Icons.account_balance_wallet_rounded,
    label: 'Rekap Kas',
    route: '/rekap-kas',
    patterns: [
      RoutePattern('/rekap-kas'),
      RoutePattern('/rekap-kas/tambah'),
      RoutePattern('/rekap-kas/riwayat'),
      RoutePattern('/rekap-kas/kategori'),
    ],
    anyOf: {Perm.reportsView, Perm.expensesRecord},
    feature: AppFeature.rekapKas,
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.badge_outlined,
    activeIcon: Icons.badge_rounded,
    label: 'Absensi',
    route: '/absensi',
    patterns: [RoutePattern('/absensi'), RoutePattern('/absensi/rekap')],
    anyOf: {Perm.attendanceView},
    feature: AppFeature.attendance,
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.insights_outlined,
    activeIcon: Icons.insights_rounded,
    label: 'Laporan',
    route: '/reports',
    patterns: [RoutePattern('/reports')],
    anyOf: {Perm.reportsView},
    group: AppDestinationGroup.main,
  ),
  AppDestination(
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_suggest_rounded,
    label: 'Pengaturan',
    route: '/settings',
    patterns: [
      RoutePattern('/settings'),
      RoutePattern('/settings/tax'),
      RoutePattern('/settings/receipt'),
      RoutePattern('/settings/registers'),
      RoutePattern('/settings/karyawan'),
      RoutePattern('/settings/perangkat'),
    ],
    group: AppDestinationGroup.management,
  ),
  AppDestination(
    icon: Icons.category_outlined,
    activeIcon: Icons.category,
    label: 'Kategori Produk',
    route: productCategoriesRoute,
    patterns: [RoutePattern(productCategoriesRoute)],
    anyOf: {Perm.productsManage},
    group: AppDestinationGroup.management,
  ),
  AppDestination(
    icon: Icons.store_mall_directory_outlined,
    activeIcon: Icons.store_mall_directory_rounded,
    label: 'Cabang',
    route: '/branches',
    patterns: [RoutePattern('/branches')],
    requiresBranchContext: true,
    group: AppDestinationGroup.management,
  ),
  AppDestination(
    icon: Icons.mail_outline_rounded,
    activeIcon: Icons.mail_rounded,
    label: 'Akun Email',
    route: '/access',
    patterns: [RoutePattern('/access')],
    anyOf: {Perm.staffManage},
    group: AppDestinationGroup.management,
  ),
  AppDestination(
    icon: Icons.history_outlined,
    activeIcon: Icons.history_rounded,
    label: 'Log Aktivitas',
    route: '/activity-log',
    patterns: [RoutePattern('/activity-log')],
    anyOf: {Perm.reportsView},
    group: AppDestinationGroup.management,
  ),
  AppDestination(
    icon: Icons.receipt_long_outlined,
    activeIcon: Icons.receipt_long_rounded,
    label: 'Riwayat Transaksi',
    route: '/all-transactions',
    patterns: [RoutePattern('/all-transactions')],
    anyOf: {Perm.reportsView, Perm.posSell},
    isPush: true,
    group: AppDestinationGroup.quick,
  ),
  AppDestination(
    icon: Icons.logout_outlined,
    activeIcon: Icons.logout_rounded,
    label: 'Keluar Kasir',
    group: AppDestinationGroup.footer,
    action: AppDestinationAction.logout,
  ),
];

List<VisibleAppDestination> visibleDestinations(NavigationContext context) {
  return [
    for (final destination in appDestinations)
      if (destination.isVisible(context))
        VisibleAppDestination(
          destination: destination,
          isLocked: destination.isLocked(context),
        ),
  ];
}

String homeRouteFor(StoreAccess access) {
  if (access.role == StoreRole.owner || access.role == StoreRole.manager) {
    return '/dashboard';
  }
  if (access.can(Perm.posSell)) return '/pos';

  final context = NavigationContext(
    access: access,
    branches: null,
    isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
    isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
  );
  for (final destination in appDestinations) {
    final route = destination.route;
    if (destination.group == AppDestinationGroup.main &&
        route != null &&
        route != '/dashboard' &&
        route != '/pos' &&
        destination.isVisible(context) &&
        !destination.isLocked(context)) {
      return route;
    }
  }
  return '/dashboard';
}

class DashboardShortcut {
  const DashboardShortcut({
    required this.icon,
    required this.label,
    required this.route,
    this.roles = const {},
    this.anyOf = const {},
  });

  final IconData icon;
  final String label;
  final String route;
  final Set<String> roles;
  final Set<String> anyOf;

  bool isVisible(StoreAccess access) {
    final roleVisible = roles.isEmpty || roles.contains(access.role);
    if (!roleVisible) return false;
    return anyOf.isEmpty || anyOf.any(access.can);
  }
}

const dashboardShortcutCatalog = <DashboardShortcut>[
  DashboardShortcut(
    icon: Icons.point_of_sale_rounded,
    label: 'Kasir POS',
    route: '/pos',
    roles: {StoreRole.owner, StoreRole.manager, StoreRole.cashier},
    anyOf: {Perm.posSell},
  ),
  DashboardShortcut(
    icon: Icons.inventory_2_rounded,
    label: 'Katalog',
    route: '/products',
  ),
  DashboardShortcut(
    icon: Icons.receipt_long_rounded,
    label: 'Riwayat',
    route: '/all-transactions',
    roles: {StoreRole.owner, StoreRole.manager, StoreRole.cashier},
    anyOf: {Perm.reportsView, Perm.posSell},
  ),
  DashboardShortcut(
    icon: Icons.local_shipping_rounded,
    label: 'Pembelian',
    route: '/purchasing',
    roles: {StoreRole.warehouse},
    anyOf: {Perm.purchasingManage, Perm.purchasingReceive},
  ),
  DashboardShortcut(
    icon: Icons.fact_check_rounded,
    label: 'Stok Opname',
    route: '/stock-opname',
    roles: {StoreRole.warehouse, StoreRole.staff},
    anyOf: {Perm.opnameCount},
  ),
  DashboardShortcut(
    icon: Icons.swap_vert_circle_rounded,
    label: 'Mutasi Stok',
    route: '/inventory',
    roles: {StoreRole.warehouse, StoreRole.staff},
    anyOf: {Perm.inventoryView},
  ),
  DashboardShortcut(
    icon: Icons.badge_rounded,
    label: 'Absensi',
    route: '/absensi',
    roles: {StoreRole.staff},
    anyOf: {Perm.attendanceView},
  ),
];

List<DashboardShortcut> dashboardShortcutsFor(StoreAccess? access) {
  if (access == null) return const [];
  return [
    for (final shortcut in dashboardShortcutCatalog)
      if (shortcut.isVisible(access)) shortcut,
  ];
}
