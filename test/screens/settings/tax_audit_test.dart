import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/settings/tax_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeSettings extends SettingsNotifier {
  _FakeSettings({this.lastUpdated = '', this.lastUpdatedBy = ''});

  final String lastUpdated;
  final String lastUpdatedBy;

  @override
  SettingsState build() => SettingsState(
    storeName: 'Toko A',
    storeAddress: '',
    storePhone: '',
    taxEnabled: false,
    taxName: 'PPN',
    taxRate: 11,
    receiptType: 'Pembayaran',
    taxLastUpdated: lastUpdated,
    taxLastUpdatedBy: lastUpdatedBy,
  );

  @override
  Future<bool> updateSettings(SettingsState newState) async {
    state = newState.copyWith(isLoaded: true);
    return true;
  }
}

class _Access extends StoreAccessNotifier {
  _Access(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async => StoreAccess(role: role, permissions: {});
}

Future<void> _pump(
  WidgetTester tester, {
  required String role,
  String name = 'Budi',
  String lastUpdated = '',
  String lastUpdatedBy = '',
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsProvider.overrideWith(
          () => _FakeSettings(
            lastUpdated: lastUpdated,
            lastUpdatedBy: lastUpdatedBy,
          ),
        ),
        storeAccessProvider.overrideWith(() => _Access(role)),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: 'user-a',
            fullName: name,
            email: 'user@example.com',
            storeId: 'store-a',
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const TaxSettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  // Layar ini membaca profil dan peran saat menyimpan, bukan saat build.
  // Tunggu keduanya selesai supaya kasus peran di bawah menguji pemetaan,
  // bukan keadaan "masih memuat".
  final container = ProviderScope.containerOf(
    tester.element(find.byType(TaxSettingsScreen)),
  );
  await container.read(profileProvider.future);
  await container.read(storeAccessProvider.future);
  await tester.pumpAndSettle();
}

/// Menekan switch pajak supaya layar menulis teks audit baru.
Future<void> _toggleTax(WidgetTester tester) async {
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('judul audit menyebut perangkat, bukan jejak server', (
    tester,
  ) async {
    await _pump(tester, role: StoreRole.owner);

    expect(find.text('Terakhir diubah di perangkat ini'), findsOneWidget);
    expect(find.text('Terakhir diubah oleh:'), findsNothing);
  });

  testWidgets('teks waktu kosong menjadi Belum pernah diubah', (tester) async {
    await _pump(tester, role: StoreRole.owner);

    expect(find.text('Belum pernah diubah'), findsOneWidget);
  });

  testWidgets('peran owner menjadi Pemilik', (tester) async {
    await _pump(tester, role: StoreRole.owner);
    await _toggleTax(tester);

    expect(find.text('Budi - Pemilik'), findsOneWidget);
    expect(find.text('Belum pernah diubah'), findsNothing);
  });

  testWidgets('peran manager menjadi Manajer', (tester) async {
    await _pump(tester, role: StoreRole.manager);
    await _toggleTax(tester);

    expect(find.text('Budi - Manajer'), findsOneWidget);
  });

  testWidgets('peran kosong menjadi Pengguna, bukan Pemilik', (tester) async {
    await _pump(tester, role: '');
    await _toggleTax(tester);

    expect(find.text('Budi - Pengguna'), findsOneWidget);
    expect(find.textContaining('Pemilik'), findsNothing);
  });

  testWidgets('peran tak dikenal menjadi Pengguna, bukan Pemilik', (
    tester,
  ) async {
    await _pump(tester, role: 'supervisor');
    await _toggleTax(tester);

    expect(find.text('Budi - Pengguna'), findsOneWidget);
    expect(find.textContaining('Pemilik'), findsNothing);
  });

  testWidgets('nama kosong tidak menghasilkan tanda hubung ganda', (
    tester,
  ) async {
    await _pump(tester, role: StoreRole.manager, name: '  ');
    await _toggleTax(tester);

    expect(find.text('Pengguna - Manajer'), findsOneWidget);
  });
}
