import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/features/employees/widgets/team_member_tile.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/utils/adaptive_modal.dart';
import 'package:etoong/widgets/sheet_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: 'owner', permissions: {Perm.staffManage});
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => [
    Branch.fromJson({'id': 'branch', 'name': 'Cabang dengan Nama Panjang'}),
  ];
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => [
    TeamMember.fromJson({
      'employee_id': 'employee',
      'user_id': 'another-user',
      'name': 'Karyawan dengan Nama Panjang',
      'role': 'staff',
      'branch_names': ['Cabang dengan Nama Panjang', 'Kantor Pusat'],
      'is_active': true,
      'status': 'must_change_pin',
      'is_internal': true,
      'has_account': true,
      'position': 'Penanggung Jawab Operasional Gudang dan Pengiriman',
      'employee_number': 'ABCDEFGHIJ1234567890',
      'home_store_id': 'branch',
      'branch_ids': ['branch', 'other'],
    }),
    TeamMember.fromJson({
      'employee_id': 'other-member',
      'name': 'Karyawan Kedua',
      'role': 'cashier',
      'home_store_id': 'branch',
      'is_active': true,
    }),
  ];
}

const _fab = Key('team-add');
const _submit = Key('team-form-submit');
const _menu = 'Aksi Karyawan dengan Nama Panjang';

