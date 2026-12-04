import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/widgets/anchored_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _branches = <String, String>{
  'b1': 'Cabang Utama',
  'b2': 'Cabang Utara',
  'b3': 'Cabang Selatan',
  'b4': 'Cabang Barat',
  'b5': 'Cabang Timur',
};

void _target(WidgetTester tester, Finder finder, {required String reason}) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$reason (lebar)');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$reason (tinggi)');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const devices = <String, Map<String, Size>>{
    'HP': {'portrait': Size(360, 800), 'landscape': Size(800, 360)},
    'Tablet': {'portrait': Size(800, 1280), 'landscape': Size(1280, 800)},
  };
  const scales = <double>[1.0, 1.5, 2.0];
  const branchCounts = <int>[1, 2, 5];

  var combinations = 0;

  for (final count in branchCounts) {
    for (final deviceEntry in devices.entries) {
      for (final orientEntry in deviceEntry.value.entries) {
        for (final scale in scales) {
          combinations++;
          final label =
              'Kasir $count cabang | ${deviceEntry.key} ${orientEntry.key} '
              '(${orientEntry.value.width.toInt()}x${orientEntry.value.height.toInt()}) '
              'skala $scale';
          testWidgets(label, (tester) async {
            tester.view.physicalSize = orientEntry.value;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final overflows = <FlutterErrorDetails>[];
            final previousOnError = FlutterError.onError;
            FlutterError.onError = (details) {
              if (details.exceptionAsString().contains('overflowed')) {
                overflows.add(details);
              } else {
                previousOnError?.call(details);
              }
            };
            addTearDown(() => FlutterError.onError = previousOnError);

            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const Scaffold(
                  body: TeamMemberForm(
                    title: 'Tambah Karyawan',
                    submitLabel: 'Buat',
                    branches: _branches,
                    actorRole: 'owner',
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            // Pilih peran Kasir.
            final roleDropdown = find.byKey(const Key('team-form-role'));
            await tester.ensureVisible(roleDropdown);
            await tester.pumpAndSettle();
            _target(tester, roleDropdown, reason: 'dropdown peran');
            await tester.tap(roleDropdown);
            await tester.pumpAndSettle();
            await tester.tap(find.text('Kasir').last);
            await tester.pumpAndSettle();

            // Satu outlet asal, kemudian N-1 outlet tambahan.
            final origin = find.byType(AnchoredSelect<String>);
            final trigger = find.descendant(
              of: origin,
              matching: find.byKey(const ValueKey('anchored-select-trigger')),
            );
            await tester.ensureVisible(trigger);
            await tester.pumpAndSettle();
            _target(tester, trigger, reason: 'outlet asal');
            await tester.tap(trigger);
            await tester.pumpAndSettle();
            await tester.tap(
              find.widgetWithText(MenuItemButton, 'Cabang Utama'),
            );
            await tester.pumpAndSettle();
            expect(tester.widget<AnchoredSelect<String>>(origin).value, 'b1');
            expect(find.byKey(const Key('team-form-branch-b1')), findsNothing);
            for (final id in _branches.keys.skip(1).take(count - 1)) {
              final chip = find.byKey(Key('team-form-branch-$id'));
              await tester.ensureVisible(chip);
              await tester.pumpAndSettle();
              _target(tester, chip, reason: 'chip cabang $id');
              await tester.tap(chip);
              await tester.pumpAndSettle();
              expect(
                tester.widget<FilterChip>(chip).selected,
                isTrue,
                reason: 'Chip cabang $id harus terpilih untuk Kasir',
              );
            }

            // Pastikan semua chip terbungkus rapi dalam lebar form.
            final wrapFinder = find.ancestor(
              of: find.byKey(const Key('team-form-branch-b2')),
              matching: find.byType(Wrap),
            );
            final wrapRect = tester.getRect(wrapFinder);
            for (final id in _branches.keys.skip(1)) {
              final chipRect = tester.getRect(
                find.byKey(Key('team-form-branch-$id')),
              );
              expect(
                chipRect.left,
                greaterThanOrEqualTo(wrapRect.left - 0.5),
                reason: 'Chip $id keluar di kiri Wrap',
              );
              expect(
                chipRect.right,
                lessThanOrEqualTo(wrapRect.right + 0.5),
                reason: 'Chip $id keluar di kanan Wrap',
              );
            }

            // Teks bantu di bawah pilihan cabang terlihat dan target tombol >=48dp.
            final helper = find.byKey(const Key('team-form-branch-helper'));
            await tester.ensureVisible(helper);
            await tester.pumpAndSettle();
            expect(
              find.text('Satu PIN berlaku di semua outlet yang dipilih.'),
              findsOneWidget,
            );
            final submit = find.byKey(const Key('team-form-submit'));
            await tester.ensureVisible(submit);
            await tester.pumpAndSettle();
            _target(tester, submit, reason: 'tombol simpan');

            expect(
              overflows.map((d) => d.toString()),
              isEmpty,
              reason: 'Tidak boleh ada overflow ($label)',
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }

  test('jumlah kombinasi uji layout form Kasir multi-cabang tepat 36', () {
    expect(combinations, 36);
  });
}
