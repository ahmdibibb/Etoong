import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';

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
  String role = 'cashier',
}) {
  return Branch(
    id: id,
    organizationId: 'organization-a',
    organizationName: 'Usaha Keluarga Nusantara',
    name: name,
    address: 'Jl. Merdeka No. 123, Kecamatan Sukajadi',
    phone: '021-555-0101',
    businessType: 'retail_store',
    inventoryEnabled: true,
    isActive: true,
    role: role,
    isCurrent: isCurrent,
    canManage: canManage,
  );
}

class DataBranchesNotifier extends BranchesNotifier {
  DataBranchesNotifier({this.canManage = true});

  final bool canManage;

  @override
  Future<List<Branch>> build() async => [
    testBranch(
      'store-a',
      'Cabang Utama dengan Nama Sangat Panjang untuk Menguji Reflow',
      isCurrent: true,
      canManage: canManage,
      role: canManage ? 'owner' : 'cashier',
    ),
    testBranch(
      'store-b',
      'Cabang Barat',
      canManage: canManage,
      role: canManage ? 'owner' : 'cashier',
    ),
  ];

  @override
  Future<String?> switchBranch(String branchId) async {
    state = AsyncValue.data([
      for (final item in state.requireValue)
        item.copyWith(isCurrent: item.id == branchId),
    ]);
    return null;
  }

  @override
  Future<String?> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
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
    return null;
  }

  @override
  Future<String?> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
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

Future<void> pumpScreen(
  WidgetTester tester, {
  required BranchesNotifier Function() notifier,
  Size size = const Size(393, 852),
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        branchesProvider.overrideWith(notifier),
        cartProvider.overrideWith(EmptyCartNotifier.new),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const BranchManagementScreen(),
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

  testWidgets('owner melihat cabang aktif dan aksi administrasi', (tester) async {
    await pumpScreen(tester, notifier: DataBranchesNotifier.new);

    expect(find.text('Cabang aktif'), findsOneWidget);
    expect(find.text('Cabang Barat'), findsOneWidget);
    expect(find.text('Tambah cabang'), findsOneWidget);
    expect(find.text('Ubah'), findsNWidgets(2));
    expect(find.text('Gunakan cabang'), findsOneWidget);
  });

  testWidgets('cashier dapat berpindah tetapi tidak melihat aksi admin', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      notifier: () => DataBranchesNotifier(canManage: false),
    );

    expect(find.text('Tambah cabang'), findsNothing);
    expect(find.text('Ubah'), findsNothing);
    expect(find.text('Gunakan cabang'), findsOneWidget);
  });

  testWidgets('switch hanya menandai branch setelah aksi berhasil', (
    tester,
  ) async {
    await pumpScreen(tester, notifier: DataBranchesNotifier.new);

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

  testWidgets('form create dapat discroll dan menyimpan pada ponsel sempit', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      notifier: DataBranchesNotifier.new,
      size: const Size(320, 640),
      textScale: 1.5,
    );

    await tester.scrollUntilVisible(
      find.text('Tambah cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tambah cabang'));
    await tester.pumpAndSettle();
    expect(find.text('Buat cabang'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Nama cabang'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama cabang'),
      'Cabang Selatan',
    );
    await tester.ensureVisible(find.text('Simpan cabang'));
    await tester.tap(find.text('Simpan cabang'));
    await tester.pumpAndSettle();

    expect(find.text('Cabang Selatan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
      find.text('Tambah cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Tambah cabang'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, 'Nama cabang'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan cabang'));
    expect(find.text('Simpan cabang'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in requiredViewports) {
    for (final scale in [1.0, 1.5]) {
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
}
