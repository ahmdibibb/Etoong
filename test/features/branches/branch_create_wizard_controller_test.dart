import 'dart:async';

import 'package:etoong/features/branches/controllers/branch_create_wizard_controller.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/models/branch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _active = Branch(
  id: 'active',
  organizationId: 'org',
  organizationName: 'Usaha',
  name: 'Outlet Utama',
  businessTypeCode: 'fnb_cafe',
  inventoryEnabled: true,
  isActive: true,
  role: 'owner',
  isCurrent: true,
  canManage: true,
);

TeamMember _member(
  String id, {
  String? home = 'home',
  List<String> branches = const ['active', 'home', 'old'],
}) => TeamMember(
  employeeId: id,
  userId: 'user-$id',
  name: id,
  role: 'cashier',
  branchNames: const [],
  branchIds: branches,
  isActive: true,
  status: 'active',
  isInternal: true,
  hasAccount: true,
  homeStoreId: home,
);

class _Server {
  final calls = <String>[];
  final assignments =
      <({String storeId, String? role, List<String> branchIds})>[];
  List<TeamMember> members = [_member('A'), _member('B', home: '')];
  List<Branch> branches = [_active];
  Object? createError;
  Object? readError;
  Object? copyError;
  String? employeeError;
  Object assignmentFailure = StateError('assignment failed');
  Completer<String>? createGate;

  BranchCreateWizardController controller() {
    final wizard = BranchCreateWizardController(
      activeBranch: _active,
      initialBranches: branches,
      inventoryEnabled: true,
      taxEnabled: true,
      taxRate: 11,
      createBranch: (_) async {
        calls.add('create');
        if (createError case final error?) throw error;
        return createGate == null ? 'new' : await createGate!.future;
      },
      loadBranches: () async {
        calls.add('branches');
        if (readError case final error?) throw error;
        return branches;
      },
      copyCatalog: (from, to) async {
        calls.add('copy $from $to');
        if (copyError case final error?) throw error;
        return (copied: 3, alreadyCopied: false);
      },
      loadTeam: (_) async => members,
      updateAccess:
          ({
            required storeId,
            required employeeId,
            required role,
            required branchIds,
          }) async {
            calls.add('assign $employeeId');
            assignments.add((
              storeId: storeId,
              role: role,
              branchIds: branchIds,
            ));
            if (employeeId == employeeError) {
              throw assignmentFailure;
            }
          },
    );
    addTearDown(wizard.dispose);
    wizard.name = 'Outlet Baru';
    return wizard;
  }
}

