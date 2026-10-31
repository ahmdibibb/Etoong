import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/auth/onboarding_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/dashboard/all_transactions_screen.dart';
import '../screens/pos/pos_screen.dart';
import '../screens/products/product_list_screen.dart';
import '../screens/products/product_form_screen.dart';
import '../screens/reports/report_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/tax_settings_screen.dart';
import '../screens/settings/receipt_display_settings_screen.dart';
import '../screens/main_shell.dart';
import '../screens/pos/cart_screen.dart';
import '../config/supabase_config.dart';
import 'package:flutter/foundation.dart';
import '../features/rekap_kas/screens/add_expense_screen.dart';
import '../features/rekap_kas/screens/rekap_kas_screen.dart';
import '../features/rekap_kas/screens/riwayat_screen.dart';
import '../features/rekap_kas/screens/manage_categories_screen.dart';
import '../features/attendance/screens/attendance_screen.dart';
import '../features/attendance/screens/daily_recap_screen.dart';
import '../features/attendance/screens/manage_employees_screen.dart';
import '../features/stock_opname/screens/stock_opname_list_screen.dart';
import '../features/stock_opname/screens/stock_opname_detail_screen.dart';
import '../features/stock_opname/screens/stock_opname_review_screen.dart';

import 'feature_flags.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
      (dynamic _) => notifyListeners(),
    );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshStream = GoRouterRefreshStream(
    SupabaseConfig.client.auth.onAuthStateChange,
  );
  ref.onDispose(() => refreshStream.dispose());

  return GoRouter(
    initialLocation: '/dashboard',
    refreshListenable: refreshStream,
    redirect: (context, state) {
      final isLoggedIn = SupabaseConfig.client.auth.currentUser != null;
      final isAuthRoute =
          state.uri.toString() == '/login' ||
          state.uri.toString() == '/register' ||
          state.uri.toString() == '/onboarding';

      if (!isLoggedIn && !isAuthRoute) {
        return '/onboarding';
      }
      if (isLoggedIn && isAuthRoute) {
        return '/dashboard';
      }

      // Feature locks: cegah akses ke fitur yang sedang dikunci
      final currentUri = state.uri.toString();
      if (!FeatureFlags.isRekapKasEnabled &&
          currentUri.startsWith('/rekap-kas')) {
        return '/dashboard';
      }
      if (!FeatureFlags.isAbsensiEnabled && currentUri.startsWith('/absensi')) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),

      // Main app routes with shell (sidebar drawer)
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: DashboardScreen()),
          ),
          GoRoute(
            path: '/pos',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: PosScreen()),
          ),
          GoRoute(
            path: '/products',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: ProductListScreen()),
          ),
          GoRoute(
            path: '/rekap-kas',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: RekapKasScreen()),
          ),
          GoRoute(
            path: '/absensi',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: AttendanceScreen()),
          ),
          GoRoute(
            path: '/stock-opname',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: StockOpnameListScreen()),
          ),
          GoRoute(
            path: '/reports',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: ReportScreen()),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                const NoTransitionPage(child: SettingsScreen()),
          ),
        ],
      ),

      // Routes outside shell
      GoRoute(path: '/cart', builder: (context, state) => const CartScreen()),
      GoRoute(
        path: '/all-transactions',
        builder: (context, state) => const AllTransactionsScreen(),
      ),
      GoRoute(
        path: '/products/create',
        builder: (context, state) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/products/edit/:id',
        builder: (context, state) =>
            ProductFormScreen(productId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/rekap-kas/tambah',
        builder: (context, state) => const AddExpenseScreen(),
      ),
      GoRoute(
        path: '/rekap-kas/riwayat',
        builder: (context, state) => const RiwayatScreen(),
      ),
      GoRoute(
        path: '/rekap-kas/kategori',
        builder: (context, state) => const ManageCategoriesScreen(),
      ),

      // Absensi sub-routes (outside shell — push-style)
      GoRoute(
        path: '/absensi/rekap',
        builder: (context, state) => const DailyRecapScreen(),
      ),
      GoRoute(
        path: '/absensi/karyawan',
        builder: (context, state) => const ManageEmployeesScreen(),
      ),

      // Stock Opname sub-routes
      GoRoute(
        path: '/stock-opname/:id',
        builder: (context, state) =>
            StockOpnameDetailScreen(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/stock-opname/:id/review',
        builder: (context, state) =>
            StockOpnameReviewScreen(sessionId: state.pathParameters['id']!),
      ),

      GoRoute(
        path: '/settings/tax',
        builder: (context, state) => const TaxSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/receipt',
        builder: (context, state) => const ReceiptDisplaySettingsScreen(),
      ),
    ],
  );
});
