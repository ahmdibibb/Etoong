import 'dart:convert';
import 'dart:io';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MemoryStorage implements DeviceStorage {
  _MemoryStorage({this.token = 'token-outlet', this.deviceId = 'dev-1'});

  String? token;
  String? deviceId;
  int clearCalls = 0;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<String?> readDeviceId() async => deviceId;

  @override
  Future<void> clearToken() async {
    clearCalls += 1;
    token = null;
    deviceId = null;
  }

  @override
  Future<String?> readLastEmployee() async => null;

  @override
  Future<void> saveLastEmployee(String? id, {String? name}) async {}

  @override
  Future<List<String>?> readBranchLabel() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthNotifier extends AuthNotifier {
  final List<(String email, String password)> signIns = [];

  @override
  Future<bool> signIn(String email, String password) async {
    signIns.add((email, password));
    return true;
  }
}

class _StubDeviceService implements DeviceService {
  _StubDeviceService(this.handler);

  final Future<OwnerUnlinkResult> Function(
    String email,
    String password,
    String? expectedStoreId,
  )
  handler;
  final List<(String email, String password, String? storeId)> calls = [];

  @override
  Future<OwnerUnlinkResult> unlinkDeviceAsOwner({
    required String email,
    required String password,
    String? expectedStoreId,
  }) {
    calls.add((email, password, expectedStoreId));
    return handler(email, password, expectedStoreId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _jwtFor(String userId) {
  String encode(Map<String, Object?> data) => base64Url
      .encode(utf8.encode(jsonEncode(data)))
      .replaceAll('=', '');
  final header = encode({'alg': 'HS256', 'typ': 'JWT'});
  final payload = encode({
    'sub': userId,
    'exp': 4102444800,
    'iat': 1700000000,
    'role': 'authenticated',
  });
  return '$header.$payload.sig';
}

SupabaseClient _mockAuthClient({
  required String userId,
  required String email,
  bool wrongPassword = false,
  String branchRole = 'owner',
  String branchId = 'store-1',
  bool currentRoleIsOwner = true,
  int revokeStatus = 200,
  bool offlineOnSignIn = false,
  List<String>? rpcLog,
  Map<String, dynamic>? revokeParams,
  List<String>? logoutScopes,
  int logoutStatus = 204,
  bool otherActiveBranch = false,
}) {
  return SupabaseClient(
    'https://example.supabase.co',
    'anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (path == '/auth/v1/logout') {
        logoutScopes?.add(request.url.queryParameters['scope'] ?? '');
        return Response(
          logoutStatus == 204 ? '' : '{"message":"Logout gagal"}',
          logoutStatus,
        );
      }
      if (path == '/auth/v1/token') {
        if (offlineOnSignIn) throw const SocketException('offline');
        if (wrongPassword) {
          return Response(
            '{"error":"invalid_grant","error_description":"Invalid login credentials"}',
            400,
            headers: {'content-type': 'application/json'},
          );
        }
        return Response(
          jsonEncode({
            'access_token': _jwtFor(userId),
            'token_type': 'bearer',
            'expires_in': 3600,
            'refresh_token': 'refresh-1',
            'user': {
              'id': userId,
              'email': email,
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (path == '/rest/v1/rpc/list_authorized_branches') {
        rpcLog?.add('list_authorized_branches');
        return Response(
          jsonEncode([
            if (otherActiveBranch)
              {'id': 'store-2', 'role': 'owner', 'is_current': true},
            {'id': branchId, 'name': 'Cabang Utama', 'role': branchRole},
          ]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      if (path == '/rest/v1/rpc/switch_active_branch') {
        rpcLog?.add('switch_active_branch');
        return Response('{"message":"Cabang tidak boleh diganti"}', 400);
      }
      if (path == '/rest/v1/rpc/current_store_role') {
        rpcLog?.add('current_store_role');
        return Response(
          jsonEncode(currentRoleIsOwner ? 'owner' : 'cashier'),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      if (path == '/rest/v1/rpc/revoke_device') {
        rpcLog?.add('revoke_device');
        if (request.body.isNotEmpty) {
          revokeParams?.addAll(
            Map<String, dynamic>.from(jsonDecode(request.body) as Map),
          );
        }
        if (revokeStatus != 200) {
          return Response(
            '{"code":"42501","message":"Gagal cabut"}',
            revokeStatus,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return Response(
          '{"revoked":true,"sessions_deleted":true}',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      return Response(
        '{}',
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('DeviceService.unlinkDeviceAsOwner (C1)', () {
    test('kata sandi salah membiarkan token lokal utuh', () async {
      final storage = _MemoryStorage();
      final rpcLog = <String>[];
      final mainClient = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(mainClient.dispose);
      final service = DeviceService(
        client: mainClient,
        storage: storage,
        createIsolatedClient: () => _mockAuthClient(
          userId: 'owner-1',
          email: 'owner@etoong.test',
          wrongPassword: true,
          rpcLog: rpcLog,
        ),
      );

      await expectLater(
        service.unlinkDeviceAsOwner(
          email: 'owner@etoong.test',
          password: 'salah',
          expectedStoreId: 'store-1',
        ),
        throwsA(
          isA<DeviceOwnerUnlinkException>().having(
            (e) => e.message,
            'message',
            'Email atau kata sandi salah.',
          ),
        ),
      );
      expect(storage.token, 'token-outlet');
      expect(storage.clearCalls, 0);
      expect(rpcLog, isEmpty);
    });

    test('akun bukan Pemilik ditolak seragam tanpa revoke maupun hapus token', () async {
      for (final nonOwnerRole in [StoreRole.manager, StoreRole.cashier]) {
        final storage = _MemoryStorage();
        final rpcLog = <String>[];
        final mainClient = SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
        addTearDown(mainClient.dispose);
        final service = DeviceService(
          client: mainClient,
          storage: storage,
          createIsolatedClient: () => _mockAuthClient(
            userId: 'staff-1',
            email: 'staff@etoong.test',
            branchRole: nonOwnerRole,
            rpcLog: rpcLog,
          ),
        );

        await expectLater(
          service.unlinkDeviceAsOwner(
            email: 'staff@etoong.test',
            password: 'benar',
            expectedStoreId: 'store-1',
          ),
          throwsA(
            isA<DeviceOwnerUnlinkException>().having(
              (e) => e.message,
              'message',
              'Hanya Pemilik yang dapat melepas perangkat.',
            ),
          ),
        );
        expect(storage.token, 'token-outlet');
        expect(storage.clearCalls, 0);
        expect(rpcLog, ['list_authorized_branches']);
      }
    });

    test('revoke_device gagal membiarkan token lokal utuh', () async {
      final storage = _MemoryStorage();
      final rpcLog = <String>[];
      final logoutScopes = <String>[];
      final mainClient = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(mainClient.dispose);
      final service = DeviceService(
        client: mainClient,
        storage: storage,
        createIsolatedClient: () => _mockAuthClient(
          userId: 'owner-1',
          email: 'owner@etoong.test',
          revokeStatus: 500,
          rpcLog: rpcLog,
          logoutScopes: logoutScopes,
          logoutStatus: 500,
        ),
      );

      await expectLater(
        service.unlinkDeviceAsOwner(
          email: 'owner@etoong.test',
          password: 'benar',
          expectedStoreId: 'store-1',
        ),
        throwsA(isA<DeviceOwnerUnlinkException>()),
      );
      expect(storage.token, 'token-outlet');
      expect(storage.clearCalls, 0);
      expect(rpcLog, ['list_authorized_branches', 'revoke_device']);
      expect(logoutScopes, ['local']);
    });

    test('Pemilik mencabut perangkat cabang lain dan menutup sesi terisolasi', () async {
      final storage = _MemoryStorage(token: 'token-outlet', deviceId: 'dev-99');
      final rpcLog = <String>[];
      final revokeParams = <String, dynamic>{};
      final logoutScopes = <String>[];
      final mainClient = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(mainClient.dispose);
      final service = DeviceService(
        client: mainClient,
        storage: storage,
        createIsolatedClient: () => _mockAuthClient(
          userId: 'owner-1',
          email: 'owner@etoong.test',
          rpcLog: rpcLog,
          revokeParams: revokeParams,
          otherActiveBranch: true,
          logoutScopes: logoutScopes,
        ),
      );

      final result = await service.unlinkDeviceAsOwner(
        email: '  owner@etoong.test  ',
        password: 'benar',
        expectedStoreId: 'store-1',
      );
      expect(result, OwnerUnlinkResult.revoked);
      expect(rpcLog, ['list_authorized_branches', 'revoke_device']);
      expect(logoutScopes, ['local']);
      expect(revokeParams, {'p_device_id': 'dev-99'});
      expect(storage.token, isNull);
      expect(storage.clearCalls, 1);
    });

    test('format token lama tanpa deviceId tetap diverifikasi Pemilik dan hapus token lokal', () async {
      final storage = _MemoryStorage(token: 'legacy-token', deviceId: null);
      final rpcLog = <String>[];
      final mainClient = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(mainClient.dispose);
      final service = DeviceService(
        client: mainClient,
        storage: storage,
        createIsolatedClient: () => _mockAuthClient(
          userId: 'owner-1',
          email: 'owner@etoong.test',
          rpcLog: rpcLog,
        ),
      );

      final result = await service.unlinkDeviceAsOwner(
        email: 'owner@etoong.test',
        password: 'benar',
      );
      expect(result, OwnerUnlinkResult.revokedLocallyOnly);
      expect(rpcLog, ['current_store_role']);
      expect(storage.token, isNull);
      expect(storage.clearCalls, 1);
    });
  });

  group('DeviceService.verifyCurrentPassword', () {
    for (final isolatedUser in ['owner-1', 'owner-2']) {
      test('menutup sesi terisolasi jika login menghasilkan $isolatedUser', () async {
        final mainClient = _mockAuthClient(
          userId: 'owner-1',
          email: 'owner@etoong.test',
        );
        addTearDown(mainClient.dispose);
        await mainClient.auth.signInWithPassword(
          email: 'owner@etoong.test',
          password: 'benar',
        );
        final logoutScopes = <String>[];
        final service = DeviceService(
          client: mainClient,
          createIsolatedClient: () => _mockAuthClient(
            userId: isolatedUser,
            email: 'owner@etoong.test',
            logoutScopes: logoutScopes,
            logoutStatus: 500,
          ),
        );
        if (isolatedUser == 'owner-1') {
          await service.verifyCurrentPassword('benar');
        } else {
          await expectLater(
            service.verifyCurrentPassword('benar'),
            throwsA(isA<AuthException>().having(
              (error) => error.message, 'message', 'Sesi pengguna berubah.',
            )),
          );
        }
        expect(logoutScopes, ['local']);
        expect(mainClient.auth.currentUser?.id, 'owner-1');
      });
    }
  });

  group('UI Lepaskan perangkat ini (Pemilik) di /device-login & layar kunci (C1)', () {
    Future<(_MemoryStorage, _FakeAuthNotifier)> pumpLogin(
      WidgetTester tester, {
      required _StubDeviceService service,
      List<DeviceEmployee> roster = const [
        DeviceEmployee(employeeId: 'kasir-1', name: 'Sari', locked: false),
      ],
      _MemoryStorage? storage,
    }) async {
      final memStorage = storage ?? _MemoryStorage();
      final auth = _FakeAuthNotifier();
      final router = GoRouter(
        initialLocation: '/device-login',
        routes: [
          GoRoute(
            path: '/device-login',
            builder: (_, _) => const DeviceLoginScreen(),
          ),
          GoRoute(
            path: '/business',
            builder: (_, _) => const Scaffold(body: Text('at /business')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineProvider.overrideWithValue(false),
            deviceStorageProvider.overrideWithValue(memStorage),
            deviceTokenProvider.overrideWith((_) async => memStorage.token),
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: 'store-1', employees: roster),
            ),
            deviceServiceProvider.overrideWithValue(service),
            authNotifierProvider.overrideWith(() => auth),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      return (memStorage, auth);
    }

    testWidgets('validasi form menolak email invalid/kata sandi kosong dan tidak menghapus token', (tester) async {
      final service = _StubDeviceService((_, _, _) async => OwnerUnlinkResult.revoked);
      final (storage, auth) = await pumpLogin(tester, service: service);

      await tester.tap(find.text('Lepaskan perangkat ini (Pemilik)'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Email Pemilik'), 'bukan-email');
      await tester.tap(find.widgetWithText(FilledButton, 'Lepas perangkat'));
      await tester.pumpAndSettle();

      expect(find.text('Masukkan email Pemilik yang valid.'), findsOneWidget);
      expect(service.calls, isEmpty);
      expect(auth.signIns, isEmpty);
      expect(storage.token, 'token-outlet');
    });

    testWidgets('gagal sandi/bukan Pemilik menjaga token tetap dan menampilkan pesan aman', (tester) async {
      final service = _StubDeviceService(
        (_, _, _) async => throw const DeviceOwnerUnlinkException(
          'Hanya Pemilik yang dapat melepas perangkat.',
        ),
      );
      final (storage, auth) = await pumpLogin(tester, service: service);

      await tester.tap(find.text('Lepaskan perangkat ini (Pemilik)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Pemilik'),
        'kasir@etoong.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata sandi'),
        'sandi123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Lepas perangkat'));
      await tester.pumpAndSettle();

      expect(
        find.text('Hanya Pemilik yang dapat melepas perangkat.'),
        findsOneWidget,
      );
      expect(service.calls.length, 1);
      expect(auth.signIns, isEmpty);
      expect(storage.token, 'token-outlet');
    });

    testWidgets('Pemilik sukses mencabut, masuk sesi utama, dan menuju /business', (tester) async {
      late _MemoryStorage storage;
      final service = _StubDeviceService((email, password, storeId) async {
        expect(email, 'owner@etoong.test');
        expect(password, 'rahasia-pemilik');
        expect(storeId, 'store-1');
        await storage.clearToken();
        return OwnerUnlinkResult.revoked;
      });
      final res = await pumpLogin(tester, service: service);
      storage = res.$1;
      final auth = res.$2;

      await tester.tap(find.text('Lepaskan perangkat ini (Pemilik)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Pemilik'),
        'owner@etoong.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata sandi'),
        'rahasia-pemilik',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Lepas perangkat'));
      await tester.pumpAndSettle();

      expect(storage.token, isNull);
      expect(auth.signIns, [('owner@etoong.test', 'rahasia-pemilik')]);
      expect(find.text('at /business'), findsOneWidget);
    });

    testWidgets('token lama tanpa deviceId memberi pesan cabut dari Pengaturan', (tester) async {
      late _MemoryStorage storage;
      final service = _StubDeviceService((email, password, storeId) async {
        await storage.clearToken();
        return OwnerUnlinkResult.revokedLocallyOnly;
      });
      final res = await pumpLogin(
        tester,
        service: service,
        storage: _MemoryStorage(token: 'legacy-tok', deviceId: null),
      );
      storage = res.$1;

      await tester.tap(find.text('Lepaskan perangkat ini (Pemilik)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Pemilik'),
        'owner@etoong.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Kata sandi'),
        'rahasia-pemilik',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Lepas perangkat'));
      await tester.pumpAndSettle();

      expect(find.text('at /business'), findsOneWidget);
      expect(
        find.text(
          'Cabut juga perangkat ini dari daftar di Pengaturan › Perangkat & kode pasang.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('layar kunci sesi berakhir milik non-roster (Pemilik K46) menampilkan tombol lepas; karyawan di roster tidak', (tester) async {
      Future<void> pumpLock({required String userId}) async {
        final storage = _MemoryStorage();
        final auth = _FakeAuthNotifier();
        final container = ProviderContainer.test(
          overrides: [
            isOfflineProvider.overrideWithValue(false),
            deviceStorageProvider.overrideWithValue(storage),
            deviceTokenProvider.overrideWith((_) async => storage.token),
            currentUserIdProvider.overrideWithValue(userId),
            profileProvider.overrideWith((_) async => null),
            deviceRosterProvider.overrideWith(
              (_) async => (
                storeId: 'store-1',
                employees: const [
                  DeviceEmployee(employeeId: 'kasir-1', name: 'Sari', locked: false),
                ],
              ),
            ),
            deviceServiceProvider.overrideWithValue(
              _StubDeviceService((_, _, _) async => OwnerUnlinkResult.revoked),
            ),
            authNotifierProvider.overrideWith(() => auth),
          ],
        );
        container.read(deviceSessionEndedProvider.notifier).lock();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: LockHost(
                enabled: false,
                child: Scaffold(body: Text('Konten')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpLock(userId: 'owner-1');
      expect(find.text('Lepaskan perangkat ini (Pemilik)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await pumpLock(userId: 'kasir-1');
      expect(find.text('Lepaskan perangkat ini (Pemilik)'), findsNothing);
    });
  });
}
