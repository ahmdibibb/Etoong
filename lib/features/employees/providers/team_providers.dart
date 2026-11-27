import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../devices/providers/device_providers.dart';
import '../models/team_member.dart';
import '../services/employee_service.dart';

enum TeamStatusFilter {
  all('Semua'),
  active('Aktif'),
  inactive('Nonaktif'),
  mustChangePin('Belum ganti PIN'),
  locked('Terkunci');

  const TeamStatusFilter(this.label);

  final String label;

  bool matches(TeamMember member) => switch (this) {
    TeamStatusFilter.all => true,
    TeamStatusFilter.active => member.status == 'active',
    TeamStatusFilter.inactive => !member.isActive,
    TeamStatusFilter.mustChangePin => member.status == 'must_change_pin',
    TeamStatusFilter.locked => member.status == 'locked',
  };
}

final hasEmailMembersProvider = Provider<bool>((ref) {
  if (!ref.watch(canProvider(Perm.staffManage))) return false;
  final team = ref.watch(teamListProvider);
  return !team.hasError &&
      (team.value?.any(
            (member) =>
                member.hasAccount &&
                !member.isInternal &&
                member.role != StoreRole.owner,
          ) ??
          false);
});

class TeamStatusFilterNotifier extends Notifier<TeamStatusFilter> {
  @override
  TeamStatusFilter build() => TeamStatusFilter.all;

  void select(TeamStatusFilter filter) => state = filter;
}

final teamStatusFilterProvider =
    NotifierProvider<TeamStatusFilterNotifier, TeamStatusFilter>(
      TeamStatusFilterNotifier.new,
    );

class TeamListNotifier extends AsyncNotifier<List<TeamMember>> {
  @override
  Future<List<TeamMember>> build() async {
    ref.watch(authEpochProvider);
    final storeId = ref.watch(
      settingsProvider.select((state) => state.storeId),
    );
    if (storeId == null || storeId.isEmpty) return const [];
    return ref.watch(employeeServiceProvider).listTeam(storeId);
  }

  String _requireStore() {
    final storeId = ref.read(settingsProvider).storeId;
    if (storeId == null || storeId.isEmpty) {
      throw StateError('Toko aktif tidak ditemukan');
    }
    return storeId;
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final storeId = ref.read(settingsProvider).storeId;
      if (storeId == null || storeId.isEmpty) return const <TeamMember>[];
      return ref.read(employeeServiceProvider).listTeam(storeId);
    });
  }

  Future<void> _refreshAfterChange() {
    ref.invalidate(deviceRosterProvider);
    return refresh();
  }

  Future<void> createEmployee({
    required String employeeId,
    required String fullName,
    required String role,
    required String? initialPin,
    required String actorPin,
    required List<String> branchIds,
    String? position,
    String? phone,
    String? employeeNumber,
    String? contactEmail,
  }) async {
    try {
      await ref
          .read(employeeServiceProvider)
          .createEmployee(
            storeId: _requireStore(),
            employeeId: employeeId,
            fullName: fullName,
            role: role,
            initialPin: initialPin,
            actorPin: actorPin,
            branchIds: branchIds,
            position: position,
            phone: phone,
            employeeNumber: employeeNumber,
            contactEmail: contactEmail,
          );
    } on EmployeeBranchAccessException {
      await _refreshAfterChange();
      rethrow;
    }
    await _refreshAfterChange();
  }

  Future<void> updateProfile({
    required String employeeId,
    required String? position,
    required String? phone,
    required String? employeeNumber,
    required String? contactEmail,
    String? storeId,
  }) async {
    await ref
        .read(employeeServiceProvider)
        .updateProfile(
          storeId: (storeId != null && storeId.isNotEmpty)
              ? storeId
              : _requireStore(),
          employeeId: employeeId,
          position: position,
          phone: phone,
          employeeNumber: employeeNumber,
          contactEmail: contactEmail,
        );
    await refresh();
  }

  Future<void> linkEmployee({
    required String employeeId,
    required String? initialPin,
    required String actorPin,
  }) async {
    await ref
        .read(employeeServiceProvider)
        .linkEmployee(
          storeId: _requireStore(),
          employeeId: employeeId,
          initialPin: initialPin,
          actorPin: actorPin,
        );
    await _refreshAfterChange();
  }

  Future<void> updateAccess({
    required String employeeId,
    required String role,
    required List<String> branchIds,
    String? storeId,
  }) async {
    await ref
        .read(employeeServiceProvider)
        .updateAccess(
          storeId: (storeId != null && storeId.isNotEmpty)
              ? storeId
              : _requireStore(),
          employeeId: employeeId,
          role: role,
          branchIds: branchIds,
        );
    await _refreshAfterChange();
  }

  Future<void> resetPin({
    required String employeeId,
    required String? userId,
    required String? newPin,
    required String actorPin,
  }) async {
    await ref
        .read(employeeServiceProvider)
        .resetPin(
          employeeId: employeeId,
          userId: userId,
          newPin: newPin,
          actorPin: actorPin,
        );
    await _refreshAfterChange();
  }

  Future<void> setActive({
    required String employeeId,
    required bool active,
  }) async {
    final storeId = _requireStore();
    final service = ref.read(employeeServiceProvider);
    if (active) {
      await service.activate(storeId: storeId, employeeId: employeeId);
    } else {
      await service.deactivate(storeId: storeId, employeeId: employeeId);
    }
    await _refreshAfterChange();
  }
}

final teamListProvider =
    AsyncNotifierProvider<TeamListNotifier, List<TeamMember>>(
      TeamListNotifier.new,
    );

final filteredTeamProvider = Provider<AsyncValue<List<TeamMember>>>((ref) {
  final filter = ref.watch(teamStatusFilterProvider);
  return ref
      .watch(teamListProvider)
      .whenData((members) => members.where(filter.matches).toList());
});