void main() {
  test('tarif bawaan menghilangkan .0 dan mempertahankan desimal', () {
    final wizard = _Server().controller();
    expect(wizard.taxRateText, '11');
    wizard.inheritSettings(inventory: true, tax: true, rate: 7.5);
    expect(wizard.taxRateText, '7.5');
  });

  test('42501 penugasan berbeda dari 42501 salin katalog', () async {
    const denied = PostgrestException(message: 'Denied', code: '42501');
    final server = _Server()
      ..copyError = denied
      ..employeeError = 'A'
      ..assignmentFailure = denied;
    final wizard = server.controller();
    wizard.selectEmployee(server.members.first, true);
    await wizard.submit();
    expect(wizard.catalog.message, 'Hanya Pemilik yang bisa melakukan ini.');
    expect(
      wizard.employeeSteps['A']?.message,
      'Penugasan ditolak. Periksa izin Anda.',
    );
  });

  test(
    'langkah berjalan berurutan dan mengirim daftar akses akhir dari cabang asal',
    () async {
      final server = _Server();
      final wizard = server.controller();
      for (final member in server.members) {
        wizard.selectEmployee(member, true);
      }
      await wizard.submit();
      expect(server.calls, [
        'create',
        'copy active new',
        'assign A',
        'assign B',
      ]);
      expect(wizard.branchId, 'new');
      expect(wizard.catalogResult?.copied, 3);
      expect(server.assignments.first.storeId, 'home');
      expect(server.assignments.first.role, isNull);
      expect(
        server.assignments.first.branchIds,
        unorderedEquals(['active', 'home', 'old', 'new']),
      );
      expect(server.assignments.last.storeId, 'active');
    },
  );

  test(
    'gagal katalog dan satu karyawan menyisakan outlet dan hasil yang berhasil',
    () async {
      final server = _Server()
        ..copyError = StateError('copy failed')
        ..employeeError = 'B';
      final wizard = server.controller();
      for (final member in server.members) {
        wizard.selectEmployee(member, true);
      }
      await wizard.submit();
      expect(wizard.branchId, 'new');
      expect(wizard.catalog.status, BranchWizardStatus.failed);
      expect(wizard.employeeSteps['A']?.status, BranchWizardStatus.succeeded);
      expect(wizard.employeeSteps['B']?.status, BranchWizardStatus.failed);

      server.calls.clear();
      server.copyError = null;
      await wizard.retryCatalog();
      expect(server.calls, ['copy active new']);
      expect(wizard.catalog.status, BranchWizardStatus.succeeded);
      expect(wizard.employeeSteps['B']?.status, BranchWizardStatus.failed);

      server.calls.clear();
      server.employeeError = null;
      server.members = [
        _member('B', home: '', branches: ['active', 'extra']),
      ];
      await wizard.retryEmployee('B');
      expect(server.calls, ['assign B']);
      expect(wizard.employeeSteps['B']?.status, BranchWizardStatus.succeeded);
      expect(
        server.assignments.last.branchIds,
        unorderedEquals(['active', 'extra', 'new']),
      );
    },
  );

  test(
    'cabang lama bernama sama tidak ditawarkan, cabang baru dari respons hilang ditawarkan',
    () async {
      final server = _Server()
        ..branches = [_active, _other('old', 'Outlet Baru')]
        ..createError = TimeoutException('timeout');
      final wizard = server.controller();
      server.branches = [...server.branches, _other('new', ' outlet baru ')];
      await wizard.submit();
      expect(server.calls, ['create', 'branches']);
      expect(wizard.existingBranches.map((branch) => branch.id), ['new']);
      await wizard.retryCreate();
      expect(server.calls, ['create', 'branches']);
      await wizard.useExistingBranch('new');
      expect(server.calls, ['create', 'branches', 'copy active new']);
      expect(wizard.branchId, 'new');
    },
  );

  test('daftar yang belum bisa diperiksa mencegah kirim ulang', () async {
    final server = _Server()
      ..createError = TimeoutException('timeout')
      ..readError = StateError('offline');
    final wizard = server.controller();
    await wizard.submit();
    await wizard.retryCreate();
    expect(server.calls, ['create', 'branches', 'branches']);
    expect(wizard.recoveryError, isNotNull);

    server.readError = null;
    server.createError = null;
    await wizard.retryCreate();
    expect(server.calls, [
      'create',
      'branches',
      'branches',
      'branches',
      'create',
      'copy active new',
    ]);
    expect(wizard.branchId, 'new');
  });

  test(
    'submit bersamaan atau setelah sukses tidak mengirim dua kali',
    () async {
      final server = _Server()..createGate = Completer<String>();
      final wizard = server.controller();
      final first = wizard.submit();
      await wizard.submit();
      expect(wizard.create.status, BranchWizardStatus.running);
      expect(server.calls, ['create']);
      server.createGate!.complete('new');
      await first;
      await wizard.submit();
      expect(server.calls, ['create', 'copy active new']);
    },
  );
}

Branch _other(String id, String name) => Branch(
  id: id,
  organizationId: 'org',
  organizationName: 'Usaha',
  name: name,
  inventoryEnabled: true,
  isActive: true,
  role: 'owner',
  isCurrent: false,
  canManage: true,
);
