import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../activity_log/models/activity_log_entry.dart';
import '../../activity_log/providers/activity_log_provider.dart';
import '../models/business_overview.dart';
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

final businessActivityPreviewProvider =
    FutureProvider<List<ActivityLogEntry>>((ref) async {
      ref.watch(authEpochProvider);
      if (!ref.watch(canProvider(Perm.reportsView))) return const [];
      if (ref.watch(currentUserIdProvider) == null) return const [];
      if (ref.watch(isOfflineProvider)) return const [];
      return ref
          .watch(activityLogRepositoryProvider)
          .fetchActivityLog(limit: 10);
    });
