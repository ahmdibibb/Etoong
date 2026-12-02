import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../devices/providers/device_providers.dart';
import '../../employees/models/team_member.dart';
import '../../employees/services/employee_service.dart';
import '../models/activity_log_entry.dart';
import '../repositories/activity_log_repository.dart';

final activityLogRepositoryProvider = Provider<ActivityLogRepository>(
  (ref) => ActivityLogRepository(),
);

/// Ukuran halaman keyset; dapat di-override di test.
final activityLogPageSizeProvider = Provider<int>((ref) => 50);

final activityLogTeamProvider = FutureProvider.autoDispose
    .family<List<TeamMember>, String>((ref, storeId) {
      ref.watch(authEpochProvider);
      return ref.watch(employeeServiceProvider).listTeam(storeId);
    });

typedef ActivityLogScope = ({String userId, int epoch, String? deviceStoreId});

/// Kebijakan cakupan log aktivitas sesuai K35 final & K36:
/// - Wajib punya `reports.view`.
/// - Pemilik: semua cabang berizin di perangkat apa pun (`deviceStoreId = null`).
/// - Peran lain dengan `reports.view`: di mode pemilik semua cabang berizin;
///   di mode kasir hanya cabang perangkat; saat mode belum diketahui tidak
///   memanggil RPC lintas cabang (`null`).
final activityLogScopeProvider = Provider.autoDispose<ActivityLogScope?>((ref) {
  if (!ref.watch(canProvider(Perm.reportsView))) return null;
  final role = ref.watch(currentRoleProvider);
  final isOwner = isOwnerRole(role);
  final cashierMode = ref.watch(cashierModeProvider);
  if (!isOwner && cashierMode == null) return null;
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  final workspace = resolveEffectiveWorkspace(
    role: role,
    cashierMode: cashierMode,
    readWorkspace: () => ref.watch(workspaceProvider),
  );

  String? scopedStoreId;
  if (!isOwner && cashierMode == true) {
    scopedStoreId = ref.watch(
      deviceRosterProvider.select((roster) => roster.asData?.value.storeId),
    );
    if (scopedStoreId == null) return null;
  } else if (isOwner &&
      cashierMode != true &&
      workspace == OwnerWorkspace.outlet) {
    scopedStoreId =
        ref.watch(
          branchesProvider.select(
            (branches) => branches.asData?.value
                .where((b) => b.isCurrent)
                .firstOrNull
                ?.id,
          ),
        ) ??
        ref.watch(settingsProvider.select((s) => s.storeId));
    if (scopedStoreId == null || scopedStoreId.isEmpty) return null;
  }

  return (
    userId: userId,
    epoch: ref.watch(authEpochProvider),
    deviceStoreId: scopedStoreId,
  );
});

class ActivityLogState {
  const ActivityLogState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.error,
    this.loadMoreError,
    this.selectedStoreId,
    this.selectedActorId,
    this.selectedGroups = const {},
  });

  final List<ActivityLogEntry> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Object? error;
  final Object? loadMoreError;
  final String? selectedStoreId;
  final String? selectedActorId;
  final Set<ActivityFilterGroup> selectedGroups;

  bool get hasActiveFilters =>
      selectedStoreId != null ||
      selectedActorId != null ||
      selectedGroups.isNotEmpty;

  ActivityLogState copyWith({
    List<ActivityLogEntry>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? error = _unset,
    Object? loadMoreError = _unset,
    String? Function()? selectedStoreId,
    String? Function()? selectedActorId,
    Set<ActivityFilterGroup>? selectedGroups,
  }) {
    return ActivityLogState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: identical(error, _unset) ? this.error : error,
      loadMoreError: identical(loadMoreError, _unset)
          ? this.loadMoreError
          : loadMoreError,
      selectedStoreId: selectedStoreId != null
          ? selectedStoreId()
          : this.selectedStoreId,
      selectedActorId: selectedActorId != null
          ? selectedActorId()
          : this.selectedActorId,
      selectedGroups: selectedGroups ?? this.selectedGroups,
    );
  }
}

const Object _unset = Object();

final activityLogProvider =
    NotifierProvider.autoDispose<ActivityLogNotifier, ActivityLogState>(
      ActivityLogNotifier.new,
    );

class ActivityLogNotifier extends Notifier<ActivityLogState> {
  int _requestSeq = 0;
  DateTime? _cursorCreatedAt;
  String? _cursorId;
  ActivityLogScope? _activeScope;

