import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/business_onboarding/screens/business_info_screen.dart';
import 'package:etoong/features/regions/providers/region_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pk05_fixtures.dart';

const _size = Size(480, 1000);

Future<void> _pump(
  WidgetTester tester, {
  required FakeBusinessOnboardingNotifier notifier,
  bool catalogError = false,
  bool regionError = false,
}) async {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/business-profile',
    routes: [
      GoRoute(
        path: '/business-profile',
        builder: (_, _) => const BusinessInfoScreen(),
      ),
      GoRoute(
        path: '/initial-setup',
        builder: (_, _) => const Scaffold(body: Text('layar-pengaturan-awal')),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessOnboardingProvider.overrideWith(() => notifier),
        businessTypesProvider.overrideWith((ref) async {
          if (catalogError) throw StateError('katalog gagal');
          return buildCatalog();
        }),
        regionCatalogProvider.overrideWith((ref) async {
          if (regionError) throw StateError('wilayah gagal');
          return buildRegions();
        }),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mengisi awal nama pemilik, nama usaha, dan jenis usaha', (
    tester,
  ) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(buildOnboarding()),
    );

    expect(find.text('Langkah 1 dari 2'), findsOneWidget);
    expect(find.text('Siti Pemilik'), findsOneWidget);
    expect(find.text('Toko Baru'), findsOneWidget);
    expect(find.text(cafeLabel), findsOneWidget);
  });

  testWidgets('nama kosong ditolak dengan pesan per field', (tester) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        buildOnboarding(
          businessTypeCode: null,
          storeName: 'Toko baru',
          fullName: '',
        ),
      ),
    );

    await _tapText(tester, 'Simpan dan lanjut');

    expect(find.text('Nama pemilik wajib diisi'), findsOneWidget);
    expect(find.text('Nama usaha wajib diisi'), findsOneWidget);
    expect(find.text('Jenis usaha wajib dipilih'), findsOneWidget);
  });

  testWidgets('telepon tidak valid ditolak', (tester) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(buildOnboarding()),
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Telepon (opsional)'),
      '12',
    );
    await _tapText(tester, 'Simpan dan lanjut');

    expect(find.text('Masukkan nomor telepon yang valid'), findsOneWidget);
  });

  testWidgets('kota tidak dapat dipilih sebelum provinsi', (tester) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        buildOnboarding(province: null, city: null),
      ),
    );

    expect(find.text('Pilih provinsi dulu'), findsOneWidget);

    await tester.tap(find.text('Pilih kota atau kabupaten'));
    await tester.pumpAndSettle();
    // Tidak ada kolom pencarian modal berarti pemilih kota tidak terbuka.
    expect(find.byIcon(Icons.search), findsNothing);
  });

  testWidgets('simpan berhasil berpindah ke layar 2/2 dengan nilai wilayah', (
    tester,
  ) async {
    final notifier = FakeBusinessOnboardingNotifier(buildOnboarding());
    await _pump(tester, notifier: notifier);

    await _tapText(tester, 'Pilih provinsi');
    await _tapText(tester, 'Aceh');
    await _tapText(tester, 'Pilih kota atau kabupaten');
    await _tapText(tester, 'Kota Banda Aceh');
    await _tapText(tester, 'Simpan dan lanjut');

    expect(notifier.infoSaves, 1);
    expect(notifier.lastInfo?['province'], 'Aceh');
    expect(notifier.lastInfo?['city'], 'Kota Banda Aceh');
    expect(notifier.lastInfo?['businessType'], 'fnb_cafe');
    expect(find.text('layar-pengaturan-awal'), findsOneWidget);
  });

  testWidgets('mengganti provinsi mengosongkan kota sebelumnya', (
    tester,
  ) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(province: 'Aceh', city: 'Kota Banda Aceh'),
    );
    await _pump(tester, notifier: notifier);

    expect(find.text('Kota Banda Aceh'), findsOneWidget);

    await _tapText(tester, 'Aceh');
    await _tapText(tester, 'Sumatera Utara');

    expect(find.text('Kota Banda Aceh'), findsNothing);
  });

  testWidgets('jenis usaha dipilih lewat pencarian', (tester) async {
    final notifier = FakeBusinessOnboardingNotifier(buildOnboarding());
    await _pump(tester, notifier: notifier);

    await _tapText(tester, cafeLabel);
    await tester.enterText(find.byType(TextField).last, 'otomotif');
    await tester.pumpAndSettle();
    await _tapText(tester, 'Bengkel dan Otomotif');
    expect(find.byIcon(Icons.design_services_outlined), findsOneWidget);
    await _tapText(tester, 'Simpan dan lanjut');

    expect(notifier.lastInfo?['businessType'], 'service_automotive');
  });

  testWidgets('galat RPC menampilkan pesan dan isian tetap utuh', (
    tester,
  ) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(),
      saveInfoError: const PostgrestException(
        message: 'business name required',
        code: '22023',
      ),
    );
    await _pump(tester, notifier: notifier);

    await _tapText(tester, 'Simpan dan lanjut');

    expect(
      find.text('Periksa kembali isian yang ditandai, lalu simpan lagi.'),
      findsOneWidget,
    );
    expect(find.text('Toko Baru'), findsOneWidget);
    expect(find.text('layar-pengaturan-awal'), findsNothing);
  });

  testWidgets('katalog jenis usaha gagal dimuat memberi jalan coba lagi', (
    tester,
  ) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(buildOnboarding()),
      catalogError: true,
    );

    expect(
      find.text('Daftar jenis usaha belum termuat. Ketuk untuk mencoba lagi.'),
      findsOneWidget,
    );
  });

  testWidgets('wilayah gagal dimuat memberi pesan dan aksi muat ulang', (
    tester,
  ) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(buildOnboarding()),
      regionError: true,
    );

    expect(
      find.text('Daftar wilayah belum termuat. Ketuk untuk mencoba lagi.'),
      findsOneWidget,
    );
  });

  testWidgets('galat muat onboarding menampilkan tombol coba lagi', (
    tester,
  ) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        null,
        loadError: StateError('gagal'),
      ),
    );

    expect(find.text('Profil usaha belum dapat dimuat.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
