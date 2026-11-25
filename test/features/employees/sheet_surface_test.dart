import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/employees/widgets/pin_pad_sheet.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/utils/adaptive_modal.dart';
import 'package:etoong/widgets/sheet_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> _open(
  WidgetTester tester, {
  required Size size,
  required Future<void> Function(BuildContext context) open,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('buka'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
}

void _expectOnSurface(WidgetTester tester, String text) {
  // showAdaptiveSheet memakai latar transparan. Tanpa latar sendiri, isi sheet
  // tampil melayang di atas lapisan gelap dan teksnya hampir tak terbaca.
  final surface = find.ancestor(
    of: find.text(text),
    matching: find.byType(SheetSurface),
  );
  expect(
    surface,
    findsOneWidget,
    reason: '"$text" harus berada di SheetSurface',
  );
  final material = tester.widget<Material>(
    find.descendant(of: surface, matching: find.byType(Material)).first,
  );
  expect(material.color, AppColors.surface);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final (label, size) in [
    ('ponsel', const Size(390, 844)),
    ('tablet', const Size(1024, 768)),
  ]) {
    testWidgets('form tambah karyawan punya latar sendiri di $label', (
      tester,
    ) async {
      await _open(
        tester,
        size: size,
        open: (context) => showAdaptiveSheet<void>(
          context: context,
          builder: (_) => const TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: {'cabang-1': 'Pusat'},
            actorRole: 'owner',
          ),
        ),
      );

      _expectOnSurface(tester, 'Tambah Karyawan');
      expect(find.text('PIN awal: 123456'), findsOneWidget);
      expect(find.text('Pakai PIN lain'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sheet PIN punya latar sendiri di $label', (tester) async {
      await _open(
        tester,
        size: size,
        open: (context) async {
          await showPinPadSheet(context: context, title: 'PIN Anda');
        },
      );

      _expectOnSurface(tester, 'PIN Anda');
      expect(tester.takeException(), isNull);
    });
  }
}
