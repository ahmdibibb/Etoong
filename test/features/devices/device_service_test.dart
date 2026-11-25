import 'dart:convert';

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
  for (final (scenario, signer, success) in [
    ('kata sandi salah', '', false),
    ('bukan Pemilik cabang', 'orang-lain', false),
    ('batal sebelum pindah sesi', 'pemilik', false),
    ('Pemilik cabang', 'pemilik', true),
  ]) {
    test('K5-email: $scenario', () async {
      Response json(Request request, Object data, [int status = 200]) =>
          Response(
            jsonEncode(data),
            status,
            headers: {'content-type': 'application/json'},
            request: request,
          );
      Map<String, Object> session(String id) => {
        'access_token': 'access-$id',
        'refresh_token': 'refresh-$id',
        'expires_in': 3600,
        'token_type': 'bearer',
        'user': {
          'id': id,
          'aud': 'authenticated',
          'created_at': '2026-11-25T00:00:00Z',
          'email_confirmed_at': '2026-11-25T00:00:00Z',
        },
      };
      final mainRequests = <Request>[];
      final main = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          mainRequests.add(request);
          expect(request.url.path, '/auth/v1/token');
          final refresh = jsonDecode(request.body)['refresh_token'];
          return json(
            request,
            session(refresh == 'refresh-pemilik' ? 'pemilik' : 'kasir'),
          );
        }),
      );
      addTearDown(main.dispose);
      await main.auth.setSession('refresh-kasir');
      final isolated = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(main.auth.currentUser?.id, 'kasir');
          return switch (request.url.path) {
            '/auth/v1/token' =>
              signer.isEmpty
                  ? json(request, {'message': 'Invalid credentials'}, 400)
                  : json(request, session(signer)),
            '/rest/v1/stores' => json(request, [
              {'owner_id': 'pemilik'},
            ]),
            '/rest/v1/rpc/switch_active_branch' => json(request, {
              'id': 'cabang',
              'name': 'Cabang',
            }),
            _ => throw StateError('Akses tak terduga: ${request.url.path}'),
          };
        }),
      );
      final login =
          DeviceService(
            client: main,
            createIsolatedClient: () => isolated,
          ).loginBranchOwner(
            storeId: 'cabang',
            email: 'uji@example.com',
            password: 'sandi-uji',
            isStillActive: () => scenario != 'batal sebelum pindah sesi',
          );
      if (success) {
        expect(await login, 'pemilik');
      } else {
        await expectLater(login, throwsA(isA<AuthException>()));
      }
      expect(main.auth.currentUser?.id, success ? 'pemilik' : 'kasir');
      expect(mainRequests, hasLength(success ? 2 : 1));
    });
  }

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
