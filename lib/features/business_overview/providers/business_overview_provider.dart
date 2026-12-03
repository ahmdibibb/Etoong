import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/permissions.dart';
import '../../../models/financial_report.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/report_provider.dart';
import '../../activity_log/models/activity_log_entry.dart';
import '../../activity_log/providers/activity_log_provider.dart';
import '../models/business_overview.dart';
import '../models/business_period.dart';
import '../repositories/business_overview_repository.dart';

final businessOverviewRepositoryProvider = Provider<BusinessOverviewRepository>(
  (ref) => BusinessOverviewRepository(),
);

final businessOverviewProvider = FutureProvider<BusinessOverview>((ref) async {
  ref.watch(authEpochProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) {
    throw StateError('Sesi pengguna tidak tersedia');
  }
  return ref.watch(businessOverviewRepositoryProvider).fetchOverview(days: 7);
});

final businessFinancialReportProvider = FutureProvider.autoDispose
    .family<
      FinancialReport,
      ({BusinessPeriod period, DateTime today, bool trend})
    >((ref, request) {
      ref.watch(authEpochProvider);
      return ref
          .watch(financialReportServiceProvider)
          .fetchReport(
            start: request.period.startFor(request.today, trend: request.trend),
            end: request.today,
            scope: ReportScope.organization,
          );
    });

final businessActivityPreviewProvider = FutureProvider<List<ActivityLogEntry>>((
  ref,
) async {
  ref.watch(authEpochProvider);
  if (!ref.watch(canProvider(Perm.reportsView))) return const [];
  if (ref.watch(currentUserIdProvider) == null) return const [];
  if (ref.watch(isOfflineProvider)) return const [];
  return ref.watch(activityLogRepositoryProvider).fetchActivityLog(limit: 5);
});

/// Penanda penutupan kartu "Langkah awal perangkat & tim" per akun di SharedPreferences.
class BusinessOnboardingDismissedNotifier extends AsyncNotifier<bool> {
  static String storageKey(String userId) =>
      'business_onboarding_dismissed_$userId';

  @override
  Future<bool> build() async {
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null || userId.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(storageKey(userId)) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> dismiss() async {
    final userId = ref.read(currentUserIdProvider);
    state = const AsyncData(true);
    if (userId == null || userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(storageKey(userId), true);
    } catch (_) {
      // Penutupan sesi tetap berlaku meski penyimpanan lokal tidak tersedia.
    }
  }
}

final businessOnboardingDismissedProvider =
    AsyncNotifierProvider<BusinessOnboardingDismissedNotifier, bool>(
      BusinessOnboardingDismissedNotifier.new,
    );
