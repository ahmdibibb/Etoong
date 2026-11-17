import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: {Perm.staffManage});
}

class _MembersNotifier extends StoreMembersNotifier {
  _MembersNotifier(this.members);

  final List<StoreMember> members;

  @override
  Future<List<StoreMember>> build() async => members;
}

StoreMember _member(String userId, String role, {bool active = true}) {
  return StoreMember(
    storeId: 'store-1',
    userId: userId,
    role: role,
    isActive: active,
    createdAt: DateTime.utc(2026, 1, 1),
    fullName: userId,
    email: '$userId@example.com',
  );
}

final _members = [
  _member('owner', StoreRole.owner),
  _member('manager', StoreRole.manager),
  _member('cashier', StoreRole.cashier),
  _member('warehouse', StoreRole.warehouse),
  _member('staff', StoreRole.staff),
  _member('inactive', StoreRole.cashier, active: false),
  _member('me-owner', StoreRole.owner),
  _member('me-manager', StoreRole.manager),
];

Future<void> _pump(
  WidgetTester tester, {
  required String role,
  required String currentUserId,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      storeAccessProvider.overrideWith(() => _AccessNotifier(role)),
      storeMembersProvider.overrideWith(() => _MembersNotifier(_members)),
      currentUserIdProvider.overrideWithValue(currentUserId),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ManageAccessScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'Owner dapat mengubah semua anggota aktif kecuali Owner dan diri',
    (tester) async {
      await _pump(tester, role: StoreRole.owner, currentUserId: 'me-owner');

      expect(find.byKey(const ValueKey('member-menu-manager')), findsOneWidget);
      expect(find.byKey(const ValueKey('member-menu-cashier')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('member-menu-warehouse')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('member-menu-staff')), findsOneWidget);
      expect(find.byKey(const ValueKey('member-menu-owner')), findsNothing);
      expect(find.byKey(const ValueKey('member-menu-me-owner')), findsNothing);
      expect(find.byKey(const ValueKey('member-menu-inactive')), findsNothing);
      expect(
        find.text('Akun Pemilik tidak dapat diubah dari layar ini.'),
        findsOneWidget,
      );
      expect(
        find.text('Anda tidak dapat mengubah akses sendiri.'),
        findsOneWidget,
      );
      expect(find.text('Akses anggota ini sudah nonaktif.'), findsOneWidget);
    },
  );

  testWidgets('Manajer hanya dapat mengubah Kasir, Gudang, dan Staf', (
    tester,
  ) async {
    await _pump(tester, role: StoreRole.manager, currentUserId: 'me-manager');

    expect(find.byKey(const ValueKey('member-menu-cashier')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-menu-warehouse')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-menu-staff')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-menu-manager')), findsNothing);
    expect(find.byKey(const ValueKey('member-menu-owner')), findsNothing);
    expect(find.byKey(const ValueKey('member-menu-me-manager')), findsNothing);
    expect(find.byKey(const ValueKey('member-menu-inactive')), findsNothing);
    expect(
      find.text('Hanya Pemilik yang dapat mengubah Manajer.'),
      findsOneWidget,
    );
    expect(
      find.text('Anda tidak dapat mengubah akses sendiri.'),
      findsOneWidget,
    );
    expect(find.text('Akses anggota ini sudah nonaktif.'), findsOneWidget);
  });
}
