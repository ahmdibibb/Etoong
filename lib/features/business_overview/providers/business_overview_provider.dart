import 'package:flutter_riverpod/flutter_riverpod.dart';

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