  @override
  ActivityLogState build() {
    final scope = ref.watch(activityLogScopeProvider);
    ref.listen<bool>(isOfflineProvider, (previous, offline) {
      if (previous == true && !offline && _activeScope != null) {
        unawaited(refresh());
      }
    });
    final seq = ++_requestSeq;
    _cursorCreatedAt = null;
    _cursorId = null;
    _activeScope = scope;
    if (scope == null) {
      return const ActivityLogState();
    }
    Future.microtask(() {
      if (ref.mounted && seq == _requestSeq) {
        unawaited(_fetchInitial(seq, scope));
      }
    });
    return const ActivityLogState(isLoading: true);
  }

  Future<void> refresh() async {
    final scope = _activeScope;
    if (scope == null) return;
    final seq = ++_requestSeq;
    _cursorCreatedAt = null;
    _cursorId = null;
    state = state.copyWith(
      items: const [],
      isLoading: true,
      isLoadingMore: false,
      hasMore: false,
      error: null,
      loadMoreError: null,
    );
    await _fetchInitial(seq, scope);
  }

  Future<void> setStoreFilter(String? storeId) async {
    if (state.selectedStoreId == storeId) return;
    state = state.copyWith(
      selectedStoreId: () => storeId,
      selectedActorId: () => null,
    );
    await refresh();
  }

  Future<void> setActorFilter(String? actorId) async {
    if (state.selectedActorId == actorId) return;
    state = state.copyWith(selectedActorId: () => actorId);
    await refresh();
  }

  Future<void> toggleGroupFilter(ActivityFilterGroup group) async {
    final next = {...state.selectedGroups};
    if (!next.add(group)) next.remove(group);
    state = state.copyWith(selectedGroups: next);
    await refresh();
  }

  Future<void> resetFilters() async {
    if (!state.hasActiveFilters) return;
    state = state.copyWith(
      selectedStoreId: () => null,
      selectedActorId: () => null,
      selectedGroups: const {},
    );
    await refresh();
  }

  Future<void> loadMore() async {
    final scope = _activeScope;
    if (scope == null ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        _cursorCreatedAt == null ||
        _cursorId == null) {
      return;
    }
    final seq = _requestSeq;
    state = state.copyWith(isLoadingMore: true, loadMoreError: null);
    await _fetchPage(seq, scope, append: true);
  }

  Future<void> _fetchInitial(int seq, ActivityLogScope scope) async {
    await _fetchPage(seq, scope, append: false);
  }

  Future<void> _fetchPage(
    int seq,
    ActivityLogScope scope, {
    required bool append,
  }) async {
    if (ref.read(isOfflineProvider)) {
      if (seq != _requestSeq || !ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: state.items.isEmpty ? StateError('Offline') : null,
      );
      return;
    }

    final pageSize = ref.read(activityLogPageSizeProvider);
    final selectedStore = state.selectedStoreId;
    final storeIds = scope.deviceStoreId != null
        ? [scope.deviceStoreId!]
        : (selectedStore != null ? [selectedStore] : null);
    final filter = actionFilterForGroups(state.selectedGroups);

    try {
      final raw = await ref
          .read(activityLogRepositoryProvider)
          .fetchActivityLog(
            storeIds: storeIds,
            actorId: state.selectedActorId,
            actions: filter.actions,
            excludeActions: filter.excludeActions,
            beforeCreatedAt: append ? _cursorCreatedAt : null,
            beforeId: append ? _cursorId : null,
            limit: pageSize,
          );
      if (!ref.mounted ||
          seq != _requestSeq ||
          ref.read(activityLogScopeProvider) != scope) {
        return;
      }

      if (raw.isNotEmpty) {
        _cursorCreatedAt = raw.last.createdAt;
        _cursorId = raw.last.id;
      }

      final combined = append ? _dedupMerge(state.items, raw) : raw;
      state = state.copyWith(
        items: combined,
        isLoading: false,
        isLoadingMore: false,
        hasMore: raw.length >= pageSize,
        error: null,
        loadMoreError: null,
      );
    } catch (error) {
      if (!ref.mounted ||
          seq != _requestSeq ||
          ref.read(activityLogScopeProvider) != scope) {
        return;
      }
      if (append) {
        state = state.copyWith(isLoadingMore: false, loadMoreError: error);
      } else {
        state = state.copyWith(isLoading: false, error: error);
      }
    }
  }

  List<ActivityLogEntry> _dedupMerge(
    List<ActivityLogEntry> existing,
    List<ActivityLogEntry> incoming,
  ) {
    final seen = {for (final item in existing) item.id};
    return [
      ...existing,
      for (final item in incoming)
        if (seen.add(item.id)) item,
    ];
  }
}
