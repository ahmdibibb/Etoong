import 'dart:convert';

import 'package:etoong/features/devices/services/device_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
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
}
