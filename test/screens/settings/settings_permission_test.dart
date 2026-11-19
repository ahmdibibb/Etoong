import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Cabang Utama',
  );
}

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-a',
      organizationName: 'Usaha Keluarga',
      name: 'Cabang Utama',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class _TeamNotifier extends TeamListNotifier {
  _TeamNotifier(this.members);

  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

TeamMember _member(String role, {bool internal = false, bool account = true}) =>
    TeamMember(
      employeeId: internal || !account ? 'employee' : null,
      userId: account ? 'user' : null,
      name: 'Anggota',
      role: role,
      branchNames: const [],
      branchIds: const [],
      isActive: true,
      status: 'active',
      isInternal: internal,
      hasAccount: account,
    );

Future<void> _pump(
  WidgetTester tester,
  String role, {
  List<TeamMember> members = const [],
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        branchesProvider.overrideWith(_BranchesNotifier.new),
        cartProvider.overrideWith(_CartNotifier.new),
        settingsProvider.overrideWith(_SettingsNotifier.new),
        teamListProvider.overrideWith(() => _TeamNotifier(members)),
        storeAccessProvider.overrideWith(() => _AccessNotifier(role)),
        registerManagementProvider.overrideWith(_RegistersNotifier.new),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: 'user-a',
            fullName: 'Pengguna',
            email: 'user@example.com',
            storeId: 'store-a',
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('Owner melihat seluruh bagian yang dapat diubah', (tester) async {
    await _pump(tester, StoreRole.owner, members: [_member(StoreRole.manager)]);

    for (final label in [
      'Profil Toko',
      'Metode Transaksi',
      'Metode Pembayaran',
      'Pajak & Biaya',
      'Format Struk',
      'Metode Pengiriman',
      'Register kasir',
      'Printer Thermal',
      'Akun Email',
      'Perangkat',
      'Ganti PIN',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Kelola'), findsWidgets);
    // Satu-satunya badge "Terkunci" yang sah adalah modul Presensi Karyawan
    // yang sedang dalam pemeliharaan; tidak ada bagian yang digembok.
    expect(find.text('Presensi Karyawan'), findsOneWidget);
    expect(find.text('Terkunci'), findsOneWidget);
  });

  testWidgets(
    'Manajer melihat register pantau dan tim, bukan pengaturan perangkat',
    (tester) async {
      await _pump(
        tester,
        StoreRole.manager,
        members: [
          _member(StoreRole.owner),
          _member(StoreRole.cashier, internal: true),
          _member('', account: false),
        ],
      );

      for (final label in [
        'Format Struk',
        'Register kasir',
        'Printer Thermal',
        'Ganti PIN',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final hidden in [
        'Profil Toko',
        'Metode Transaksi',
        'Metode Pembayaran',
        'Pajak & Biaya',
        'Metode Pengiriman',
        'Akun Email',
        'Perangkat',
      ]) {
        expect(find.text(hidden), findsNothing, reason: hidden);
      }
      expect(find.text('Pantau'), findsOneWidget);
      expect(
        find.textContaining('Perubahan memerlukan izin pengaturan toko'),
        findsOneWidget,
      );
      // Badge "Terkunci" hanya milik modul Presensi Karyawan.
      expect(find.text('Presensi Karyawan'), findsOneWidget);
      expect(find.text('Terkunci'), findsOneWidget);
    },
  );

  testWidgets('Kasir hanya melihat format struk, printer, dan akun', (
    tester,
  ) async {
    await _pump(tester, StoreRole.cashier);

    expect(find.text('Format Struk'), findsOneWidget);
    expect(find.text('Printer Thermal'), findsOneWidget);
    expect(find.text('Ganti PIN'), findsOneWidget);
    expect(find.text('Register kasir'), findsNothing);
    expect(find.text('Akun Email'), findsNothing);
    expect(find.text('Profil Toko'), findsNothing);
    expect(find.text('Pajak & Biaya'), findsNothing);
    expect(find.text('Terkunci'), findsNothing);
  });

  for (final role in [StoreRole.warehouse, StoreRole.staff]) {
    testWidgets('$role hanya melihat bagian akun', (tester) async {
      await _pump(tester, role);

      expect(find.text('Ganti PIN'), findsOneWidget);
      expect(find.text('Lupa PIN'), findsOneWidget);
      expect(find.text('Keluar Akun'), findsOneWidget);
      expect(find.text('Format Struk'), findsNothing);
      expect(find.text('Printer Thermal'), findsNothing);
      expect(find.text('Register kasir'), findsNothing);
      expect(find.text('Akun Email'), findsNothing);
      expect(find.text('Terkunci'), findsNothing);
    });
  }
}
