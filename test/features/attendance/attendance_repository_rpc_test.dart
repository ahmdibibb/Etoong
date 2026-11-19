import 'dart:convert';

import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'daftar absensi memakai RPC dan tetap memuat karyawan belum tertaut',
    () async {
      late Request request;
      final http = MockClient((incoming) async {
        request = incoming;
        return Response(
          jsonEncode([
            {
              'employee_id': '30000000-0000-0000-0000-000000000001',
              'name': 'Budi',
              'is_active': true,
              'has_account': false,
              'pin_locked_until': null,
              'created_at': '2026-11-19T00:00:00Z',
              'store_id': '10000000-0000-0000-0000-000000000001',
              'organization_id': '20000000-0000-0000-0000-000000000001',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
          request: incoming,
        );
      });
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: http,
      );
      final repository = AttendanceRepository(client: client);

      final employees = await repository.getActiveEmployees();

      expect(request.url.path, '/rest/v1/rpc/list_employees_for_attendance');
      expect(request.body.isEmpty ? null : jsonDecode(request.body), isNull);
      expect(employees, hasLength(1));
      expect(employees.single.id, '30000000-0000-0000-0000-000000000001');
      expect(employees.single.name, 'Budi');
    },
  );

  test(
    'wajib ganti PIN tetap menghasilkan clock-in sukses dengan pengingat',
    () async {
      final http = MockClient((incoming) async {
        return Response(
          jsonEncode({
            'ok': true,
            'must_change_pin': true,
            'id': '40000000-0000-0000-0000-000000000001',
            'employee_id': '30000000-0000-0000-0000-000000000001',
            'store_id': '10000000-0000-0000-0000-000000000001',
            'date': '2026-11-19',
            'clock_in': '2026-11-19T08:00:00Z',
            'clock_out': null,
            'created_at': '2026-11-19T08:00:00Z',
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: incoming,
        );
      });
      final repository = AttendanceRepository(
        client: SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          httpClient: http,
        ),
      );

      final result = await repository.clockIn(
        '30000000-0000-0000-0000-000000000001',
        '123456',
      );

      expect(result.ok, isTrue);
      expect(result.mustChangePin, isTrue);
      expect(result.message, 'Absensi berhasil. Ganti PIN awal setelah ini.');
    },
  );
}
