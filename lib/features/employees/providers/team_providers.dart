import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/workspace_provider.dart';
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

class TeamOutletFilterNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(currentUserIdProvider);
    return null;
  }

  void select(String? storeId) => state = storeId;
}

final teamOutletFilterProvider =
    NotifierProvider<TeamOutletFilterNotifier, String?>(
      TeamOutletFilterNotifier.new,
    );

List<TeamMember> _withoutOwners(Iterable<TeamMember> members) =>
    members.where((member) => member.role != StoreRole.owner).toList();

List<TeamMember> _mergeUniqueTeam(List<List<TeamMember>> branchLists) {
  final byKey = <String, TeamMember>{};
  for (final members in branchLists) {
    for (final member in members) {
      if (member.role == StoreRole.owner) continue;
      final key = member.employeeId ?? 'user:${member.userId ?? member.name}';
      final existing = byKey[key];
      if (existing == null) {
        byKey[key] = member;
        continue;
      }
      final branches = <String, String?>{
        for (final id in {...existing.branchIds, ...member.branchIds}) id: null,
        for (final row in [existing, member])
          for (
            var i = 0;
            i < row.branchIds.length && i < row.branchNames.length;
            i++
          )
            row.branchIds[i]: row.branchNames[i],
      };
      byKey[key] = TeamMember(
        employeeId: existing.employeeId ?? member.employeeId,
        userId: existing.userId ?? member.userId,
        name: existing.name,
        role: existing.role,
        branchNames: [for (final name in branches.values) name ?? 'Outlet'],
        branchIds: branches.keys.toList(),
        isActive: existing.isActive || member.isActive,
        status: existing.status,
        isInternal: existing.isInternal,
        hasAccount: existing.hasAccount || member.hasAccount,
        position: (existing.position?.isNotEmpty ?? false)
            ? existing.position
            : member.position,
        phone: (existing.phone?.isNotEmpty ?? false)
            ? existing.phone
            : member.phone,
        employeeNumber: (existing.employeeNumber?.isNotEmpty ?? false)
            ? existing.employeeNumber
            : member.employeeNumber,
        contactEmail: (existing.contactEmail?.isNotEmpty ?? false)
            ? existing.contactEmail
            : member.contactEmail,
        homeStoreId: existing.homeStoreId ?? member.homeStoreId,
      );
    }
  }
  final merged = byKey.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return merged;
}

class TeamListNotifier extends AsyncNotifier<List<TeamMember>> {
  @override
  Future<List<TeamMember>> build() async {
    ref.watch(authEpochProvider);
    final storeId = ref.watch(
      settingsProvider.select((state) => state.storeId),
    );
    final role = ref.watch(currentRoleProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final inPusat =
        isOwnerRole(role) &&
        resolveEffectiveWorkspace(
              role: role,
              cashierMode: cashierMode,
              readWorkspace: () => ref.watch(workspaceProvider),
            ) ==
            OwnerWorkspace.pusat;
    final branches = inPusat
        ? ref.watch(
            branchesProvider.select((state) => state.value ?? const <Branch>[]),
          )
        : const <Branch>[];
    return _loadMembers(
      service: ref.watch(employeeServiceProvider),
      inPusat: inPusat,
      storeId: storeId,
      branches: branches,
    );
  }

  Future<List<TeamMember>> _loadMembers({
    required EmployeeService service,
    required bool inPusat,
    required String? storeId,
    required List<Branch> branches,
  }) async {
    if (inPusat) {
      final active = branches.where((b) => b.isActive).toList();
      final managed = active.where((b) => b.canManage).toList();
      final targets = (managed.isNotEmpty ? managed : active)
          .map((b) => b.id)
          .toList();
      final resolvedTargets = targets.isNotEmpty
          ? targets
          : [if (storeId != null && storeId.isNotEmpty) storeId];
      if (resolvedTargets.isEmpty) return const [];
      final lists = await Future.wait(resolvedTargets.map(service.listTeam));
      return _mergeUniqueTeam(lists);
    }
    if (storeId == null || storeId.isEmpty) return const [];
    return _withoutOwners(await service.listTeam(storeId))
        .where(
          (member) =>
              member.homeStoreId == storeId ||
              member.branchIds.contains(storeId) ||
              (member.homeStoreId == null && member.branchIds.isEmpty),
        )
        .toList();
  }

  bool _readInPusat() {
    final role = ref.read(currentRoleProvider);
    final cashierMode = ref.read(cashierModeProvider);
    return isOwnerRole(role) &&
        resolveEffectiveWorkspace(
              role: role,
              cashierMode: cashierMode,
              readWorkspace: () => ref.read(workspaceProvider),
            ) ==
            OwnerWorkspace.pusat;
  }

  String? _memberStore(String employeeId) {
    final list = state.value;
    if (list == null) return null;
    for (final member in list) {
      if (member.employeeId == employeeId) {
        final home = member.homeStoreId;
        if (home != null && home.isNotEmpty) return home;
        if (member.branchIds.isNotEmpty) return member.branchIds.first;
      }
    }
    return null;
  }

  String _resolveMutationStore([String? preferred]) {
    if (preferred != null && preferred.isNotEmpty) return preferred;
    if (_readInPusat()) {
      final selectedOutlet = ref.read(teamOutletFilterProvider);
      if (selectedOutlet != null && selectedOutlet.isNotEmpty) {
        return selectedOutlet;
      }
    }
    final storeId = ref.read(settingsProvider).storeId;
    if (storeId != null && storeId.isNotEmpty) return storeId;
    if (_readInPusat()) {
      final branches = ref.read(branchesProvider).value ?? const <Branch>[];
      final fallback = branches.where((b) => b.isActive).firstOrNull?.id;
      if (fallback != null && fallback.isNotEmpty) return fallback;
    }
    throw StateError('Toko aktif tidak ditemukan');
  }

  String _requireStore() => _resolveMutationStore();

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() {
      final inPusat = _readInPusat();
      final storeId = ref.read(settingsProvider).storeId;
      final branches = inPusat
          ? (ref.read(branchesProvider).value ?? const <Branch>[])
          : const <Branch>[];
      return _loadMembers(
        service: ref.read(employeeServiceProvider),
        inPusat: inPusat,
        storeId: storeId,
        branches: branches,
      );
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
            storeId: branchIds.isNotEmpty ? branchIds.first : _requireStore(),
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
          storeId: _resolveMutationStore(_memberStore(employeeId)),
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
    final storeId = _resolveMutationStore(_memberStore(employeeId));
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
  final outletFilter = ref.watch(teamOutletFilterProvider);
  final role = ref.watch(currentRoleProvider);
  final cashierMode = ref.watch(cashierModeProvider);
  final inPusat =
      isOwnerRole(role) &&
      resolveEffectiveWorkspace(
            role: role,
            cashierMode: cashierMode,
            readWorkspace: () => ref.watch(workspaceProvider),
          ) ==
          OwnerWorkspace.pusat;
  return ref
      .watch(teamListProvider)
      .whenData(
        (members) => members.where((member) {
          if (member.role == StoreRole.owner) return false;
          if (inPusat &&
              outletFilter != null &&
              !member.branchIds.contains(outletFilter) &&
              member.homeStoreId != outletFilter) {
            return false;
          }
          return filter.matches(member);
        }).toList(),
      );
});
