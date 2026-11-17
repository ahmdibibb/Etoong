import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthResponse, User;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/attendance/models/attendance_record.dart';
import 'package:etoong/features/attendance/models/clock_result.dart';
import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/providers/attendance_providers.dart';
import 'package:etoong/features/attendance/repositories/attendance_repository.dart';
import 'package:etoong/features/attendance/screens/attendance_screen.dart';
import 'package:etoong/features/attendance/widgets/employee_grid_item.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/screens/set_pin_screen.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/features/pin/widgets/pin_settings_sheets.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/screens/dashboard/widgets/transaction_detail_sheet.dart';
import 'package:etoong/services/auth_service.dart';

const _phonePortrait = Size(390, 844);
const _phoneLandscape = Size(844, 390);
const _tabletPortrait = Size(800, 1280);
const _tabletLandscape = Size(1280, 800);
const _sizes = [
  _phonePortrait,
  _phoneLandscape,
  _tabletPortrait,
  _tabletLandscape,
];
const _scales = [1.0, 1.5, 2.0];

class _FakePinRepository implements PinRepository {
  PinCheckResult verifyResult = const PinCheckResult(ok: true);
  PinCheckResult changeResult = const PinCheckResult(ok: true);
  int setCalls = 0;
  int recoverCalls = 0;
  String? lastPin;
  String? lastPurpose;

  @override
  Future<MyPinStatus> getStatus() async =>
      const MyPinStatus(hasPin: false, mustChange: false);

  @override
  Future<void> setPin(String pin) async {
    setCalls += 1;
    lastPin = pin;
  }

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async {
    lastPurpose = purpose;
    return verifyResult;
  }

  @override
  Future<PinCheckResult> changePin(String oldPin, String newPin) async {
    lastPin = newPin;
    return changeResult;
  }

