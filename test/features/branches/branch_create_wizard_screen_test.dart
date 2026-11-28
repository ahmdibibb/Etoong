import 'dart:async';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/branches/controllers/branch_create_wizard_controller.dart';
import 'package:etoong/features/branches/screens/branch_create_wizard_screen.dart';
import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/regions/models/region.dart';
import 'package:etoong/features/regions/providers/region_provider.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class WizardTestHarness {
  static const active = Branch(
    id: 'active',
    organizationId: 'org',
    organizationName: 'Kedai',
    name: 'Outlet Utama',
    businessTypeCode: 'fnb_cafe',
    inventoryEnabled: true,
    isActive: true,
    role: 'owner',
    isCurrent: true,
    canManage: true,
  );
  static const second = Branch(
    id: 'second',
    organizationId: 'org',
    organizationName: 'Kedai',
    name: 'Outlet Timur',
    inventoryEnabled: true,
    isActive: true,
    role: 'owner',
    isCurrent: false,
    canManage: true,
  );
  static const members = [
    TeamMember(
      employeeId: 'employee-a',
      userId: 'user-a',
      name: 'Dewi',
      role: 'cashier',
      branchNames: ['Outlet Utama'],
      branchIds: ['active'],
      isActive: true,
      status: 'must_change_pin',
      isInternal: true,
      hasAccount: true,
    ),
    TeamMember(
      employeeId: 'owner',
      userId: 'owner',
      name: 'Dedi',
      role: 'owner',
      branchNames: [],
      branchIds: [],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
    ),
    TeamMember(
      employeeId: 'inactive',
      userId: 'inactive',
      name: 'Dian',
      role: 'staff',
      branchNames: [],
      branchIds: [],
      isActive: false,
      status: 'inactive',
      isInternal: true,
      hasAccount: true,
    ),
    TeamMember(
      employeeId: 'external',
      userId: 'external',
      name: 'Budi',
      role: 'manager',
      branchNames: [],
      branchIds: [],
      isActive: true,
      status: 'active',
      isInternal: false,
      hasAccount: true,
    ),
  ];
  final calls = <String>[];
  String? pairingBranch;
  bool createResponseLost = false;
  bool copyFails = false;
  late final controller = BranchCreateWizardController(
    activeBranch: active,
    initialBranches: [active, second],
    inventoryEnabled: true,
    taxEnabled: true,
    taxRate: 11.25,
    createBranch: (draft) async {
      calls.add('create ${draft.name}');
      if (createResponseLost) throw TimeoutException('respons hilang');
      return 'new-outlet';
    },
    loadBranches: () async => [
      active,
      second,
      if (createResponseLost)
        const Branch(
          id: 'new-outlet',
          organizationId: 'org',
          organizationName: 'Kedai',
          name: 'Pasar Baru',
          inventoryEnabled: true,
          isActive: true,
          role: 'owner',
          isCurrent: false,
          canManage: true,
        ),
    ],
    copyCatalog: (from, to) async {
      calls.add('copy $from');
      if (copyFails) throw StateError('test copy failure');
      return (copied: 7, alreadyCopied: false);
    },
    loadTeam: (_) async => members,
    updateAccess:
        ({
          required storeId,
          required employeeId,
          required role,
          required branchIds,
        }) async => calls.add('assign $employeeId'),
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    double scale = 1,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(_Settings.new),
          teamListProvider.overrideWith(_Team.new),
          businessTypesProvider.overrideWith(
            (_) async => const BusinessTypesCatalog(
              groups: [],
              types: [
                BusinessType(
                  code: 'fnb_cafe',
                  label: 'Kafe',
                  groupCode: 'fnb',
                  sortOrder: 0,
                ),
                BusinessType(
                  code: 'retail_grocery',
                  label: 'Toko kelontong',
                  groupCode: 'retail',
                  sortOrder: 1,
                ),
              ],
              templates: {},
            ),
          ),
          regionCatalogProvider.overrideWith(
            (_) async => const RegionCatalog(
              source: 'Uji',
              retrieved: '',
              provinces: [
                Province(
                  code: '32',
                  name: 'Jawa Barat',
                  regencies: [Regency(code: '3273', name: 'Kota Bandung')],
                ),
                Province(
                  code: '33',
                  name: 'Jawa Tengah',
                  regencies: [Regency(code: '3374', name: 'Kota Semarang')],
                ),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          theme: theme ?? AppTheme.lightTheme,
          builder: (context, child) => RepaintBoundary(
            key: const ValueKey('wizard-screenshot'),
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  pairingBranch = await showBranchCreateWizard(
                    context,
                    controller,
                  );
                },
                child: const Text('Buka wizard'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka wizard'));
    await tester.pumpAndSettle();
  }
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'active',
    isLoaded: true,
    inventoryEnabled: true,
    taxEnabled: true,
    taxRate: 11.25,
  );
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => WizardTestHarness.members;
}

Future<void> pressWizardText(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> enterOutletName(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama outlet'),
    'Pasar Baru',
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets(
    'info wajib bernama, jenis usaha bawaan dan kota bergantung provinsi',
    (tester) async {
      final harness = WizardTestHarness();
      await harness.open(tester);
      expect(find.text('Kafe'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Lanjut'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Kota atau kabupaten'),
            )
            .onPressed,
        isNull,
      );
      await pressWizardText(tester, 'Provinsi');
      await pressWizardText(tester, 'Jawa Barat');
      await pressWizardText(tester, 'Kota atau kabupaten');
      await pressWizardText(tester, 'Kota Bandung');
      expect(harness.controller.city?.name, 'Kota Bandung');
      await pressWizardText(tester, 'Provinsi');
      await pressWizardText(tester, 'Jawa Tengah');
      expect(harness.controller.city, isNull);
      await enterOutletName(tester);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Lanjut'))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'pengaturan meniru pajak, dan jenis usaha berbeda memilih template',
    (tester) async {
      final harness = WizardTestHarness();
      await harness.open(tester);
      await enterOutletName(tester);
      await pressWizardText(tester, 'Jenis usaha');
      await pressWizardText(tester, 'Toko kelontong');
      await pressWizardText(tester, 'Lanjut');
      expect(find.text('11.25'), findsOneWidget);
      expect(harness.controller.taxEnabled, isTrue);
      expect(harness.controller.copyProducts, isFalse);
      final rate = find.widgetWithText(TextFormField, 'Tarif pajak (%)');
      await tester.ensureVisible(rate);
      await tester.enterText(rate, '101');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Lanjut'))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('karyawan hanya internal aktif dan bisa dilewati', (
    tester,
  ) async {
    final harness = WizardTestHarness();
    await harness.open(tester);
    await enterOutletName(tester);
    await pressWizardText(tester, 'Lanjut');
    await pressWizardText(tester, 'Lanjut');
    expect(find.text('Dewi'), findsOneWidget);
    expect(find.text('Kasir'), findsOneWidget);
    for (final name in ['Dedi', 'Dian', 'Budi', 'Tambah karyawan']) {
      expect(find.text(name), findsNothing);
    }
    await pressWizardText(tester, 'Buat outlet');
    expect(harness.calls, ['create Pasar Baru', 'copy active']);
    expect(find.text('Tidak ada karyawan yang dipilih.'), findsOneWidget);
  });

  testWidgets(
    'ringkasan mengulang katalog dan mengirim cabang baru ke Pasang tablet',
    (tester) async {
      final harness = WizardTestHarness()..copyFails = true;
      await harness.open(tester);
      await enterOutletName(tester);
      await pressWizardText(tester, 'Lanjut');
      await pressWizardText(tester, 'Cabang sumber');
      await pressWizardText(tester, 'Outlet Timur');
      await pressWizardText(tester, 'Lanjut');
      await pressWizardText(tester, 'Dewi');
      await pressWizardText(tester, 'Buat outlet');
      expect(find.textContaining('Outlet Pasar Baru siap.'), findsOneWidget);
      expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
      expect(harness.calls, [
        'create Pasar Baru',
        'copy second',
        'assign employee-a',
      ]);
      harness.copyFails = false;
      await pressWizardText(tester, 'Coba lagi');
      expect(find.text('7 produk disalin.'), findsOneWidget);
      expect(harness.calls.last, 'copy second');
      await pressWizardText(tester, 'Pasang tablet');
      expect(harness.pairingBranch, 'new-outlet');
    },
  );

  testWidgets('Back meminta konfirmasi dan isian tetap ada saat batal keluar', (
    tester,
  ) async {
    final harness = WizardTestHarness();
    await harness.open(tester);
    await enterOutletName(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari wizard?'), findsOneWidget);
    await pressWizardText(tester, 'Tetap di sini');
    expect(find.text('Pasar Baru'), findsOneWidget);
    await tester.tap(find.byTooltip('Tutup wizard'));
    await tester.pumpAndSettle();
    await pressWizardText(tester, 'Buang isian');
    expect(find.text('Buka wizard'), findsOneWidget);
  });

  testWidgets(
    'respons hilang menawarkan cabang yang sama tanpa membuat ulang',
    (tester) async {
      final harness = WizardTestHarness()..createResponseLost = true;
      await harness.open(tester, size: const Size(800, 1280));
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(find.text('Info outlet'), findsOneWidget);
      await enterOutletName(tester);
      await pressWizardText(tester, 'Lanjut');
      await pressWizardText(tester, 'Lanjut');
      await pressWizardText(tester, 'Buat outlet');
      expect(find.text('Coba lagi'), findsNothing);
      await pressWizardText(tester, 'Lanjutkan dengan cabang ini');
      expect(harness.calls, ['create Pasar Baru', 'copy active']);
      await pressWizardText(tester, 'Selesai');
      expect(find.text('Ringkasan'), findsNothing);
    },
  );
}
