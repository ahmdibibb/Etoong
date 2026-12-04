import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/activity_log/screens/activity_log_screen.dart';
import '../features/attendance/screens/attendance_screen.dart';
import '../features/attendance/screens/daily_recap_screen.dart';
import '../features/branches/screens/branch_management_screen.dart';
import '../features/cash_shift/widgets/cash_register_actions.dart';
import '../features/inventory/screens/stock_movement_screen.dart';
import '../features/devices/screens/device_connect_screen.dart';
import '../features/devices/screens/device_login_screen.dart';
import '../features/devices/screens/device_settings_screen.dart';
import '../features/devices/screens/this_device_settings_screen.dart';
import '../features/devices/screens/device_pairing_code_entry_screen.dart';
import '../features/devices/providers/device_providers.dart';
import '../features/pin/screens/change_pin_screen.dart';
import '../features/pin/screens/set_pin_screen.dart';
import '../features/purchasing/screens/purchase_detail_screen.dart';
import '../features/purchasing/screens/purchase_form_screen.dart';
import '../features/purchasing/screens/purchase_list_screen.dart';
import '../features/rbac/screens/manage_access_screen.dart';
import '../features/registers/screens/register_management_screen.dart';
import '../providers/branch_provider.dart';
import '../providers/rbac_provider.dart';
import '../features/business_onboarding/screens/business_info_screen.dart';
import '../features/business_onboarding/screens/initial_setup_screen.dart';
import '../features/business_onboarding/screens/setup_complete_screen.dart';
import '../features/business_onboarding/screens/system_preparation_screen.dart';
import '../features/business_overview/screens/business_overview_screen.dart';
import '../features/employees/screens/team_screen.dart';
import '../features/rekap_kas/screens/add_expense_screen.dart';
import '../features/rekap_kas/screens/manage_categories_screen.dart';
import '../features/rekap_kas/screens/rekap_kas_screen.dart';
import '../features/rekap_kas/screens/riwayat_screen.dart';
import '../features/stock_opname/screens/stock_opname_detail_screen.dart';
import '../features/stock_opname/screens/stock_opname_list_screen.dart';
import '../features/stock_opname/screens/stock_opname_review_screen.dart';
import '../models/branch.dart';
import '../models/store_member.dart';
import 'permissions.dart';
import '../providers/auth_provider.dart';
import '../providers/workspace_provider.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/onboarding_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/auth/verify_email_screen.dart';
import '../screens/dashboard/all_transactions_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/main_shell.dart';
import '../screens/pos/cart_screen.dart';
import '../screens/pos/pos_screen.dart';
import '../screens/products/manage_product_categories_screen.dart';
import '../screens/products/product_form_screen.dart';
import '../screens/products/product_list_screen.dart';
import '../screens/reports/report_screen.dart';
import '../widgets/permission_gate_screen.dart';
import '../widgets/startup_status.dart';
import '../screens/settings/receipt_display_settings_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/tax_settings_screen.dart';
import 'app_access.dart';
import 'app_navigation.dart';
import 'feature_flags.dart';
import 'route_access_policy.dart';

class RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = RouterRefreshNotifier();
  final settingsKey = GlobalKey<SettingsScreenState>();
  ref.onDispose(refresh.dispose);
  ref.listen(appAccessProvider, (_, _) => refresh.refresh());
  ref.listen(storeAccessProvider, (_, _) => refresh.refresh());
  ref.listen(branchesProvider, (_, _) => refresh.refresh());
  ref.listen(cashierModeProvider, (_, _) => refresh.refresh());
  ref.listen(workspaceProvider, (_, _) => refresh.refresh());

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final access = ref.read(appAccessProvider);
      if (access.isLoading) {
        return state.uri.path == '/auth-loading' ? null : '/auth-loading';
      }
      if (access.hasError) {
        return state.uri.path == '/access-error' ? null : '/access-error';
      }

      final location = state.uri.toString();
      final redirect = redirectForAccess(
        access: access.requireValue,
        location: state.uri.path,
        email: ref.read(currentUserProvider)?.email,
      );
      if (redirect != null) return redirect;

      if (state.uri.path == '/permission-loading' ||
          state.uri.path == '/permission-error') {
        final target = state.uri.queryParameters['continue'];
        if (target == null) return '/home';
        final resolution = _resolveRoutePermissionFromRef(
          ref,
          Uri.parse(target),
        );
        return switch (resolution) {
          RoutePermissionResolution.loading =>
            state.uri.path == '/permission-loading'
                ? null
                : _permissionGateLocation('/permission-loading', target),
          RoutePermissionResolution.error =>
            state.uri.path == '/permission-error'
                ? null
                : _permissionGateLocation('/permission-error', target),
          RoutePermissionResolution.allowed ||
          RoutePermissionResolution.notManaged => target,
          RoutePermissionResolution.denied => '/home',
        };
      }

      final resolution = _resolveRoutePermissionFromRef(ref, state.uri);
      return switch (resolution) {
        RoutePermissionResolution.loading => _permissionGateLocation(
          '/permission-loading',
          location,
        ),
        RoutePermissionResolution.error => _permissionGateLocation(
          '/permission-error',
          location,
        ),
        RoutePermissionResolution.denied => '/home',
        RoutePermissionResolution.allowed ||
        RoutePermissionResolution.notManaged => null,
      };
    },
    routes: [
      GoRoute(
        path: '/home',
        redirect: (_, _) {
          final access = ref.read(storeAccessProvider).requireValue;
          return homeRouteFor(
            access,
            workspace: resolveEffectiveWorkspace(
              role: access.role,
              cashierMode: ref.read(cashierModeProvider),
              readWorkspace: () => ref.read(workspaceProvider),
            ),
          );
        },
      ),
      GoRoute(
        path: '/auth-loading',
        pageBuilder: (_, _) => const NoTransitionPage(child: _LoadingScreen()),
      ),
      GoRoute(
        path: '/permission-loading',
        pageBuilder: (_, _) =>
            const NoTransitionPage(child: PermissionGateScreen.loading()),
      ),
      GoRoute(
        path: '/permission-error',
        builder: (_, _) => PermissionGateScreen.error(
          onRetry: () {
            ref.read(storeAccessProvider.notifier).refresh();
            ref.read(branchesProvider.notifier).refresh();
          },
        ),
      ),
      GoRoute(
        path: '/access-error',
        builder: (_, _) => const _AccessErrorScreen(),
      ),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/reset-password',
        builder: (_, _) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, state) =>
            VerifyEmailScreen(email: state.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(path: '/set-pin', builder: (_, _) => const SetPinScreen()),
      GoRoute(path: '/change-pin', builder: (_, _) => const ChangePinScreen()),
      GoRoute(
        path: '/device-login',
        builder: (_, _) => const DeviceLoginScreen(),
      ),
      GoRoute(
        path: '/device-connect',
        builder: (_, _) => const DeviceConnectScreen(),
      ),
      GoRoute(
        path: '/device-pair',
        builder: (_, _) => const DevicePairingCodeEntryScreen(),
      ),
      GoRoute(path: '/business-type', redirect: (_, _) => '/business-profile'),
      GoRoute(
        path: '/business-profile',
        builder: (_, _) => const BusinessInfoScreen(),
      ),
      GoRoute(
        path: '/initial-setup',
        builder: (_, _) => const InitialSetupScreen(),
      ),
      GoRoute(
        path: '/setup-progress',
        builder: (_, _) => const SystemPreparationScreen(),
      ),
      GoRoute(
        path: '/setup-complete',
        builder: (_, _) => const SetupCompleteScreen(),
      ),
      ShellRoute(
        pageBuilder: (_, _, child) =>
            NoTransitionPage(child: MainShell(child: child)),
        routes: [
          GoRoute(
            path: '/business',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: BusinessOverviewScreen()),
          ),
          GoRoute(
            path: '/dashboard',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: DashboardScreen()),
          ),
          GoRoute(
            path: '/pos',
            pageBuilder: (_, _) => const NoTransitionPage(child: PosScreen()),
          ),
          GoRoute(
            path: '/products',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ProductListScreen()),
          ),
          GoRoute(
            path: productCategoriesRoute,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ManageProductCategoriesScreen()),
          ),
          GoRoute(
            path: '/rekap-kas',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: RekapKasScreen()),
          ),
          GoRoute(
            path: '/absensi',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: AttendanceScreen()),
          ),
          GoRoute(
            path: '/stock-opname',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: StockOpnameListScreen()),
          ),
          GoRoute(
            path: '/purchasing',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: PurchaseListScreen()),
          ),
          GoRoute(
            path: '/inventory',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: StockMovementScreen()),
          ),
          GoRoute(
            path: '/access',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ManageAccessScreen()),
          ),
          GoRoute(
            path: '/branches',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: BranchManagementScreen()),
          ),
          GoRoute(
            path: '/activity-log',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ActivityLogScreen()),
          ),
          GoRoute(
            path: '/reports',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ReportScreen()),
          ),
          GoRoute(
            path: '/settings',
            onExit: (_, _) =>
                settingsKey.currentState?.confirmDiscard() ?? true,
            pageBuilder: (_, state) => NoTransitionPage(
              key: state.pageKey,
              child: SettingsScreen(
                key: settingsKey,
                item: state.uri.queryParameters['item'],
              ),
            ),
          ),
          GoRoute(
            path: '/settings/registers',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: RegisterManagementScreen()),
          ),
          GoRoute(
            path: '/settings/karyawan',
            pageBuilder: (_, _) => const NoTransitionPage(child: TeamScreen()),
          ),
          GoRoute(
            path: '/settings/perangkat',
            pageBuilder: (_, state) => NoTransitionPage(
              child: DeviceSettingsScreen(
                initialPairingBranchId:
                    state.uri.queryParameters['pairingBranch'],
              ),
            ),
          ),
          GoRoute(
            path: '/settings/this-device',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ThisDeviceSettingsScreen()),
          ),
        ],
      ),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(
        path: '/all-transactions',
        builder: (_, _) => const AllTransactionsScreen(),
      ),
      GoRoute(
        path: '/products/create',
        builder: (_, _) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/products/edit/:id',
        builder: (_, state) =>
            ProductFormScreen(productId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/rekap-kas/tambah',
        builder: (_, _) => const AddExpenseScreen(),
      ),
      GoRoute(
        path: '/rekap-kas/riwayat',
        builder: (_, _) => const RiwayatScreen(),
      ),
      GoRoute(
        path: '/rekap-kas/kategori',
        builder: (_, _) => const ManageCategoriesScreen(),
      ),
      GoRoute(
        path: '/absensi/rekap',
        builder: (_, _) => const DailyRecapScreen(),
      ),
      GoRoute(
        path: '/absensi/karyawan',
        redirect: (_, _) => '/settings/karyawan',
      ),
      GoRoute(
        path: '/stock-opname/:id',
        builder: (_, state) =>
            StockOpnameDetailScreen(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/stock-opname/:id/review',
        builder: (_, state) =>
            StockOpnameReviewScreen(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/purchasing/create',
        builder: (_, _) => const PurchaseFormScreen(),
      ),
      GoRoute(
        path: '/purchasing/:id/edit',
        builder: (_, state) =>
            PurchaseFormScreen(invoiceId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/purchasing/:id',
        builder: (_, state) =>
            PurchaseDetailScreen(invoiceId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/settings/tax',
        builder: (_, _) => const TaxSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/receipt',
        builder: (_, _) => const ReceiptDisplaySettingsScreen(),
      ),
    ],
  );
});

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: StartupStatus(message: 'Memeriksa status akun…'));
}