  @override
  Future<void> recover(String newPin) async {
    recoverCalls += 1;
    lastPin = newPin;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthService implements AuthService {
  int signInCalls = 0;

  @override
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls += 1;
    return AuthResponse();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAttendanceRepository implements AttendanceRepository {
  ClockResult clockInResult = ClockResult(
    check: const PinCheckResult(ok: true),
    record: AttendanceRecord(
      id: 'rec-1',
      employeeId: 'emp-1',
      employeeName: 'Budi',
      clockIn: DateTime(2026, 11, 16, 8),
      createdAt: DateTime(2026, 11, 16, 8),
    ),
  );

  @override
  Future<List<Employee>> getActiveEmployees() async => [
    Employee(id: 'emp-1', name: 'Budi', isActive: true, createdAt: _createdAt),
  ];

  @override
  Future<List<Employee>> getAllEmployees() async => getActiveEmployees();

  @override
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async => null;

  @override
  Future<ClockResult> clockIn(String employeeId, String pin) async =>
      clockInResult;

  @override
  Future<ClockResult> clockOut(String employeeId, String pin) async =>
      clockInResult;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _createdAt = DateTime.utc(2026);

class _FakeAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: 'owner',
    permissions: {
      'attendance.clock',
      'attendance.manage',
      'attendance.view',
      'attendance.report',
    },
  );
}

List<Override> _authOverrides() => [
  authStateProvider.overrideWith((ref) => const Stream.empty()),
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue(null),
  profileProvider.overrideWith((ref) async => null),
  storeAccessProvider.overrideWith(_FakeAccess.new),
];

Future<void> _pump(
  WidgetTester tester,
  Widget widget,
  Size size, {
  double textScale = 1.0,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: widget),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void _noOverflow(WidgetTester tester, String where) {
  final errors = <Object>[];
  while (true) {
    final error = tester.takeException();
    if (error == null) break;
    errors.add(error);
  }
  expect(
    errors,
    isEmpty,
    reason: '$where overflow:\n${errors.join('\n---\n')}',
  );
}

Future<void> _tapDigits(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.text(digit).last);
    await tester.pump();
  }
  await tester.tap(find.byIcon(Icons.check_rounded).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'PIN pad tidak overflow di HP/tablet, portrait/landscape, skala 1-2',
    (tester) async {
      for (final size in _sizes) {
        for (final scale in _scales) {
          await _pump(
            tester,
            PinPad(onPinSubmitted: (_) {}),
            size,
            textScale: scale,
          );
          _noOverflow(tester, 'PinPad ${size.width}x${size.height} @$scale');
          expect(find.byType(PinPad), findsOneWidget);
        }
      }
    },
  );

  testWidgets('void memverifikasi PIN dengan purpose void_transaction', (
    tester,
  ) async {
    final pinRepository = _FakePinRepository();
    var verified = false;

    await _pump(
      tester,
      VoidPinPrompt(onVerified: () => verified = true),
      _phonePortrait,
      overrides: [pinRepositoryProvider.overrideWithValue(pinRepository)],
    );

    await _tapDigits(tester, '123456');

    expect(pinRepository.lastPurpose, 'void_transaction');
    expect(verified, isTrue);
  });

  testWidgets('layar Buat PIN menyimpan PIN 6 digit lalu pindah ke dashboard', (
    tester,
  ) async {
    final pinRepository = _FakePinRepository();
    final router = GoRouter(
      initialLocation: '/set-pin',
      routes: [
        GoRoute(path: '/set-pin', builder: (_, _) => const SetPinScreen()),
        GoRoute(
          path: '/dashboard',
          builder: (_, _) => const Scaffold(body: Text('dashboard')),
        ),
      ],
    );

    tester.view.physicalSize = _phonePortrait;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._authOverrides(),
          pinRepositoryProvider.overrideWithValue(pinRepository),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await _tapDigits(tester, '123456');
    expect(find.text('Ulangi PIN Baru'), findsOneWidget);

    await _tapDigits(tester, '123456');
    expect(pinRepository.setCalls, 1);
    expect(pinRepository.lastPin, '123456');
    expect(find.text('dashboard'), findsOneWidget);
  });

  testWidgets('layar Buat PIN tidak overflow semua ukuran dan skala', (
    tester,
  ) async {
    for (final size in _sizes) {
      for (final scale in _scales) {
        await _pump(
          tester,
          const SetPinScreen(),
          size,
          textScale: scale,
          overrides: [
            ..._authOverrides(),
            pinRepositoryProvider.overrideWithValue(_FakePinRepository()),
          ],
        );
        _noOverflow(
          tester,
          'SetPinScreen ${size.width}x${size.height} @$scale',
        );
      }
    }
  });

  testWidgets('ganti PIN: PIN lama salah menampilkan sisa percobaan', (
    tester,
  ) async {
    final pinRepository = _FakePinRepository()
      ..verifyResult = const PinCheckResult(
        ok: false,
        reason: 'wrong_pin',
        remainingAttempts: 4,
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [pinRepositoryProvider.overrideWithValue(pinRepository)],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showChangePinSheet(context),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    await _tapDigits(tester, '111111');
    expect(find.text('PIN salah. Sisa 4 percobaan.'), findsOneWidget);
    expect(pinRepository.lastPurpose, isNull);
  });

  testWidgets('ganti PIN: lama benar, baru cocok, server sukses', (
    tester,
  ) async {
    final pinRepository = _FakePinRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [pinRepositoryProvider.overrideWithValue(pinRepository)],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showChangePinSheet(context),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    await _tapDigits(tester, '111111');
    expect(find.text('PIN Baru'), findsOneWidget);
    await _tapDigits(tester, '222222');
    expect(find.text('Ulangi PIN Baru'), findsOneWidget);
    await _tapDigits(tester, '222222');

    expect(pinRepository.lastPin, '222222');
    expect(find.text('Ganti PIN'), findsNothing);
  });

  testWidgets('lupa PIN: konfirmasi lalu pulihkan dengan kata sandi', (
    tester,
  ) async {
    final pinRepository = _FakePinRepository();
    final authService = _FakeAuthService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(authService),
          currentUserProvider.overrideWithValue(
            User.fromJson({
              'id': '00000000-0000-0000-0000-0000000000a1',
              'aud': 'authenticated',
              'app_metadata': <String, dynamic>{},
              'user_metadata': <String, dynamic>{},
              'created_at': '2026-01-01T00:00:00Z',
              'email': 'kasir@example.com',
            }),
          ),
          pinRepositoryProvider.overrideWithValue(pinRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showForgotPinSheet(context),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    await _tapDigits(tester, '654321');
    await _tapDigits(tester, '654321');
    expect(find.byKey(const Key('forgot-pin-password')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('forgot-pin-password')),
      'rahasia',
    );
    await tester.tap(find.byKey(const Key('forgot-pin-submit')));
    await tester.pumpAndSettle();

    expect(authService.signInCalls, 1);
    expect(pinRepository.recoverCalls, 1);
    expect(pinRepository.lastPin, '654321');
  });

  testWidgets('lembar ganti/lupa PIN tidak overflow semua ukuran dan skala', (
    tester,
  ) async {
    for (final size in _sizes) {
      for (final scale in _scales) {
        for (final open in [showChangePinSheet, showForgotPinSheet]) {
          await _pump(
            tester,
            Builder(
              builder: (context) => TextButton(
                onPressed: () => open(context),
                child: const Text('buka'),
              ),
            ),
            size,
            textScale: scale,
            overrides: [
              pinRepositoryProvider.overrideWithValue(_FakePinRepository()),
            ],
          );
          await tester.tap(find.text('buka'));
          await tester.pumpAndSettle();
          _noOverflow(
            tester,
            'lembar PIN ${size.width}x${size.height} @$scale',
          );
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
      }
    }
  });

  testWidgets('absensi: PIN salah menampilkan sisa percobaan dari server', (
    tester,
  ) async {
    final attendance = _FakeAttendanceRepository()
      ..clockInResult = const ClockResult(
        check: PinCheckResult(
          ok: false,
          reason: 'wrong_pin',
          remainingAttempts: 4,
        ),
      );

    await _pump(
      tester,
      const AttendanceScreen(),
      _phonePortrait,
      overrides: [
        ..._authOverrides(),
        attendanceRepositoryProvider.overrideWithValue(attendance),
      ],
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(EmployeeGridItem).first);
    await tester.pumpAndSettle();
    await _tapDigits(tester, '000000');

    expect(find.text('PIN salah. Sisa 4 percobaan.'), findsOneWidget);
  });

  testWidgets('absensi: terkunci menampilkan sisa menit dari server', (
    tester,
  ) async {
    final attendance = _FakeAttendanceRepository()
      ..clockInResult = ClockResult(
        check: PinCheckResult(
          ok: false,
          reason: 'locked',
          lockedUntil: DateTime.now().add(const Duration(minutes: 15)),
        ),
      );

    await _pump(
      tester,
      const AttendanceScreen(),
      _phonePortrait,
      overrides: [
        ..._authOverrides(),
        attendanceRepositoryProvider.overrideWithValue(attendance),
      ],
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(EmployeeGridItem).first);
    await tester.pumpAndSettle();
    await _tapDigits(tester, '000000');

    expect(find.textContaining('PIN terkunci'), findsOneWidget);
  });

  testWidgets('absensi: PIN benar menutup lembar dan menampilkan sukses', (
    tester,
  ) async {
    final attendance = _FakeAttendanceRepository();

    await _pump(
      tester,
      const AttendanceScreen(),
      _phonePortrait,
      overrides: [
        ..._authOverrides(),
        attendanceRepositoryProvider.overrideWithValue(attendance),
      ],
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(EmployeeGridItem).first);
    await tester.pumpAndSettle();
    await _tapDigits(tester, '123456');

    expect(find.textContaining('berhasil absen masuk'), findsOneWidget);
  });
}
