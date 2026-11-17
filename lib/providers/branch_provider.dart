import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/branch.dart';
import '../services/branch_service.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';
import 'auth_provider.dart';

final branchServiceProvider = Provider<BranchService>((ref) => BranchService());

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

  Future<String?> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
  }) async {
    return _mutateBranch(() async {
      await ref
          .read(branchServiceProvider)
          .createBranch(
            name: name,
            address: address,
            phone: phone,
            businessType: businessType,
            inventoryEnabled: inventoryEnabled,
          );
    });
  }

  Future<String?> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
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
          );
    });
  }

  Future<String?> _mutateBranch(Future<void> Function() mutation) async {
    try {
      await mutation();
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

  String _friendlyError(Object error) {
    final text = error.toString();
    final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
    if (match != null) return match.group(1)!.trim();
    return text.replaceFirst('Exception: ', '');
  }
}

final branchesProvider = AsyncNotifierProvider<BranchesNotifier, List<Branch>>(
  BranchesNotifier.new,
);
