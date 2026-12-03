import 'dart:io';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/branches/screens/branch_create_wizard_screen.dart';
import 'package:etoong/widgets/hamburger_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../features/branches/branch_create_wizard_screen_test.dart';
import '../features/branches/branch_management_screen_test.dart' as management;

const _screenshots = bool.fromEnvironment('BRANCH_WIZARD_SCREENSHOTS');
const _font = String.fromEnvironment('BRANCH_WIZARD_SCREENSHOT_FONT');
const _viewports = [
  ('HP portrait', Size(320, 640)),
  ('HP landscape', Size(640, 320)),
  ('tablet portrait', Size(800, 1280)),
  ('tablet landscape', Size(1280, 800)),
];

void _target(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder: lebar');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder: tinggi');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_screenshots && _font.isNotEmpty) {
      final bytes = await File(_font).readAsBytes();
      await (FontLoader(
        'WizardEvidence',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });

  testWidgets(
    'picker provinsi dan kota tetap muat saat keyboard tampil di HP landscape',
    (tester) async {
      final harness = WizardTestHarness();
      await harness.open(tester, size: const Size(640, 320), scale: 2);
      await pressWizardText(tester, 'Provinsi');
      tester.view.viewInsets = const FakeViewPadding(bottom: 210);
      await tester.pumpAndSettle();
      expect(find.text('Pilih provinsi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await pressWizardText(tester, 'Jawa Barat');
      await pressWizardText(tester, 'Kota atau kabupaten');
      tester.view.viewInsets = const FakeViewPadding(bottom: 210);
      await tester.pumpAndSettle();
      expect(find.text('Pilih kota atau kabupaten'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (device, size) in _viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final (index, title) in [
        (0, 'Info outlet'),
        (1, 'Pengaturan dan katalog'),
        (2, 'Karyawan'),
        (3, 'Ringkasan'),
      ]) {
        testWidgets('$title, $device, skala $scale', (tester) async {
          final theme = AppTheme.lightTheme;
          final harness = WizardTestHarness()..copyFails = true;
          await harness.open(
            tester,
            size: size,
            scale: scale,
            theme: _screenshots && _font.isNotEmpty
                ? theme.copyWith(
                    textTheme: theme.textTheme.apply(
                      fontFamily: 'WizardEvidence',
                    ),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                      style: theme.outlinedButtonTheme.style?.copyWith(
                        textStyle: WidgetStatePropertyAll(
                          theme.textTheme.labelLarge?.copyWith(
                            fontFamily: 'WizardEvidence',
                          ),
                        ),
                      ),
                    ),
                  )
                : theme,
          );
          await enterOutletName(tester);
          if (index > 0) await pressWizardText(tester, 'Lanjut');
          if (index > 1) await pressWizardText(tester, 'Lanjut');
          if (index > 2) {
            await pressWizardText(tester, 'Dewi');
            await pressWizardText(tester, 'Buat outlet');
          }
          final screen = find.byType(BranchCreateWizardScreen);
          final tablet = size.shortestSide >= 600;
          expect(find.byType(Dialog), tablet ? findsOneWidget : findsNothing);
          expect(tester.getSize(screen).width, tablet ? 720 : size.width);
          expect(
            find.descendant(of: screen, matching: find.text(title)),
            findsOneWidget,
          );
          _target(tester, find.byTooltip('Tutup wizard'));

          final labels = switch (index) {
            0 => ['Lanjut', 'Jenis usaha', 'Provinsi', 'Kota atau kabupaten'],
            1 => ['Lanjut', 'Kembali', 'Cabang sumber'],
            2 => ['Kembali', 'Buat outlet'],
            _ => ['Coba lagi', 'Selesai', 'Pasang tablet'],
          };
          for (final label in labels) {
            final control = find.ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            );
            _target(tester, control);
            await tester.ensureVisible(control);
            await tester.pumpAndSettle();
            expect(control.hitTestable(), findsOneWidget);
          }
          for (final type in [
            TextFormField,
            SwitchListTile,
            RadioListTile<bool>,
            CheckboxListTile,
          ]) {
            final controls = find.byType(type);
            for (var i = 0; i < controls.evaluate().length; i++) {
              final control = controls.at(i);
              _target(tester, control);
              await tester.ensureVisible(control);
              await tester.pumpAndSettle();
              expect(control.hitTestable(), findsOneWidget);
            }
          }
          expect(tester.takeException(), isNull);

          if (_screenshots &&
              scale == 1 &&
              size.width < size.height &&
              (index == 1 || index == 3)) {
            final scroll = find.descendant(
              of: screen,
              matching: find.byType(SingleChildScrollView),
            );
            tester.widget<SingleChildScrollView>(scroll).controller!.jumpTo(0);
            await tester.pumpAndSettle();
            final suffix = tablet ? 'tablet' : 'hp';
            final name = index == 1 ? 'pengaturan-katalog' : 'ringkasan-outlet';
            await expectLater(
              find.byKey(const ValueKey('wizard-screenshot')),
              matchesGoldenFile(
                '../../.dart_tool/branch-wizard-screenshots/$name-$suffix.png',
              ),
            );
          }
        });
      }

      testWidgets('daftar cabang, $device, skala $scale', (tester) async {
        await management.pumpScreen(
          tester,
          notifier: management.DataBranchesNotifier.new,
          size: size,
          textScale: scale,
        );
        if (size.shortestSide < 600) {
          _target(tester, find.byType(AppHamburgerButton));
        } else {
          expect(find.byType(AppHamburgerButton), findsNothing);
        }
        final create = find.widgetWithText(FilledButton, 'Buat cabang');
        await tester.scrollUntilVisible(
          create,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        _target(tester, create);
        expect(create.hitTestable(), findsOneWidget);
        // U11: Pemilik di ruang kerja pusat mengelola cabang via Buat cabang, Ubah,
        // dan Nonaktifkan/Aktifkan tanpa tombol "Gunakan cabang".
        expect(find.text('Gunakan cabang'), findsNothing);
        for (final button in [
          find.widgetWithText(OutlinedButton, 'Ubah').first,
          find.widgetWithText(OutlinedButton, 'Ubah').last,
          find.widgetWithText(OutlinedButton, 'Nonaktifkan').first,
          find.widgetWithText(OutlinedButton, 'Nonaktifkan').last,
        ]) {
          _target(tester, button);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
