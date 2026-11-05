import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/permissions.dart';
import '../models/store_member.dart';
import '../services/rbac_service.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';

final rbacServiceProvider = Provider<RbacService>((ref) => RbacService());

/// Peran & izin efektif pengguna pada toko aktif.
///
/// Sumber kebenaran tetap server; nilai ini hanya cermin untuk UI.
class StoreAccessNotifier extends AsyncNotifier<StoreAccess> {
  @override
  Future<StoreAccess> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(rbacServiceProvider);
    return service.fetchAccess();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(rbacServiceProvider).fetchAccess(),
    );
  }
}

final storeAccessProvider =
    AsyncNotifierProvider<StoreAccessNotifier, StoreAccess>(
      StoreAccessNotifier.new,
    );

/// `true` bila pengguna memiliki izin tertentu. Saat akses masih dimuat atau
/// gagal dibaca, hasilnya `false` (prinsip: tolak dulu, bukan izinkan).
final canProvider = Provider.family<bool, String>((ref, permission) {
  final access = ref.watch(storeAccessProvider).value;
  return access?.can(permission) ?? false;
});

final currentRoleProvider = Provider<String>((ref) {
  return ref.watch(storeAccessProvider).value?.role ?? '';
});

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

  /// Pesan error dari PostgREST biasanya berbentuk
  /// `PostgrestException(message: ..., code: ...)`. Ambil bagian pesannya saja.
  String _friendly(Object error) {
    final text = error.toString();
    final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
    if (match != null) return match.group(1)!.trim();
    return text.replaceFirst('Exception: ', '');
  }
}

final storeMembersProvider =
    AsyncNotifierProvider<StoreMembersNotifier, List<StoreMember>>(
      StoreMembersNotifier.new,
    );

/// Membungkus UI yang hanya boleh dilihat pemilik izin tertentu.
///
/// - akses belum diketahui → `lockedFallback` (default: kosong)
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

    final allowed = access.value?.can(permission) ?? false;
    if (!allowed) return lockedFallback ?? const SizedBox.shrink();
    return child;
  }
}

/// Versi boolean untuk logika di dalam `build`.
bool canWidget(WidgetRef ref, String permission) {
  final access = ref.watch(storeAccessProvider).value;
  return access?.can(permission) ?? false;
}

/// Label peran untuk ditampilkan di UI.
String roleLabel(String role) => StoreRole.labelOf(role);

/// Semua peran yang boleh ditetapkan pemilik.
const List<String> assignableRoles = StoreRole.assignable;
