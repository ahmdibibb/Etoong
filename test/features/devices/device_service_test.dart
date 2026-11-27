import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryStorage implements DeviceStorage {
  String? token;
  String? deviceId;

  @override
  Future<void> saveToken(String value, {String? deviceId}) async {
    token = value;
    this.deviceId = deviceId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'kode dinormalkan dan hanya hash dikirim; token disimpan sesudah 200',
    () async {
      final storage = _MemoryStorage();
      late Map<String, dynamic> payload;
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/functions/v1/device-pair');
          expect(storage.token, isNull);
          payload = jsonDecode(request.body) as Map<String, dynamic>;
          return Response(
            '{"device_id":"device-1","name":"Perangkat 1","store_id":"store-2"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      await DeviceService(
        client: client,
        storage: storage,
      ).pairDevice(' aBc - d e f ');
      expect(storage.deviceId, 'device-1');
      expect(payload, {
        'code': 'ABCDEF',
        'device_token_hash': hashToken(storage.token!),
      });
    },
  );

  for (final (status, message) in [
    (400, 'Kode pasang tidak valid atau sudah tidak berlaku.'),
    (429, 'Terlalu banyak percobaan. Coba lagi dalam 2 menit.'),
    (500, 'Perangkat belum bisa dipasang. Coba lagi.'),
    (0, 'Tidak ada koneksi. Periksa jaringan lalu coba lagi.'),
  ]) {
    test('kode pasang gagal ($status) tanpa menyimpan token', () async {
      final storage = _MemoryStorage();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((_) async {
          if (status == 0) throw const SocketException('offline');
          return Response(
            '{"error":"detail server","retry_after":61}',
            status,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      await expectLater(
        DeviceService(client: client, storage: storage).pairDevice('ABCDEF'),
        throwsA(
          isA<DeviceApiException>().having(
            (error) => error.message,
            'pesan',
            message,
          ),
        ),
      );
      expect(storage.token, isNull);
      expect(storage.deviceId, isNull);
    });
  }

  test(
    'device-login fails if concurrent refresh leaves the old employee active',
    () async {
      final switching = Completer<void>();
      final finishSwitch = Completer<void>();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/functions/v1/device-login') {
            return Response(
              '{"refresh_token":"new-employee"}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final token = (jsonDecode(request.body) as Map)['refresh_token'];
          if (token == 'new-employee') {
            switching.complete();
            await finishSwitch.future;
          }
          return Response(
            jsonEncode({
              'access_token': 'access-$token',
              'refresh_token': 'refresh-$token',
              'expires_in': 3600,
              'token_type': 'bearer',
              'user': {
                'id': token == 'new-employee' ? 'sari' : 'nina',
                'aud': 'authenticated',
                'created_at': '',
              },
            }),
            200,
          );
        }),
      );
      addTearDown(client.dispose);
      await client.auth.setSession('nina');
      final login = DeviceService(
        client: client,
      ).login(token: 'device-token', employeeId: 'sari', pin: '123456');
      await switching.future;
      await client.auth.setSession('nina-refreshed');
      finishSwitch.complete();
      await expectLater(login, throwsA(isA<AuthException>()));
      expect(client.auth.currentUser?.id, 'nina');
    },
  );

  test(
    'device login installs the server session with its refresh token',
    () async {
      final requests = <Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          requests.add(request);
          final payload = switch (request.url.path) {
            '/functions/v1/device-login' => {
              'access_token': 'server-access',
              'refresh_token': 'server-refresh',
              'expires_at': 1766000000,
              'store_id': 'store',
              'must_change_pin': true,
            },
            '/auth/v1/token' => {
              'access_token': 'refreshed-access',
              'refresh_token': 'rotated-refresh',
              'expires_in': 3600,
              'token_type': 'bearer',
              'user': {
                'id': 'employee',
                'aud': 'authenticated',
                'created_at': '',
              },
            },
            _ => throw StateError('Unexpected request: ${request.url.path}'),
          };
          return Response(
            jsonEncode(payload),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);

      await DeviceService(
        client: client,
      ).login(token: 'device-token', employeeId: 'employee', pin: '123456');

      expect(requests.map((request) => request.url.path), [
        '/functions/v1/device-login',
        '/auth/v1/token',
      ]);
      expect(requests.last.url.queryParameters['grant_type'], 'refresh_token');
      expect(jsonDecode(requests.last.body), {
        'refresh_token': 'server-refresh',
      });
      expect(client.auth.currentSession?.refreshToken, 'rotated-refresh');
    },
  );

  test(
    'registrasi tanpa nama dan kata sandi memakai nama dari server',
    () async {
      final bodies = <Map<String, dynamic>>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/register_device');
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return Response(
            jsonEncode({
              'device_id': 'device-1',
              'name': 'Perangkat 1 · Usaha Uji',
            }),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final storage = _MemoryStorage();
      final service = DeviceService(client: client, storage: storage);

      final device = await service.registerDevice();

      expect(bodies.single['p_name'], isNull);
      expect(bodies.single['p_token_hash'], hasLength(64));
      expect(device.name, 'Perangkat 1 · Usaha Uji');
      expect(storage.token, isNotNull);
      expect(storage.deviceId, 'device-1');
    },
  );
}
