import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/attendance/screens/attendance_screen.dart';
import '../features/attendance/screens/daily_recap_screen.dart';
import '../features/attendance/screens/manage_employees_screen.dart';
import '../features/business_onboarding/providers/business_onboarding_provider.dart';
import '../features/branches/screens/branch_management_screen.dart';
import '../features/cash_shift/screens/cash_shift_screen.dart';
import '../features/inventory/screens/stock_movement_screen.dart';
import '../features/pin/screens/set_pin_screen.dart';
import '../features/purchasing/screens/purchase_detail_screen.dart';
import '../features/purchasing/screens/purchase_form_screen.dart';
import '../features/purchasing/screens/purchase_list_screen.dart';
import '../features/rbac/screens/manage_access_screen.dart';
import '../features/registers/screens/register_management_screen.dart';
import '../providers/rbac_provider.dart';
import '../features/business_onboarding/screens/business_profile_screen.dart';
import '../features/business_onboarding/screens/business_type_screen.dart';
import '../features/business_onboarding/screens/initial_setup_screen.dart';
import '../features/business_onboarding/screens/setup_complete_screen.dart';
import '../features/rekap_kas/screens/add_expense_screen.dart';
import '../features/rekap_kas/screens/manage_categories_screen.dart';
import '../features/rekap_kas/screens/rekap_kas_screen.dart';
import '../features/rekap_kas/screens/riwayat_screen.dart';
import '../features/stock_opname/screens/stock_opname_detail_screen.dart';
import '../features/stock_opname/screens/stock_opname_list_screen.dart';
import '../features/stock_opname/screens/stock_opname_review_screen.dart';
import '../providers/auth_provider.dart';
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
import '../screens/products/product_form_screen.dart';
import '../screens/products/product_list_screen.dart';
import '../screens/reports/report_screen.dart';
import '../screens/settings/receipt_display_settings_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/tax_settings_screen.dart';
import 'app_access.dart';
import 'feature_flags.dart';
import 'permissions.dart';

class RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = RouterRefreshNotifier();
  ref.onDispose(refresh.dispose);
  ref.listen(appAccessProvider, (_, _) => refresh.refresh());
  ref.listen(storeAccessProvider, (_, _) => refresh.refresh());

  return GoRouter(
    initialLocation: '/dashboard',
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
        location: location,
        email: ref.read(currentUserProvider)?.email,
      );
      if (redirect != null) return redirect;

      if (!FeatureFlags.isRekapKasEnabled &&
          location.startsWith('/rekap-kas')) {
        return '/dashboard';
      }
      if (!FeatureFlags.isAbsensiEnabled && location.startsWith('/absensi')) {
        return '/dashboard';
      }

      if (state.uri.path == '/permission-loading') {
        final target = state.uri.queryParameters['continue'];
        if (target == null || permissionForLocation(target) == null) {
          return '/dashboard';
        }
        final storeAccess = ref.read(storeAccessProvider);
        if (storeAccess.isLoading) return null;
        final resolved = storeAccess.value;
        if (resolved == null) return '/dashboard';
        return permissionForLocation(target)!.any(resolved.can)
            ? target
            : '/dashboard';
      }

      // Gerbang izin Phase 2: halaman operasi hanya untuk peran berizin.
      // Server tetap penentu akhir; ini mencegah layar kosong karena RLS.
      final routePermission = permissionForLocation(location);
      if (routePermission != null) {
        final storeAccess = ref.read(storeAccessProvider);
        if (storeAccess.isLoading) {
          return Uri(
            path: '/permission-loading',
            queryParameters: {'continue': location},
          ).toString();
        }
        final resolved = storeAccess.value;
        if (resolved == null || !routePermission.any(resolved.can)) {
          return '/dashboard';
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/auth-loading', builder: (_, _) => const _LoadingScreen()),
      GoRoute(
        path: '/permission-loading',
        builder: (_, _) => const _LoadingScreen(),
      ),
      GoRoute(
        path: '/access-error',
        builder: (_, _) => _AccessErrorScreen(
          onRetry: () {
            ref.invalidate(businessOnboardingProvider);
            ref.invalidate(appAccessProvider);
          },
        ),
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
      GoRoute(
        path: '/business-type',
        builder: (_, _) => const BusinessTypeScreen(),
      ),
      GoRoute(
        path: '/business-profile',
        builder: (_, _) => const BusinessProfileScreen(),
      ),
      GoRoute(
        path: '/initial-setup',
        builder: (_, _) => const InitialSetupScreen(),
      ),
      GoRoute(
        path: '/setup-complete',
        builder: (_, _) => const SetupCompleteScreen(),
      ),
      ShellRoute(
        builder: (_, _, child) => MainShell(child: child),
        routes: [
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
            path: '/cash-shift',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: CashShiftScreen()),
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
            path: '/reports',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: ReportScreen()),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: SettingsScreen()),
          ),
          GoRoute(
            path: '/settings/registers',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: RegisterManagementScreen()),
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
        builder: (_, _) => const ManageEmployeesScreen(),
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
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _AccessErrorScreen extends StatelessWidget {
  const _AccessErrorScreen({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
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
                onPressed: onRetry,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Izin yang boleh membuka sebuah lokasi (cukup salah satu).
@visibleForTesting
List<String>? permissionForLocation(String location) {
  if (location.startsWith('/purchasing')) {
    return [Perm.purchasingManage, Perm.purchasingReceive];
  }
  if (location.startsWith('/inventory')) return [Perm.inventoryView];
  if (location.startsWith('/cash-shift')) return [Perm.shiftOpen];
  if (location.startsWith('/absensi')) return [Perm.attendanceView];
  if (location.startsWith('/settings/registers')) {
    return [Perm.shiftManage];
  }
  if (location.startsWith('/access')) return [Perm.staffManage];
  return null;
}
