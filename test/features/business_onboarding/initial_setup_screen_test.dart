import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/business_onboarding/screens/initial_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/contrast.dart';
import 'pk05_fixtures.dart';

Future<void> _pump(
  WidgetTester tester, {
  required FakeBusinessOnboardingNotifier notifier,
  bool catalogError = false,
}) async {
  tester.view.physicalSize = const Size(480, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/initial-setup',
    routes: [
      GoRoute(
        path: '/initial-setup',
        builder: (_, _) => const InitialSetupScreen(),
      ),
      GoRoute(
        path: '/setup-progress',
        builder: (_, _) => const Scaffold(body: Text('layar-persiapan')),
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
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Simpan dan siapkan sistem'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Simpan dan siapkan sistem'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pratinjau template mengikuti kelompok kuliner', (tester) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        buildOnboarding(step: BusinessSetupStep.needsInitialSync),
      ),
    );

    expect(find.text('Langkah 2 dari 2'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('Minuman'), findsOneWidget);
    expect(find.text('Snack'), findsOneWidget);
    expect(find.text('Bahan Baku'), findsOneWidget);
  });

  testWidgets('kelompok retail menyalakan saklar kelola stok', (tester) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(
        businessTypeCode: 'retail_grocery',
        step: BusinessSetupStep.needsInitialSync,
      ),
    );
    await _pump(tester, notifier: notifier);
    await _save(tester);

    expect(notifier.lastSettings?['inventoryEnabled'], isTrue);
    expect(find.text('layar-persiapan'), findsOneWidget);
  });

  testWidgets('kelompok jasa membiarkan saklar stok mati', (tester) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(
        businessTypeCode: 'service_laundry',
        step: BusinessSetupStep.needsInitialSync,
      ),
    );
    await _pump(tester, notifier: notifier);
    await _save(tester);

    expect(notifier.lastSettings?['inventoryEnabled'], isFalse);
  });

  testWidgets('tarif di luar 0 sampai 100 ditolak', (tester) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
    );
    await _pump(tester, notifier: notifier);

    await tester.tap(find.text('Pajak penjualan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tarif pajak (%)'),
      '150',
    );
    await _save(tester);

    expect(find.text('Tarif harus antara 0 dan 100'), findsOneWidget);
    expect(notifier.settingsSaves, 0);
  });

  testWidgets('tarif dengan koma diterima dan dikirim sebagai desimal', (
    tester,
  ) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
    );
    await _pump(tester, notifier: notifier);

    await tester.tap(find.text('Pajak penjualan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tarif pajak (%)'),
      '11,5',
    );
    await _save(tester);

    expect(notifier.lastSettings?['taxEnabled'], isTrue);
    expect(notifier.lastSettings?['taxRate'], 11.5);
  });

  testWidgets('tarif kosong saat pajak aktif ditolak', (tester) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        buildOnboarding(step: BusinessSetupStep.needsInitialSync),
      ),
    );

    await tester.tap(find.text('Pajak penjualan'));
    await tester.pumpAndSettle();
    await _save(tester);

    expect(
      find.text('Isi tarif pajak atau matikan saklar pajak'),
      findsOneWidget,
    );
  });

  testWidgets('kelompok tanpa kategori menampilkan keadaan kosong', (
    tester,
  ) async {
    await _pump(
      tester,
      notifier: FakeBusinessOnboardingNotifier(
        buildOnboarding(
          businessTypeCode: 'other',
          step: BusinessSetupStep.needsInitialSync,
        ),
      ),
    );

    expect(find.textContaining('tidak memakai kategori awal'), findsOneWidget);
  });

  testWidgets('galat RPC menampilkan pesan dan tetap di layar 2/2', (
    tester,
  ) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
      saveSettingsError: const PostgrestException(
        message: 'nama toko belum diisi',
        code: '23514',
      ),
    );
    await _pump(tester, notifier: notifier);
    await _save(tester);

    expect(find.text('nama toko belum diisi'), findsOneWidget);
    expect(find.text('layar-persiapan'), findsNothing);
  });

  testWidgets(
    'status "sudah selesai" memuat ulang tanpa menampilkan galat mentah',
    (tester) async {
      final notifier = FakeBusinessOnboardingNotifier(
        buildOnboarding(step: BusinessSetupStep.needsInitialSync),
        saveSettingsError: const PostgrestException(
          message: 'Onboarding sudah selesai',
          code: '23514',
        ),
      );
      await _pump(tester, notifier: notifier);
      expect(notifier.builds, 1);

      await _save(tester);

      expect(find.text('Onboarding sudah selesai'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      // Status dimuat ulang supaya router dapat memindahkan pengguna.
      expect(notifier.builds, 2);
    },
  );

  testWidgets('teks kategori awal terbaca memakai tema aplikasi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          businessOnboardingProvider.overrideWith(() => notifier),
          businessTypesProvider.overrideWith((ref) async => buildCatalog()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const InitialSetupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final label = tester.widget<Text>(find.text('Makanan'));
    final color = label.style?.color;
    expect(color, isNotNull);
    expect(
      contrastRatio(color!, AppColors.surfaceMuted),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('katalog gagal dimuat tetap dapat menyimpan', (tester) async {
    final notifier = FakeBusinessOnboardingNotifier(
      buildOnboarding(step: BusinessSetupStep.needsInitialSync),
    );
    await _pump(tester, notifier: notifier, catalogError: true);
    await _save(tester);

    expect(notifier.settingsSaves, 1);
    expect(find.text('layar-persiapan'), findsOneWidget);
  });
}
