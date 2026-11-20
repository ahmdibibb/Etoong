import 'dart:async';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/settings/sheets/bank_account_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _FakeSettings extends SettingsNotifier {
  _FakeSettings({this.succeed = true, this.gate});

  final bool succeed;
  final Completer<bool>? gate;

  @override
  SettingsState build() => SettingsState(
    storeName: 'Toko A',
    storeAddress: '',
    storePhone: '',
    taxEnabled: false,
    taxName: 'PPN',
    taxRate: 11,
    receiptType: 'Pembayaran',
  );

  @override
  Future<bool> updateBankAccount({
    String? bankName,
    String? bankAccount,
    String? bankAccountHolder,
  }) async {
    if (gate != null) return gate!.future;
    if (!succeed) return false;
    state = state.copyWith(
      bankName: bankName,
      bankAccount: bankAccount,
      bankAccountHolder: bankAccountHolder,
    );
    return true;
  }
}

Future<void> _open(WidgetTester tester, SettingsNotifier notifier) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [settingsProvider.overrideWith(() => notifier)],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => BankAccountSheet.show(context),
              child: const Text('Buka'),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('simpan berhasil menutup sheet dan menampilkan konfirmasi', (
    tester,
  ) async {
    await _open(tester, _FakeSettings());

    expect(find.text('Rekening Transfer'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'BCA');
    await tester.enterText(find.byType(TextField).at(1), '1234567890');
    await tester.enterText(find.byType(TextField).at(2), 'ETOONG JAYA');

    await tester.tap(find.text('Simpan Rekening'));
    await tester.pumpAndSettle();

    expect(find.text('Rekening Transfer'), findsNothing);
    expect(find.text('Rekening transfer berhasil disimpan.'), findsOneWidget);
  });

  testWidgets('simpan gagal tetap membuka sheet dan menampilkan galat', (
    tester,
  ) async {
    await _open(tester, _FakeSettings(succeed: false));

    await tester.tap(find.text('Simpan Rekening'));
    await tester.pumpAndSettle();

    expect(find.text('Rekening Transfer'), findsOneWidget);
    expect(
      find.text('Gagal menyimpan ke server. Periksa koneksi lalu coba lagi.'),
      findsOneWidget,
    );
    expect(find.text('Rekening transfer berhasil disimpan.'), findsNothing);
  });

  testWidgets('tombol nonaktif selama penyimpanan berjalan', (tester) async {
    final gate = Completer<bool>();
    await _open(tester, _FakeSettings(gate: gate));

    await tester.tap(find.text('Simpan Rekening'));
    await tester.pump();

    final button = tester.widget<ElevatedButton>(
      find.ancestor(
        of: find.text('Menyimpan...'),
        matching: find.byType(ElevatedButton),
      ),
    );
    expect(button.onPressed, isNull);

    gate.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Rekening Transfer'), findsNothing);
  });
}