class _AccessErrorScreen extends ConsumerWidget {
  const _AccessErrorScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 52),
              const SizedBox(height: 16),
              const Text(
                'Status akun belum dapat dimuat. Periksa koneksi dan coba lagi.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => retryAppAccess(ref),
                child: const Text('Coba lagi'),
              ),
              const SizedBox(height: 8),
              if (ref.watch(deviceTokenProvider).asData?.value != null)
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Keluar Kasir'),
                  onPressed: () => leaveCashier(context, ref),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum RoutePermissionResolution { allowed, denied, loading, error, notManaged }

String _permissionGateLocation(String path, String target) {
  return Uri(path: path, queryParameters: {'continue': target}).toString();
}

RoutePermissionResolution _resolveRoutePermissionFromRef(Ref ref, Uri uri) {
  return resolveRoutePermission(
    uri: uri,
    access: ref.read(storeAccessProvider),
    branches: ref.read(branchesProvider),
    isCashierMode: ref.read(cashierModeProvider),
    isRekapKasEnabled: FeatureFlags.isRekapKasEnabled,
    isAttendanceEnabled: FeatureFlags.isAbsensiEnabled,
  );
}

@visibleForTesting
RoutePermissionResolution resolveRoutePermission({
  required Uri uri,
  required AsyncValue<StoreAccess> access,
  required AsyncValue<List<Branch>> branches,
  bool? isCashierMode = false,
  bool isRekapKasEnabled = true,
  bool isAttendanceEnabled = true,
}) {
  final rule = defaultRouteAccessPolicy.ruleFor(uri);
  if (rule == null) return RoutePermissionResolution.notManaged;

  // These screens keep their layout and handle unresolved access inline.
  if ((uri.path == '/settings' || uri.path == '/settings/perangkat') &&
      (access.hasError ||
          (access.isLoading && (access.value?.role.isEmpty ?? true)))) {
    return RoutePermissionResolution.notManaged;
  }

  // `AsyncValue.loading()` mempertahankan nilai lama di Riverpod 3, jadi
  // `isLoading` saja akan meng-unmount layar pada setiap refresh periodik dan
  // membuang isian formulir. Layar hanya dikunci saat nilai belum pernah ada
  // (cold start). Error tetap menang atas nilai lama: izin basi tidak dipakai.
  if (access.hasError) return RoutePermissionResolution.error;
  final isRoleEntry = uri.path == '/home';
  if (access.isLoading && (isRoleEntry || !access.hasValue)) {
    return RoutePermissionResolution.loading;
  }
  final resolvedAccess = access.value;
  if (resolvedAccess == null || (isRoleEntry && resolvedAccess.role.isEmpty)) {
    return RoutePermissionResolution.error;
  }

  bool? canAccessBranches;
  if (rule.requiresBranchContext) {
    // K35: Pemilik dapat mengakses /branches di semua mode perangkat.
    final isOwner = resolvedAccess.role == StoreRole.owner;
    if (!isOwner) {
      if (isCashierMode == null) return RoutePermissionResolution.notManaged;
      if (isCashierMode == true) return RoutePermissionResolution.denied;
    }
    if (branches.hasError) return RoutePermissionResolution.error;
    if (branches.isLoading && !branches.hasValue) {
      return RoutePermissionResolution.loading;
    }
    final resolvedBranches = branches.value;
    if (resolvedBranches == null) return RoutePermissionResolution.error;
    canAccessBranches =
        resolvedBranches.length > 1 ||
        resolvedBranches.any((branch) => branch.canManage);
  }

  final decision = defaultRouteAccessPolicy.evaluate(
    uri: uri,
    permissions: resolvedAccess.permissions,
    role: resolvedAccess.role,
    isRekapKasEnabled: isRekapKasEnabled,
    isAttendanceEnabled: isAttendanceEnabled,
    canAccessBranches: canAccessBranches,
  );

  return switch (decision) {
    RouteAccessDecision.allowed => RoutePermissionResolution.allowed,
    RouteAccessDecision.denied ||
    RouteAccessDecision.featureDisabled => RoutePermissionResolution.denied,
    RouteAccessDecision.branchContextRequired =>
      RoutePermissionResolution.loading,
    RouteAccessDecision.notManaged => RoutePermissionResolution.notManaged,
  };
}
