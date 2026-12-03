import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/branch_service.dart';
import 'package:go_router/go_router.dart';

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

Branch testBranch(
  String id,
  String name, {
  bool isCurrent = false,
  bool canManage = false,
  bool isActive = true,
  String? city,
  String role = 'cashier',
}) {
  return Branch(
    id: id,
    organizationId: 'organization-a',
    organizationName: 'Usaha Keluarga Nusantara',
    name: name,
    address: 'Jl. Merdeka No. 123, Kecamatan Sukajadi',
    city: city,
    phone: '021-555-0101',
    businessType: 'retail_store',
    inventoryEnabled: true,
    isActive: isActive,
    role: role,
    isCurrent: isCurrent,
    canManage: canManage,
  );
}

class DataBranchesNotifier extends BranchesNotifier {
  DataBranchesNotifier({
    this.canManage = true,
    this.switchGate,
    this.activeGate,
    this.activeError,
    this.includeInactive = false,
  });

  final bool canManage;
  final Completer<void>? switchGate;
  final Completer<void>? activeGate;
  final String? activeError;
  final bool includeInactive;
  String? lastActiveBranchId;
  bool? lastActiveValue;

  @override
  Future<List<Branch>> build() async => [
    testBranch(
      'store-a',
      'Cabang Utama dengan Nama Sangat Panjang untuk Menguji Reflow',
      isCurrent: true,
      canManage: canManage,
      city: 'Kota Bandung',
      role: canManage ? 'owner' : 'cashier',
    ),
    testBranch(
      'store-b',
      'Cabang Barat',
      canManage: canManage,
      isActive: !includeInactive,
      city: 'Kota Cimahi',
      role: canManage ? 'owner' : 'cashier',
    ),
  ];

  @override
  Future<String?> setBranchActive({
    required String branchId,
    required bool isActive,
  }) async {
    lastActiveBranchId = branchId;
    lastActiveValue = isActive;
    if (activeGate case final pending?) await pending.future;
    if (activeError != null) return activeError;
    state = AsyncValue.data([
      for (final item in state.requireValue)
        if (item.id == branchId) item.copyWith(isActive: isActive) else item,
    ]);
    return null;
  }

  @override
  Future<String?> switchBranch(String branchId) async {
    if (switchGate case final pending?) await pending.future;
    state = AsyncValue.data([
      for (final item in state.requireValue)
        item.copyWith(isCurrent: item.id == branchId),
    ]);
    return null;
  }

  @override
  Future<String> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool? taxEnabled,
    double? taxRate,
  }) async {
    state = AsyncValue.data([
      ...state.requireValue,
      Branch(
        id: 'store-new',
        organizationId: 'organization-a',
        organizationName: 'Usaha Keluarga Nusantara',
        name: name,
        address: address,
        phone: phone,
        businessType: businessType,
        inventoryEnabled: inventoryEnabled,
        isActive: true,
        role: 'owner',
        isCurrent: false,
        canManage: true,
      ),
    ]);
    return 'store-new';
  }

  @override
  Future<String?> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool setRegion = false,
  }) async {
    state = AsyncValue.data([
      for (final item in state.requireValue)
        if (item.id == branchId)
          item.copyWith(
            name: name,
            address: address,
            phone: phone,
            businessType: businessType,
            inventoryEnabled: inventoryEnabled,
            province: setRegion ? province : item.province,
            city: setRegion ? city : item.city,
            clearProvince: setRegion && province == null,
            clearCity: setRegion && city == null,
          )
        else
          item,
    ]);
    return null;
  }
}

class EmptyBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [];
}

class ErrorBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() => Future.error(Exception('koneksi terputus'));
}

class LoadingBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() => Completer<List<Branch>>().future;
}

class EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'store-a', isLoaded: true);
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => [];
}

class _Catalog extends BranchService {
  @override
  Future<CatalogCopyResult> copyCatalog(String from, String to) async =>
      (copied: 2, alreadyCopied: false);
}

