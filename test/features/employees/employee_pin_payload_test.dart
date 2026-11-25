import 'dart:convert';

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
}
