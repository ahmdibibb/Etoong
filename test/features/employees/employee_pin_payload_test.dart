import 'dart:convert';

import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Proof implements PinRepository {
  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async {
    expect(pin, '246810');
    expect(purpose, 'reset_pin');
    return const PinCheckResult(ok: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final requests = <Request>[];
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.test',
      publishableKey: 'test-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return Response(
          '{}',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  test('daftar membaca detail karyawan dan menerima baris lama', () {
    final member = TeamMember.fromJson({
      'name': 'Budi',
      'position': 'Pekerja Lepas',
      'phone': '+628123456789',
      'employee_number': 'AB12',
      'contact_email': 'budi@example.com',
    });
    final legacy = TeamMember.fromJson({'name': 'Lama'});
    expect(member.employeeNumber, 'AB12');
    expect(member.position, 'Pekerja Lepas');
    expect(member.phone, '+628123456789');
    expect(member.contactEmail, 'budi@example.com');
    expect(legacy.employeeNumber, isNull);
  });

  test('ubah detail hanya mengirim parameter profil ke RPC', () async {
    requests.clear();
    final service = EmployeeService(pinRepository: _Proof());
    await service.updateProfile(
      storeId: 'a',
      employeeId: 'e',
      position: 'Pekerja Lepas',
      phone: '628123456789',
      employeeNumber: null,
      contactEmail: null,
    );
    expect(requests.single.url.path, '/rest/v1/rpc/update_employee_profile');
    expect(jsonDecode(requests.single.body), {
      'p_store_id': 'a',
      'p_employee_id': 'e',
      'p_position': 'Pekerja Lepas',
      'p_phone': '628123456789',
      'p_employee_number': null,
      'p_contact_email': null,
    });
  });

  test(
    'penugasan lintas cabang mengirim daftar akhir tanpa mengganti peran',
    () async {
      requests.clear();
      final service = EmployeeService(pinRepository: _Proof());
      await service.updateAccess(
        storeId: 'asal',
        employeeId: 'pegawai',
        role: null,
        branchIds: ['asal', 'lama', 'baru'],
      );
      expect(requests.single.url.path, '/rest/v1/rpc/update_employee_access');
      expect(jsonDecode(requests.single.body), {
        'p_store_id': 'asal',
        'p_employee_id': 'pegawai',
        'p_role': null,
        'p_branch_ids': ['asal', 'lama', 'baru'],
      });
    },
  );

  for (final pin in <String?>[null, '864209']) {
    test('tambah dan tautkan mengirim PIN pilihan saja ($pin)', () async {
      requests.clear();
      final service = EmployeeService(pinRepository: _Proof());
      await service.createEmployee(
        storeId: 'a',
        employeeId: 'e',
        fullName: 'Budi',
        role: 'staff',
        initialPin: pin,
        actorPin: '246810',
        branchIds: [],
        position: pin == null ? null : 'Pekerja Lepas',
        phone: pin == null ? null : '+628123456789',
        employeeNumber: pin == null ? null : 'AB12',
        contactEmail: pin == null ? null : 'budi@example.com',
      );
      await service.linkEmployee(
        storeId: 'a',
        employeeId: 'e',
        initialPin: pin,
        actorPin: '246810',
      );
      expect(requests.map((r) => r.url.path), [
        '/functions/v1/create-employee',
        '/functions/v1/migrate-employee',
      ]);
      final create = jsonDecode(requests.first.body) as Map<String, dynamic>;
      final link = jsonDecode(requests.last.body) as Map<String, dynamic>;
      final profile = {
        'position': 'Pekerja Lepas',
        'phone': '+628123456789',
        'employee_number': 'AB12',
        'contact_email': 'budi@example.com',
      };
      for (final MapEntry(key: field, value: value) in profile.entries) {
        expect(create, containsPair(field, pin == null ? null : value));
        expect(link, isNot(contains(field)));
      }
      for (final request in requests) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (pin == null) {
          expect(body, isNot(contains('initial_pin')));
        } else {
          expect(body['initial_pin'], pin);
        }
      }
    });

    test('reset mengirim argumen PIN eksplisit ke kedua RPC ($pin)', () async {
      requests.clear();
      final service = EmployeeService(pinRepository: _Proof());
      for (final userId in [null, 'u']) {
        await service.resetPin(
          employeeId: 'e',
          userId: userId,
          newPin: pin,
          actorPin: '246810',
        );
      }
      expect(requests.map((r) => r.url.path), [
        '/rest/v1/rpc/set_employee_pin',
        '/rest/v1/rpc/reset_user_pin',
      ]);
      expect(jsonDecode(requests.first.body), {
        'p_employee_id': 'e',
        'p_pin': pin,
      });
      expect(jsonDecode(requests.last.body), {
        'p_user_id': 'u',
        'p_new_pin': pin,
      });
    });
  }

  test('tambah Kasir multi-cabang memanggil create-employee lalu update_employee_access', () async {
    requests.clear();
    final service = EmployeeService(pinRepository: _Proof());
    await service.createEmployee(
      storeId: 'a',
      employeeId: 'e',
      fullName: 'Sari',
      role: 'cashier',
      initialPin: null,
      actorPin: '246810',
      branchIds: const ['a', 'b'],
    );
    expect(requests.map((r) => r.url.path), [
      '/functions/v1/create-employee',
      '/rest/v1/rpc/update_employee_access',
    ]);
    expect(jsonDecode(requests.last.body), {
      'p_employee_id': 'e',
      'p_store_id': 'a',
      'p_role': 'cashier',
      'p_branch_ids': ['a', 'b'],
    });
  });

  test('gagal pada langkah kedua memberi EmployeeBranchAccessException yang jelas', () async {
    final failClient = SupabaseClient(
      'https://example.test',
      'test-key',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/functions/v1/create-employee')) {
          return Response(
            '{"employee_id":"e"}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return Response(
          '{"code":"42501","message":"Akses ditolak"}',
          403,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(failClient.dispose);
    final service = EmployeeService(pinRepository: _Proof(), client: failClient);
    await expectLater(
      () => service.createEmployee(
        storeId: 'a',
        employeeId: 'e',
        fullName: 'Sari',
        role: 'cashier',
        initialPin: null,
        actorPin: '246810',
        branchIds: const ['a', 'b'],
      ),
      throwsA(
        isA<EmployeeBranchAccessException>().having(
          (e) => e.message,
          'message',
          contains('Karyawan dibuat di cabang ini'),
        ),
      ),
    );
  });

  test('simpan ulang setelah EmployeeBranchAccessException memakai employee_id yang sama tanpa karyawan ganda', () async {
    var createCalls = 0;
    var accessCalls = 0;
    final sentEmployeeIds = <String>[];
    final retryClient = SupabaseClient(
      'https://example.test',
      'test-key',
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/functions/v1/create-employee')) {
          createCalls++;
          sentEmployeeIds.add(body['employee_id'] as String);
          // Percobaan kedua idempoten: create-employee mengembalikan already_exists.
          final payload = createCalls == 1
              ? '{"employee":{"employee_id":"e-retry"}}'
              : '{"employee":{"employee_id":"e-retry","already_exists":true}}';
          return Response(
            payload,
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (request.url.path.endsWith('/rest/v1/rpc/update_employee_access')) {
          accessCalls++;
          if (accessCalls == 1) {
            return Response(
              '{"code":"53000","message":"network"}',
              500,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          return Response(
            '{"employee_id":"e-retry","role":"cashier","branch_ids":["a","b"]}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return Response('{}', 200, request: request);
      }),
    );
    addTearDown(retryClient.dispose);
    final service = EmployeeService(pinRepository: _Proof(), client: retryClient);

    await expectLater(
      () => service.createEmployee(
        storeId: 'a',
        employeeId: 'e-retry',
        fullName: 'Sari',
        role: 'cashier',
        initialPin: null,
        actorPin: '246810',
        branchIds: const ['a', 'b'],
      ),
      throwsA(isA<EmployeeBranchAccessException>()),
    );
    await service.createEmployee(
      storeId: 'a',
      employeeId: 'e-retry',
      fullName: 'Sari',
      role: 'cashier',
      initialPin: null,
      actorPin: '246810',
      branchIds: const ['a', 'b'],
    );

    expect(createCalls, 2);
    expect(accessCalls, 2);
    expect(sentEmployeeIds, ['e-retry', 'e-retry']);
  });
}