Future<void> pumpScreen(
  WidgetTester tester, {
  required BranchesNotifier Function() notifier,
  Size size = const Size(393, 852),
  double textScale = 1,
  bool settle = true,
  bool offline = false,
  GoRouter? router,
  String role = StoreRole.owner,
  FutureOr<String?> Function(Ref)? loadToken,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget scaled(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        isOfflineProvider.overrideWithValue(offline),
        deviceTokenProvider.overrideWith(loadToken ?? (_) => null),
        currentRoleProvider.overrideWithValue(role),
        branchesProvider.overrideWith(notifier),
        organizationBranchesProvider.overrideWith(
          (ref) => ref.watch(branchesProvider.future),
        ),
        cartProvider.overrideWith(EmptyCartNotifier.new),
        currentUserIdProvider.overrideWithValue('owner'),
        settingsProvider.overrideWith(_Settings.new),
        branchServiceProvider.overrideWithValue(_Catalog()),
        teamListProvider.overrideWith(_Team.new),
        businessTypesProvider.overrideWith(
          (_) async => const BusinessTypesCatalog(
            groups: [],
            types: [
              BusinessType(
                code: 'retail_store',
                label: 'Toko',
                groupCode: 'retail',
                sortOrder: 0,
              ),
            ],
            templates: {},
          ),
        ),
      ],
      child: router != null
          ? MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
              builder: scaled,
            )
          : MaterialApp(
              theme: AppTheme.lightTheme,
              builder: scaled,
              home: const BranchManagementScreen(),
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

  testWidgets('loading menjelaskan data yang sedang dimuat', (tester) async {
    await pumpScreen(
      tester,
      notifier: LoadingBranchesNotifier.new,
      settle: false,
    );

    expect(find.text('Memuat daftar cabang...'), findsOneWidget);
  });

  testWidgets('error menawarkan aksi coba lagi', (tester) async {
    await pumpScreen(tester, notifier: ErrorBranchesNotifier.new);

    expect(find.text('Daftar cabang belum dapat dimuat'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('empty state menjelaskan langkah berikutnya', (tester) async {
    await pumpScreen(tester, notifier: EmptyBranchesNotifier.new);

    expect(find.text('Belum ada cabang yang dapat diakses'), findsOneWidget);
    expect(find.textContaining('pemilik organisasi'), findsOneWidget);
  });

  // U11: Cabang di pusat hanya untuk kelola (Buat, Ubah, Nonaktifkan/Aktifkan)
  // tanpa "Cabang aktif", "Aktif saat ini", dan "Gunakan cabang".
  testWidgets(
    'owner di pusat mengelola cabang tanpa Cabang aktif, Aktif saat ini, atau Gunakan cabang (U11)',
    (tester) async {
      await pumpScreen(tester, notifier: DataBranchesNotifier.new);

      expect(find.text('Cabang aktif'), findsNothing);
      expect(find.text('Aktif saat ini'), findsNothing);
      expect(find.text('Gunakan cabang'), findsNothing);
      expect(find.text('Cabang Barat'), findsOneWidget);
      expect(find.textContaining('Kota Bandung'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Buat cabang'), findsOneWidget);
      expect(find.text('Ubah'), findsNWidgets(2));
      expect(find.text('Aktif'), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('branch-store-a')),
          matching: find.byType(PopupMenuButton<String>),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'F3-3 Pusat: konfirmasi nonaktifkan menjelaskan riwayat tetap ada dan perangkat tidak bisa jual',
    (tester) async {
      final notifier = DataBranchesNotifier();
      await pumpScreen(tester, notifier: () => notifier);

      final secondMenu = find.descendant(
        of: find.byKey(const ValueKey('branch-store-b')),
        matching: find.byType(PopupMenuButton<String>),
      );
      await tester.ensureVisible(secondMenu);
      await tester.pumpAndSettle();
      await tester.tap(secondMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nonaktifkan').last);
      await tester.pumpAndSettle();

      expect(find.text('Nonaktifkan Cabang Barat?'), findsOneWidget);
      expect(find.textContaining('Riwayat'), findsOneWidget);
      expect(find.textContaining('tidak dapat dipakai berjualan'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(notifier.lastActiveBranchId, isNull);

      await tester.tap(secondMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nonaktifkan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
      await tester.pumpAndSettle();

      expect(notifier.lastActiveBranchId, 'store-b');
      expect(notifier.lastActiveValue, isFalse);
      expect(find.text('Nonaktif'), findsOneWidget);
      expect(find.text('Aktifkan'), findsOneWidget);
    },
  );

  testWidgets('F3-3 Pusat: mengaktifkan cabang nonaktif dan menampilkan pesan galat server', (
    tester,
  ) async {
    final activateNotifier = DataBranchesNotifier(includeInactive: true);
    await pumpScreen(tester, notifier: () => activateNotifier);

    final activateBtn = find.widgetWithText(OutlinedButton, 'Aktifkan');
    await tester.ensureVisible(activateBtn);
    await tester.pumpAndSettle();
    await tester.tap(activateBtn);
    await tester.pumpAndSettle();
    expect(activateNotifier.lastActiveBranchId, 'store-b');
    expect(activateNotifier.lastActiveValue, isTrue);

    // K1d: pesan server mentah dipetakan ke bahasa Indonesia yang jelas tanpa istilah branch.
    for (final (serverMsg, expectedMsg) in [
      (
        'Branch aktif saat ini tidak dapat dinonaktifkan',
        'Outlet sedang aktif di akun. Pindahkan outlet aktif lalu coba lagi.',
      ),
      (
        'Organisasi harus memiliki minimal satu branch aktif',
        'Usaha harus punya minimal satu outlet aktif.',
      ),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpScreen(
        tester,
        notifier: () => DataBranchesNotifier(activeError: serverMsg),
      );
      final menu = find.descendant(
        of: find.byKey(const ValueKey('branch-store-b')),
        matching: find.byType(PopupMenuButton<String>),
      );
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nonaktifkan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
      await tester.pumpAndSettle();
      expect(find.text(expectedMsg), findsOneWidget);
    }
  });

  testWidgets('F3-3 Pusat: offline menahan nonaktifkan dan aktifkan cabang', (
    tester,
  ) async {
    final notifier = DataBranchesNotifier(includeInactive: true);
    await pumpScreen(tester, notifier: () => notifier, offline: true);
    expect(find.textContaining('Sambungkan internet'), findsOneWidget);
    final activateBtn = find.widgetWithText(OutlinedButton, 'Aktifkan');
    await tester.ensureVisible(activateBtn);
    await tester.pumpAndSettle();
    await tester.tap(activateBtn);
    await tester.pumpAndSettle();
    expect(notifier.lastActiveBranchId, isNull);
  });

  // Peran Manajer di perangkat tanpa token bukan ruang kerja Pusat sehingga tetap dapat berpindah cabang.
  testWidgets(
    'anggota tanpa canManage hanya dapat berpindah di perangkat tanpa token',
    (tester) async {
      await pumpScreen(
        tester,
        role: StoreRole.manager,
        notifier: () => DataBranchesNotifier(canManage: false),
      );

      expect(find.text('Buat cabang'), findsNothing);
      expect(find.text('Ubah'), findsNothing);
      expect(find.text('Gunakan cabang'), findsOneWidget);
    },
  );

  // Alur Gunakan cabang tetap berlaku untuk peran non-Pusat (Manajer).
  testWidgets('switch hanya menandai branch setelah aksi berhasil', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      role: StoreRole.manager,
      notifier: DataBranchesNotifier.new,
    );

    await tester.ensureVisible(find.text('Gunakan cabang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gunakan cabang'));
    await tester.pumpAndSettle();

    expect(find.text('Cabang aktif diganti ke Cabang Barat'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('branch-store-b')),
        matching: find.text('Aktif saat ini'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Buat cabang dinonaktifkan selama perubahan status cabang', (
    tester,
  ) async {
    final pending = Completer<void>();
    await pumpScreen(
      tester,
      notifier: () => DataBranchesNotifier(activeGate: pending),
      size: const Size(800, 1280),
    );
    final menu = find.descendant(
      of: find.byKey(const ValueKey('branch-store-b')),
      matching: find.byType(PopupMenuButton<String>),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nonaktifkan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
    await tester.pump();
    final create = find.widgetWithText(FilledButton, 'Buat cabang');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    pending.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
  });

  testWidgets(
    'wizard menyimpan pada ponsel sempit dan membuka rute Perangkat dengan cabang baru',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/branches',
        routes: [
          GoRoute(
            path: '/branches',
            builder: (_, _) => const BranchManagementScreen(),
          ),
          GoRoute(
            path: '/settings/perangkat',
            builder: (_, state) => Scaffold(
              body: Text(
                'Kode pasang: ${state.uri.queryParameters['pairingBranch']}',
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pumpScreen(
        tester,
        notifier: DataBranchesNotifier.new,
        size: const Size(320, 640),
        textScale: 1.5,
        router: router,
      );

      await tester.scrollUntilVisible(
        find.text('Buat cabang'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat cabang'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'Nama outlet'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama outlet'),
        'Cabang Selatan',
      );
      for (final label in [
        'Lanjut',
        'Lanjut',
        'Buat outlet',
        'Pasang tablet',
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(find.text('Kode pasang: store-new'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('form tetap dapat discroll saat keyboard mempersempit viewport', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      notifier: DataBranchesNotifier.new,
      size: const Size(320, 640),
      textScale: 1.5,
    );

    await tester.scrollUntilVisible(
      find.text('Buat cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat cabang'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, 'Nama outlet'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lanjut'));
    expect(find.text('Lanjut'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in requiredViewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'layout aman pada ${size.width.toInt()}x${size.height.toInt()} scale $scale',
        (tester) async {
          await pumpScreen(
            tester,
            notifier: DataBranchesNotifier.new,
            size: size,
            textScale: scale,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Cabang'), findsOneWidget);
        },
      );
    }
  }

  // K35: Gunakan cabang hanya tampil saat mode kasir (perangkat bertoken); saat belum diketahui tetap pusat (U11).
  testWidgets('pemilik mode kasir melihat Gunakan cabang, Buat cabang, dan wizard sampai ringkasan (K35)', (
    tester,
  ) async {
    final pending = Completer<String?>();
    await pumpScreen(
      tester,
      notifier: DataBranchesNotifier.new,
      role: StoreRole.owner,
      loadToken: (_) => pending.future,
    );
    expect(find.text('Gunakan cabang'), findsNothing);
    expect(find.text('Buat cabang'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpScreen(
      tester,
      notifier: DataBranchesNotifier.new,
      role: StoreRole.owner,
      loadToken: (_) => 'token-uji',
      size: const Size(1280, 800),
    );
    expect(find.text('Gunakan cabang'), findsOneWidget);
    expect(find.text('Buat cabang'), findsOneWidget);

    await tester.tap(find.text('Buat cabang'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama outlet'),
      'Cabang Timur',
    );
    for (final label in ['Lanjut', 'Lanjut', 'Buat outlet']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('Cabang Timur'), findsWidgets);
    expect(find.text('Pasang tablet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manajer mode kasir tetap melihat pesan mode perangkat', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      notifier: DataBranchesNotifier.new,
      role: StoreRole.manager,
      loadToken: (_) => 'token-uji',
    );
    expect(
      find.text('Kelola cabang dari perangkat yang tidak dihubungkan.'),
      findsOneWidget,
    );
    expect(find.text('Gunakan cabang'), findsNothing);
    expect(find.text('Buat cabang'), findsNothing);
  });
}
