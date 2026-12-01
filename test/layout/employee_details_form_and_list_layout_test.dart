import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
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
    'ponsel lanskap': Size(800, 360),
    'tablet potret': Size(800, 1280),
    'tablet lanskap': Size(1280, 800),
  };
  for (final MapEntry(key: device, value: size) in sizes.entries) {
    for (final scale in [1.0, 1.5, 2.0]) {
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
            for (final control in [
              'role',
              'branch-branch',
              'initial-pin',
            ]) {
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