Future<void> _open(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _target(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const sizes = {
    'ponsel potret': Size(360, 800),
    'ponsel PO': Size(393, 851),
    'ponsel lanskap': Size(800, 360),
    'tablet potret': Size(800, 1280),
    'tablet kecil': Size(1024, 720),
    'tablet lanskap': Size(1280, 800),
  };
  for (final MapEntry(key: device, value: size) in sizes.entries) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      if (size.width != 800) {
        testWidgets('UI-5 form $device skala $scale, inline dan sticky', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    return TextButton(
                      onPressed: () => showAdaptiveSheet<void>(
                        context: context,
                        builder: (_) => const TeamMemberForm(
                          title: 'Tambah Karyawan',
                          submitLabel: 'Buat',
                          branches: {'branch': 'Utama'},
                          actorRole: 'manager',
                          initialStoreId: 'branch',
                        ),
                      ),
                      child: const Text('Buka form'),
                    );
                  },
                ),
              ),
            ),
          );
          await _open(tester, find.text('Buka form'));
          final name = find.byKey(const Key('team-form-name'));
          final email = find.byKey(const Key('team-form-contact-email'));
          final submit = find.byKey(_submit);
          final formHeight = tester.getSize(find.byType(SheetSurface)).height;
          final initialSubmit = tester.getRect(submit);
          await _open(tester, email);
          expect(tester.getRect(submit), initialSubmit);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(submit).bottom,
            lessThanOrEqualTo(size.height - 280),
          );
          expect(submit.hitTestable(), findsOneWidget);
          expect(email.hitTestable(), findsOneWidget);
          expect(formHeight, lessThanOrEqualTo(size.height * .9));
          await tester.tap(submit);
          await tester.pumpAndSettle();
          final editor = find.descendant(
            of: name,
            matching: find.byType(EditableText),
          );
          expect(
            tester.widget<EditableText>(editor).focusNode.hasFocus,
            isTrue,
          );
          expect(editor.hitTestable(), findsOneWidget);
          expect(
            find.descendant(
              of: name,
              matching: find.text('Nama karyawan wajib diisi'),
            ),
            findsOneWidget,
          );
          expect(find.byKey(const Key('team-form-error')), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
      testWidgets('daftar dan form detail $device pada skala $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUserIdProvider.overrideWithValue('actor'),
              storeAccessProvider.overrideWith(_Access.new),
              teamListProvider.overrideWith(_Team.new),
              branchesProvider.overrideWith(_Branches.new),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const TeamScreen(),
            ),
          ),
        );
        ProviderScope.containerOf(
          tester.element(find.byType(TeamScreen)),
          listen: false,
        ).read(branchesProvider);
        await tester.pumpAndSettle();

        expect(find.text('NIP ABCDEFGHIJ1234567890'), findsOneWidget);
        expect(
          find.text('Penanggung Jawab Operasional Gudang dan Pengiriman'),
          findsOneWidget,
        );
        final menu = find.byTooltip(_menu);
        _target(tester, menu);
        _target(tester, find.byKey(_fab));
        _target(tester, find.byKey(const Key('team-filter-all')));
        expect(tester.takeException(), isNull, reason: 'daftar');
        if (size.width != 800) {
          final outlet = tester.getRect(
            find.byKey(const Key('team-outlet-filter')),
          );
          final search = tester.getRect(
            find.byKey(const Key('team-search-input')),
          );
          if (size.width < 420 || scale >= 1.3) {
            expect(search.top, greaterThan(outlet.bottom));
            expect(search.width, outlet.width);
          } else {
            expect(search.left, greaterThan(outlet.right));
          }
          final chips = find.byType(ChoiceChip);
          final chipRects = [
            for (var i = 0; i < 5; i++) tester.getRect(chips.at(i)),
          ];
          expect(chipRects.map((r) => r.center.dy).toSet(), hasLength(1));
          for (var i = 1; i < chipRects.length; i++) {
            expect(chipRects[i].left - chipRects[i - 1].right, 8);
            _target(tester, chips.at(i));
          }
          expect(tester.widget<ChoiceChip>(chips.first).showCheckmark, isTrue);
          final tiles = find.byType(TeamMemberTile);
          if (size.width < 600) {
            expect(
              tester.getRect(tiles.at(1)).top -
                  tester.getRect(tiles.first).bottom,
              12,
            );
          }
          expect(find.text('Juga di: Kantor Pusat'), findsOneWidget);
        }

        for (final edit in [true, false]) {
          if (edit) {
            if (menu.hitTestable().evaluate().isEmpty) {
              await tester.drag(
                find.byType(RefreshIndicator),
                const Offset(0, -96),
              );
              await tester.pumpAndSettle();
            }
            await _open(tester, menu);
            _target(
              tester,
              find.widgetWithText(PopupMenuItem<String>, 'Ubah data'),
            );
            await _open(tester, find.text('Ubah data'));
          } else {
            await _open(tester, find.byKey(_fab));
            for (final control in ['role', 'origin', 'initial-pin']) {
              _target(tester, find.byKey(Key('team-form-$control')));
            }
          }
          expect(
            find.text('Anda akan diminta PIN Anda untuk konfirmasi.'),
            edit ? findsNothing : findsOneWidget,
          );
          for (final field in [
            if (!edit) 'name',
            'position',
            'phone',
            'employee-number',
            'contact-email',
          ]) {
            final input = find.byKey(Key('team-form-$field'));
            _target(tester, input);
            await _open(tester, input);
            final editable = find.descendant(
              of: input,
              matching: find.byType(EditableText),
            );
            expect(
              tester.widget<EditableText>(editable).focusNode.hasFocus,
              isTrue,
            );
            final keyboardHeight = size.height < 400 ? 152.0 : 280.0;
            tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
            await tester.pumpAndSettle();
            final editor = tester.getRect(editable);
            expect(editor.top, greaterThanOrEqualTo(0), reason: field);
            expect(
              editor.bottom,
              lessThanOrEqualTo(size.height - keyboardHeight),
              reason: field,
            );
            expect(editable.hitTestable(), findsOneWidget, reason: field);
            tester.view.resetViewInsets();
            await tester.pumpAndSettle();
          }
          _target(tester, find.byKey(_submit));
          expect(
            tester.takeException(),
            isNull,
            reason: edit ? 'ubah' : 'tambah',
          );
          final formContext = tester.element(find.byKey(_submit));
          Navigator.of(formContext).pop();
          await tester.pumpAndSettle();
        }
      });
    }
  }
}
