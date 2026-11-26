import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/registers/screens/register_management_screen.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';

const requiredViewports = <Size>[
  Size(320, 640),
  Size(360, 800),
  Size(393, 852),
  Size(412, 915),
  Size(600, 960),
  Size(800, 1280),
  Size(1024, 1366),
  Size(1280, 800),
];

Register register(String id, {bool active = true, bool openShift = false}) {
  return Register(
    id: id,
    storeId: 'store-a',
    code: id == 'register-a' ? 'REG-01' : 'REG-02',
    name: id == 'register-a'
        ? 'Kasir Utama dengan Nama Panjang'
        : 'Kasir Belakang',
    isActive: active,
    activeShiftId: openShift ? 'shift-open' : null,
    activeShiftOwnerId: openShift ? 'user-cashier' : null,
  );
}

class DataRegisterManagementNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => [
    register('register-a'),
    register('register-b', openShift: true),
    Register(
      id: 'register-c',
      storeId: 'store-a',
      code: 'REG-03',
      name: 'Kasir Teras',
      isActive: false,
    ),
  ];

  @override
  Future<String?> setActive({
    required Register register,
    required bool isActive,
    String? reason,
  }) async => null;
}

class EmptyRegisterManagementNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class LoadingRegisterManagementNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() => Completer<List<Register>>().future;
}

class ErrorRegisterManagementNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() => Future.error(Exception('offline'));
}

class SelectedRegisterForTest extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => register('register-a');
}

class AccessForTest extends StoreAccessNotifier {
  AccessForTest(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class FixedAccessForTest extends StoreAccessNotifier {
  FixedAccessForTest(this.access);

  final StoreAccess access;

  @override
  Future<StoreAccess> build() async => access;
}

class EmptyCartForTest extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

Future<void> pumpScreen(
  WidgetTester tester, {
  RegisterManagementNotifier Function() management =
      DataRegisterManagementNotifier.new,
  String role = StoreRole.owner,
  StoreAccess? access,
  Size size = const Size(393, 852),
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        registerManagementProvider.overrideWith(management),
        selectedRegisterProvider.overrideWith(SelectedRegisterForTest.new),
        storeAccessProvider.overrideWith(
          access == null
              ? () => AccessForTest(role)
              : () => FixedAccessForTest(access),
        ),
        cartProvider.overrideWith(EmptyCartForTest.new),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const RegisterManagementScreen(),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('loading mempertahankan konteks daftar register', (tester) async {
    await pumpScreen(
      tester,
      management: LoadingRegisterManagementNotifier.new,
      settle: false,
    );

    expect(find.text('Memuat daftar register...'), findsOneWidget);
  });

  testWidgets('error menyediakan retry tanpa mengubah binding', (tester) async {
    await pumpScreen(tester, management: ErrorRegisterManagementNotifier.new);

    expect(find.text('Daftar register belum dapat dimuat'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('empty state mengarahkan owner membuat register pertama', (
    tester,
  ) async {
    await pumpScreen(tester, management: EmptyRegisterManagementNotifier.new);

    expect(find.text('Belum ada register di cabang ini'), findsOneWidget);
    expect(find.text('Tambah register'), findsOneWidget);
  });

  testWidgets('owner melihat status, binding, dan aksi administrasi', (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text('Register kasir'), findsOneWidget);
    expect(find.text('3 register · 2 aktif'), findsOneWidget);
    expect(find.text('Perangkat ini'), findsOneWidget);
    expect(find.text('Kasir terbuka'), findsOneWidget);
    expect(find.text('Tambah register'), findsOneWidget);
    expect(find.text('Ubah'), findsNWidgets(3));
    expect(find.text('Aktifkan'), findsOneWidget);
  });

  testWidgets('register dengan shift terbuka tidak menawarkan deaktivasi', (
    tester,
  ) async {
    await pumpScreen(tester);

    final row = find.byKey(const ValueKey('register-row-register-b'));
    expect(
      find.descendant(of: row, matching: find.text('Tutup kasir dahulu')),
      findsOneWidget,
    );
    final action = tester.widget<TextButton>(
      find.byKey(const ValueKey('register-status-register-b')),
    );
    expect(action.onPressed, isNull);
  });

  testWidgets('manager mendapat daftar read-only yang jujur', (tester) async {
    await pumpScreen(tester, role: StoreRole.manager);

    expect(
      find.textContaining('perubahan memerlukan izin pengaturan toko'),
      findsOneWidget,
    );
    expect(find.text('Tambah register'), findsNothing);
    expect(find.text('Ubah'), findsNothing);
    expect(find.text('Aktifkan'), findsNothing);
    expect(find.text('Tutup kasir dahulu'), findsNothing);
  });

  testWidgets('owner tanpa store.settings juga read-only', (tester) async {
    await pumpScreen(
      tester,
      access: const StoreAccess(
        role: StoreRole.owner,
        permissions: {Perm.shiftManage},
      ),
    );

    expect(
      find.textContaining('perubahan memerlukan izin pengaturan toko'),
      findsOneWidget,
    );
    expect(find.text('Tambah register'), findsNothing);
    expect(find.text('Ubah'), findsNothing);
  });

  for (final size in requiredViewports) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'layout register aman pada ${size.width.toInt()}x${size.height.toInt()} scale $scale',
        (tester) async {
          await pumpScreen(tester, size: size, textScale: scale);

          expect(tester.takeException(), isNull);
          expect(find.text('Register kasir'), findsOneWidget);
        },
      );
    }
  }
}
