import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/registers/widgets/register_form_dialog.dart';
import 'package:etoong/features/registers/widgets/register_status_dialog.dart';
import 'package:etoong/models/register.dart';

Register testRegister({bool active = true, bool openShift = false}) {
  return Register(
    id: 'register-a',
    storeId: 'store-a',
    code: 'REG-01',
    name: 'Kasir Utama',
    isActive: active,
    activeShiftId: openShift ? 'shift-open' : null,
  );
}

Future<void> pumpDialog(
  WidgetTester tester,
  Widget dialog, {
  Size size = const Size(393, 852),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: dialog),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('form register memvalidasi field dan mengirim nilai bersih', (
    tester,
  ) async {
    String? submittedCode;
    String? submittedName;
    await pumpDialog(
      tester,
      RegisterFormDialog(
        onSubmit: ({required code, required name}) async {
          submittedCode = code;
          submittedName = name;
          return null;
        },
      ),
    );

    await tester.tap(find.text('Simpan register'));
    await tester.pump();
    expect(find.text('Kode register wajib diisi'), findsOneWidget);
    expect(find.text('Nama register wajib diisi'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kode register'),
      ' reg-02 ',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama register'),
      ' Kasir Belakang ',
    );
    await tester.tap(find.text('Simpan register'));
    await tester.pumpAndSettle();

    expect(submittedCode, 'REG-02');
    expect(submittedName, 'Kasir Belakang');
  });

  testWidgets('form register aman pada ponsel sempit dan text scale besar', (
    tester,
  ) async {
    await pumpDialog(
      tester,
      RegisterFormDialog(
        onSubmit: ({required code, required name}) async => null,
      ),
      size: const Size(320, 640),
      textScale: 1.5,
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan register'));

    expect(find.text('Simpan register'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nonaktifkan register mewajibkan alasan', (tester) async {
    var submitted = false;
    await pumpDialog(
      tester,
      RegisterStatusDialog(
        register: testRegister(),
        onSubmit: ({required isActive, reason}) async {
          submitted = true;
          return null;
        },
      ),
    );

    await tester.tap(find.text('Nonaktifkan'));
    await tester.pump();

    expect(find.text('Alasan wajib diisi'), findsOneWidget);
    expect(submitted, isFalse);
  });

  testWidgets('shift terbuka menutup jalur deaktivasi', (tester) async {
    await pumpDialog(
      tester,
      RegisterStatusDialog(
        register: testRegister(openShift: true),
        onSubmit: ({required isActive, reason}) async => null,
      ),
    );

    expect(find.textContaining('kasir masih terbuka'), findsOneWidget);
    expect(find.text('Nonaktifkan'), findsNothing);
    expect(find.text('Tutup'), findsOneWidget);
  });
}
