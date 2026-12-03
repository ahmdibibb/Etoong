import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/branch.dart';
import '../services/branch_service.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';

const _lastActiveBranchMessage = 'Usaha harus punya minimal satu outlet aktif.';

String branchStatusErrorMessage(Object error) {
  final message = switch (error) {
    PostgrestException(:final message) => message,
    String value => value,
    _ => null,
  };
  if (message != null) {
    if (message.contains(
      'Organisasi harus memiliki minimal satu branch aktif',
    )) {
      return _lastActiveBranchMessage;
    }
    if (message.contains('Branch aktif saat ini tidak dapat dinonaktifkan')) {
      return 'Outlet sedang aktif di akun. Pindahkan outlet aktif lalu coba lagi.';
    }
    if (error is String) return error;
  }
  return userMessage(error);
}

final branchServiceProvider = Provider<BranchService>((ref) => BranchService());

final organizationBranchesProvider = FutureProvider<List<Branch>>((ref) async {
  ref.watch(authEpochProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const [];
  return ref.watch(branchServiceProvider).fetchOrganizationBranches();
});

final activeBranchNameProvider = Provider<String>((ref) {
  final branches = ref.watch(branchesProvider).asData?.value;
  final name = branches
      ?.where((branch) => branch.isCurrent)
      .firstOrNull
      ?.name
      .trim();
  if (name != null && name.isNotEmpty) return name;
  return ref.watch(
    settingsProvider.select((settings) => settings.storeName.trim()),
  );
});

class BranchesNotifier extends AsyncNotifier<List<Branch>> {
  bool _switchInProgress = false;
  bool _refreshInProgress = false;

  @override
  Future<List<Branch>> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const [];
    return ref.watch(branchServiceProvider).fetchBranches();
  }

  Future<void> refresh() async {
    if (_refreshInProgress) return;
    _refreshInProgress = true;
    state = const AsyncValue.loading();
    try {
      state = await AsyncValue.guard(
        () => ref.read(branchServiceProvider).fetchBranches(),
      );
    } finally {
      _refreshInProgress = false;
    }
  }

  Future<String?> switchBranch(String branchId) async {
    if (_switchInProgress) return 'Perpindahan branch sedang diproses.';

    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return 'Sesi pengguna tidak tersedia.';

    _switchInProgress = true;
    var serverSwitched = false;
    try {
      await ref.read(branchServiceProvider).switchActiveBranch(branchId);
      serverSwitched = true;

      if (!ref.mounted || ref.read(currentUserIdProvider) != userId) {
        return 'Sesi berubah sebelum perpindahan branch selesai.';
      }

      ref.invalidate(profileProvider);
      try {
        await ref.read(profileProvider.future);
      } finally {
        if (ref.mounted && ref.read(currentUserIdProvider) == userId) {
          ref.read(authEpochProvider.notifier).bump();
        }
      }

      if (!ref.mounted || ref.read(currentUserIdProvider) != userId) {
        return 'Sesi berubah sebelum perpindahan branch selesai.';
      }

      state = AsyncValue.data(
        await ref.read(branchServiceProvider).fetchBranches(),
      );
      return null;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal berpindah branch',
        tag: 'BranchProvider',
        error: error,
        stackTrace: stackTrace,
      );
      if (serverSwitched && ref.mounted) {
        ref.invalidate(profileProvider);
      }
      return _friendlyError(error);
    } finally {
      _switchInProgress = false;
    }
  }

  Future<String> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool? taxEnabled,
    double? taxRate,
  }) async {
    final userId = ref.read(currentUserIdProvider);
    final service = ref.read(branchServiceProvider);
    final branch = await service.createBranch(
      name: name,
      address: address,
      phone: phone,
      businessType: businessType,
      inventoryEnabled: inventoryEnabled,
      province: province,
      city: city,
      taxEnabled: taxEnabled,
      taxRate: taxRate,
    );
    if (ref.mounted && ref.read(currentUserIdProvider) == userId) {
      try {
        await reloadForBranchWizard();
      } catch (error, stackTrace) {
        AppLogger.error(
          'Outlet dibuat, daftar cabang gagal dimuat ulang',
          tag: 'BranchProvider',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    return branch.id;
  }

  Future<List<Branch>> reloadForBranchWizard() async {
    final userId = ref.read(currentUserIdProvider);
    ref.invalidate(organizationBranchesProvider);
    final branches = await ref
        .read(branchServiceProvider)
        .fetchBranches()
        .timeout(const Duration(seconds: 30));
    if (ref.mounted && ref.read(currentUserIdProvider) == userId) {
      state = AsyncValue.data(branches);
    }
    return branches;
  }

  Future<String?> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool setRegion = false,
  }) async {
    return _mutateBranch(() async {
      await ref
          .read(branchServiceProvider)
          .updateBranch(
            branchId: branchId,
            name: name,
            address: address,
            phone: phone,
            businessType: businessType,
            inventoryEnabled: inventoryEnabled,
            province: province,
            city: city,
            setRegion: setRegion,
          );
    });
  }

  Future<String?> updateOrganizationProfile({
    required String organizationId,
    required String name,
  }) async {
    return _mutateBranch(() async {
      await ref
          .read(branchServiceProvider)
          .updateOrganizationProfile(
            organizationId: organizationId,
            name: name,
          );
    });
  }

  Future<String?> setBranchActive({
    required String branchId,
    required bool isActive,
  }) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return 'Sesi pengguna tidak tersedia.';
    if (!isActive) {
      final orgList =
          ref.read(organizationBranchesProvider).asData?.value ??
          const <Branch>[];
      final authList = state.asData?.value ?? const <Branch>[];
      final byId = <String, Branch>{
        for (final branch in orgList) branch.id: branch,
        for (final branch in authList) branch.id: branch,
      };
      if (byId.isNotEmpty) {
        final otherActive = byId.values
            .where((branch) => branch.isActive && branch.id != branchId)
            .firstOrNull;
        if (otherActive == null) {
          return _lastActiveBranchMessage;
        }
        final currentId =
            authList.where((branch) => branch.isCurrent).firstOrNull?.id ??
            ref.read(settingsProvider).storeId;
        if (currentId == branchId) {
          final switchError = await switchBranch(otherActive.id);
          if (switchError != null) return switchError;
        }
      }
    }
    try {
      await ref
          .read(branchServiceProvider)
          .setBranchActive(branchId: branchId, isActive: isActive);
      if (ref.mounted && ref.read(currentUserIdProvider) == userId) {
        ref.invalidate(organizationBranchesProvider);
        state = AsyncValue.data(
          await ref.read(branchServiceProvider).fetchBranches(),
        );
      }
      return null;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal menyimpan status branch',
        tag: 'BranchProvider',
        error: error,
        stackTrace: stackTrace,
      );
      return branchStatusErrorMessage(error);
    }
  }

  Future<String?> _mutateBranch(Future<void> Function() mutation) async {
    try {
      await mutation();
      ref.invalidate(organizationBranchesProvider);
      state = AsyncValue.data(
        await ref.read(branchServiceProvider).fetchBranches(),
      );
      return null;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Gagal menyimpan branch',
        tag: 'BranchProvider',
        error: error,
        stackTrace: stackTrace,
      );
      return _friendlyError(error);
    }
  }

  String _friendlyError(Object error) => userMessage(error);
}

final branchesProvider = AsyncNotifierProvider<BranchesNotifier, List<Branch>>(
  BranchesNotifier.new,
);
