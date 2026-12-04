import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/permissions.dart';
import '../models/store_member.dart';
import '../services/rbac_service.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';

final rbacServiceProvider = Provider<RbacService>((ref) => RbacService());

typedef CancelRefreshTimer = void Function();
typedef PermissionRefreshScheduler =
    CancelRefreshTimer Function(Duration interval, VoidCallback onTick);

CancelRefreshTimer _schedulePermissionRefresh(
  Duration interval,
  VoidCallback onTick,
) {
  final timer = Timer.periodic(interval, (_) => onTick());
  return timer.cancel;
}

/// Scheduler yang dipakai [PermissionRefreshHost]; dapat diganti di test.
final permissionRefreshSchedulerProvider = Provider<PermissionRefreshScheduler>(
  (ref) => _schedulePermissionRefresh,
);

class PermissionRefreshCoordinator with WidgetsBindingObserver {
  PermissionRefreshCoordinator({
    required this.refresh,
    PermissionRefreshScheduler scheduler = _schedulePermissionRefresh,
  }) : _scheduler = scheduler {
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  final Future<void> Function() refresh;
  final PermissionRefreshScheduler _scheduler;

  CancelRefreshTimer? _cancelTimer;
  bool _refreshing = false;
  bool _disposed = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    handleLifecycleChange(state);
  }

  void handleLifecycleChange(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      unawaited(_requestRefresh());
      return;
    }
    _stopPolling();
  }

  void _startPolling() {
    _stopPolling();
    _cancelTimer = _scheduler(
      const Duration(seconds: 60),
      () => unawaited(_requestRefresh()),
    );
  }

  void _stopPolling() {
    _cancelTimer?.call();
    _cancelTimer = null;
  }

  Future<void> _requestRefresh() async {
    if (_disposed || _refreshing) return;
    _refreshing = true;
    try {
      await refresh();
    } catch (error, stackTrace) {
      AppLogger.error(
        'Failed to refresh store access',
        tag: 'PermissionRefreshCoordinator',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      _refreshing = false;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _stopPolling();
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// Peran & izin efektif pengguna pada toko aktif.
///
/// Sumber kebenaran tetap server; nilai ini hanya cermin untuk UI.
class StoreAccessNotifier extends AsyncNotifier<StoreAccess> {
  bool _refreshInProgress = false;

  @override
  Future<StoreAccess> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(rbacServiceProvider);
    return service.fetchAccess();
  }

  Future<void> refresh() async {
    if (_refreshInProgress) return;
    _refreshInProgress = true;
    // Riverpod 3 mempertahankan nilai terakhir saat state di-set ke loading,
    // sehingga kontrol tidak berkedip selama refresh. Error tetap menang di
    // gate izin, jadi izin basi tidak pernah dipakai.
    state = const AsyncValue.loading();
    try {
      state = await AsyncValue.guard(
        () => ref.read(rbacServiceProvider).fetchAccess(),
      );
    } finally {
      _refreshInProgress = false;
    }
  }
}

final storeAccessProvider =
    AsyncNotifierProvider<StoreAccessNotifier, StoreAccess>(
      StoreAccessNotifier.new,
    );

/// `true` bila pengguna memiliki izin tertentu.
///
/// Aturan fail-closed: izin tidak diketahui (cold start) atau gagal dibaca
/// menghasilkan `false`. Saat refresh berjalan dengan nilai terakhir yang masih
/// tersimpan, nilai itu dipakai supaya kontrol tidak berkedip dan isian yang
/// sedang dikerjakan tidak hilang; server tetap memeriksa ulang setiap aksi.
final canProvider = Provider.family<bool, String>((ref, permission) {
  final access = ref.watch(storeAccessProvider);
  if (access.hasError) return false;
  return access.value?.can(permission) ?? false;
});

final currentRoleProvider = Provider<String>((ref) {
  final access = ref.watch(storeAccessProvider);
  if (access.hasError) return '';
  return access.value?.role ?? '';
});

enum RoleResolution { loading, error, resolved }

final roleResolutionProvider = Provider<RoleResolution>((ref) {
  final role = ref.watch(currentRoleProvider);
  if (role.isNotEmpty) return RoleResolution.resolved;
  final access = ref.watch(storeAccessProvider);
  if (access.hasError) return RoleResolution.error;
  if (access.isLoading) return RoleResolution.loading;
  return RoleResolution.resolved;
});

final roleResolvedProvider = Provider<bool>(
  (ref) => ref.watch(roleResolutionProvider) == RoleResolution.resolved,
);

/// `true` bila peran pengguna adalah pemilik toko (K35 final).
bool isOwnerRole(String role) => role == StoreRole.owner;

/// Daftar anggota toko untuk layar kelola akses.
class StoreMembersNotifier extends AsyncNotifier<List<StoreMember>> {
  @override
  Future<List<StoreMember>> build() async {
    ref.watch(authEpochProvider);
    return ref.watch(rbacServiceProvider).fetchMembers();
  }

  Future<String?> setRole({required String email, required String role}) async {
    try {
      await ref
          .read(rbacServiceProvider)
          .upsertMember(email: email, role: role);
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error setting member role: $e', tag: 'RbacProvider');
      return _friendly(e);
    }
  }

  Future<String?> deactivate(String userId) async {
    try {
      await ref.read(rbacServiceProvider).deactivateMember(userId);
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error deactivating member: $e', tag: 'RbacProvider');
      return _friendly(e);
    }
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(rbacServiceProvider).fetchMembers(),
    );
  }

  /// Pesan galat yang bisa ditampilkan ke pengguna.
  String _friendly(Object error) => userMessage(error);
}

final storeMembersProvider =
    AsyncNotifierProvider<StoreMembersNotifier, List<StoreMember>>(
      StoreMembersNotifier.new,
    );

/// Membungkus UI yang hanya boleh dilihat pemilik izin tertentu.
///
/// - akses belum diketahui (cold start) → `lockedFallback` (default: kosong)
/// - akses gagal dibaca → `lockedFallback`, izin lama tidak dipakai
/// - izin tidak dimiliki → `lockedFallback`
class PermissionGate extends ConsumerWidget {
  const PermissionGate({
    super.key,
    required this.permission,
    required this.child,
    this.lockedFallback,
    this.hideWhileLoading = false,
  });

  final String permission;
  final Widget child;
  final Widget? lockedFallback;
  final bool hideWhileLoading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(storeAccessProvider);

    if (access.isLoading && hideWhileLoading) {
      return const SizedBox.shrink();
    }

    final allowed =
        !access.hasError && (access.value?.can(permission) ?? false);
    if (!allowed) return lockedFallback ?? const SizedBox.shrink();
    return child;
  }
}

/// Versi boolean untuk logika di dalam `build`. Aturannya sama dengan
/// [canProvider]: error berarti tolak, nilai terakhir hanya dipakai selama
/// refresh berjalan agar kontrol tidak berkedip.
bool canWidget(WidgetRef ref, String permission) {
  final access = ref.watch(storeAccessProvider);
  if (access.hasError) return false;
  return access.value?.can(permission) ?? false;
}

/// Semua peran yang boleh ditetapkan pemilik.
const List<String> assignableRoles = StoreRole.assignable;
