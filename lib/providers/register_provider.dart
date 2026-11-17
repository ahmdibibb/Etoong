import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/permissions.dart';
import '../models/register.dart';
import '../services/register_service.dart';
import '../utils/app_logger.dart';
import '../utils/idempotency.dart';
import 'auth_epoch_provider.dart';
import 'auth_provider.dart';
import 'rbac_provider.dart';

const _installationIdKey = 'etoong.installation_id.v1';

class RegisterBindingStore {
  Future<String>? _installationIdFuture;

  Future<String> installationId() {
    return _installationIdFuture ??= _loadInstallationId();
  }

  Future<String> _loadInstallationId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_installationIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = Idempotency.newKey('installation');
    await prefs.setString(_installationIdKey, created);
    return created;
  }

  Future<String> _key({required String userId, required String storeId}) async {
    final deviceId = await installationId();
    return 'etoong.register_binding.v1.$deviceId.$userId.$storeId';
  }

  Future<String?> readBinding({
    required String userId,
    required String storeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(await _key(userId: userId, storeId: storeId));
  }

  Future<void> saveBinding({
    required String userId,
    required String storeId,
    required String registerId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      await _key(userId: userId, storeId: storeId),
      registerId,
    );
  }

  Future<void> clearBinding({
    required String userId,
    required String storeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(await _key(userId: userId, storeId: storeId));
  }
}

final registerServiceProvider = Provider<RegisterService>(
  (ref) => RegisterService(),
);

final registerBindingStoreProvider = Provider<RegisterBindingStore>(
  (ref) => RegisterBindingStore(),
);

final authorizedRegistersProvider = FutureProvider<List<Register>>((ref) async {
  ref.watch(authEpochProvider);
  final userId = ref.watch(currentUserIdProvider);
  final profile = await ref.watch(profileProvider.future);
  if (userId == null || profile?.storeId == null || profile!.storeId!.isEmpty) {
    return const [];
  }
  return ref.watch(registerServiceProvider).fetchRegisters();
});

class RegisterManagementNotifier extends AsyncNotifier<List<Register>> {
  @override
  Future<List<Register>> build() async {
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    final profile = await ref.watch(profileProvider.future);
    if (userId == null ||
        profile?.storeId == null ||
        profile!.storeId!.isEmpty) {
      return const [];
    }
    final access = await ref.watch(storeAccessProvider.future);
    if (!access.can(Perm.shiftManage)) return const [];
    return ref
        .watch(registerServiceProvider)
        .fetchRegisters(includeInactive: true);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final access = await ref.read(storeAccessProvider.future);
      if (!access.can(Perm.shiftManage)) return const <Register>[];
      return ref
          .read(registerServiceProvider)
          .fetchRegisters(includeInactive: true);
    });
  }

  Future<String?> create({required String code, required String name}) {
    return _mutate(
      () => ref
          .read(registerServiceProvider)
          .createRegister(code: code.trim().toUpperCase(), name: name.trim()),
    );
  }

  Future<String?> updateRegister({
    required String registerId,
    required String code,
    required String name,
  }) {
    return _mutate(
      () => ref
          .read(registerServiceProvider)
          .updateRegister(
            registerId: registerId,
            code: code.trim().toUpperCase(),
            name: name.trim(),
          ),
    );
  }

  Future<String?> setActive({
    required Register register,
    required bool isActive,
    String? reason,
  }) async {
    if (!isActive && register.hasOpenShift) {
      return 'Register tidak dapat dinonaktifkan karena shift masih terbuka.';
    }
    final normalizedReason = reason?.trim();
    if (!isActive && (normalizedReason == null || normalizedReason.isEmpty)) {
      return 'Alasan menonaktifkan register wajib diisi.';
    }
    return _mutate(
      () => ref
          .read(registerServiceProvider)
          .setRegisterActive(
            registerId: register.id,
            isActive: isActive,
            reason: normalizedReason,
          ),
    );
  }

  Future<String?> _mutate(Future<Object?> Function() mutation) async {
    final accessState = ref.read(storeAccessProvider);
    final access = accessState.hasError ? null : accessState.value;
    if (access == null || !access.can(Perm.storeSettings)) {
      return 'Perubahan register memerlukan izin pengaturan toko.';
    }

    try {
      await mutation();
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal menyimpan register',
        tag: 'RegisterProvider',
        error: error,
        stackTrace: stackTrace,
      );
      return _friendlyError(error);
    }

    if (!ref.mounted) return 'Sesi berubah sebelum perubahan selesai.';
    ref.invalidate(authorizedRegistersProvider);
    ref.invalidate(selectedRegisterProvider);

    try {
      state = AsyncValue.data(
        await ref
            .read(registerServiceProvider)
            .fetchRegisters(includeInactive: true),
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        'Register tersimpan, tetapi daftar gagal dimuat ulang',
        tag: 'RegisterProvider',
        error: error,
        stackTrace: stackTrace,
      );
      state = AsyncValue.error(
        StateError(
          'Perubahan tersimpan, tetapi daftar register gagal dimuat ulang.',
        ),
        stackTrace,
      );
    }
    return null;
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
    if (match != null) return match.group(1)!.trim();
    return text.replaceFirst('Exception: ', '');
  }
}

final registerManagementProvider =
    AsyncNotifierProvider<RegisterManagementNotifier, List<Register>>(
      RegisterManagementNotifier.new,
    );

class SelectedRegisterNotifier extends AsyncNotifier<Register?> {
  @override
  Future<Register?> build() async {
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    final profile = await ref.watch(profileProvider.future);
    final storeId = profile?.storeId;
    if (userId == null || storeId == null || storeId.isEmpty) return null;

    final registers = await ref.watch(authorizedRegistersProvider.future);
    final bindings = ref.watch(registerBindingStoreProvider);
    final boundId = await bindings.readBinding(
      userId: userId,
      storeId: storeId,
    );
    if (boundId == null) return null;

    for (final register in registers) {
      if (register.id == boundId && register.isActive) return register;
    }
    await bindings.clearBinding(userId: userId, storeId: storeId);
    return null;
  }

  Future<void> select(Register? register) async {
    final userId = ref.read(currentUserIdProvider);
    final profile = await ref.read(profileProvider.future);
    final storeId = profile?.storeId;
    if (userId == null || storeId == null || storeId.isEmpty) {
      throw StateError('Akun dan cabang aktif belum tersedia');
    }

    final bindings = ref.read(registerBindingStoreProvider);
    if (register == null) {
      await bindings.clearBinding(userId: userId, storeId: storeId);
      state = const AsyncValue.data(null);
      return;
    }

    final registers = await ref.read(authorizedRegistersProvider.future);
    final authorized = registers.any(
      (candidate) =>
          candidate.id == register.id &&
          candidate.storeId == storeId &&
          candidate.isActive,
    );
    if (!authorized) {
      await bindings.clearBinding(userId: userId, storeId: storeId);
      state = const AsyncValue.data(null);
      throw StateError('Register tidak aktif atau bukan milik cabang ini');
    }

    await bindings.saveBinding(
      userId: userId,
      storeId: storeId,
      registerId: register.id,
    );
    state = AsyncValue.data(register);
  }

  Future<void> refresh() async {
    ref.invalidate(authorizedRegistersProvider);
    ref.invalidateSelf();
  }
}

final selectedRegisterProvider =
    AsyncNotifierProvider<SelectedRegisterNotifier, Register?>(
      SelectedRegisterNotifier.new,
    );
