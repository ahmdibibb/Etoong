import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-a',
      organizationName: 'Kopi Nusantara',
      name: 'Outlet Kemang Raya dengan Nama yang Sangat Panjang Sekali',
      address: 'Jl. Kemang Raya No. 123, Jakarta Selatan',
      city: 'Kota Jakarta Selatan',
      province: 'Provinsi Daerah Khusus Ibukota Jakarta',
      phone: '021-555-0101',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
    Branch(
      id: 'store-b',
      organizationId: 'org-a',
      organizationName: 'Kopi Nusantara',
      name: 'Outlet Menteng Nonaktif',
      address: 'Jl. Menteng No. 45',
      city: 'Kota Administrasi Jakarta Pusat',
      province: 'Provinsi Daerah Khusus Ibukota Jakarta',
      phone: '021-555-0202',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: false,
      role: 'owner',
      isCurrent: false,
      canManage: true,
    ),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'store-a', isLoaded: true);
}

class _Cart extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const viewports = [
    Size(360, 800),
    Size(393, 851),
    Size(1024, 720),
    Size(1280, 800),
  ];

  for (final size in viewports) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets(
        'F3-3 Cabang pusat ${size.width.toInt()}x${size.height.toInt()} skala $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                deviceTokenProvider.overrideWith((_) async => null),
                currentRoleProvider.overrideWithValue(StoreRole.owner),
                branchesProvider.overrideWith(_Branches.new),
                organizationBranchesProvider.overrideWith(
                  (ref) => ref.watch(branchesProvider.future),
                ),
                cartProvider.overrideWith(_Cart.new),
                currentUserIdProvider.overrideWithValue('owner'),
                settingsProvider.overrideWith(_Settings.new),
                teamListProvider.overrideWith(_Team.new),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const BranchManagementScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Cabang aktif'), findsNothing);
          expect(find.text('Aktif saat ini'), findsNothing);
          expect(find.text('Gunakan cabang'), findsNothing);
          expect(find.text('Aktif'), findsOneWidget);
          expect(find.text('Nonaktif'), findsOneWidget);

          final create = find.widgetWithText(FilledButton, 'Buat cabang');
          final edit = find.widgetWithText(OutlinedButton, 'Ubah').first;
          final menu = find.byType(PopupMenuButton<String>).first;
          final activate = find.widgetWithText(OutlinedButton, 'Aktifkan');

          for (final target in [create, edit, menu, activate]) {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            _expectTarget(tester, target);
          }

          await tester.ensureVisible(menu);
          await tester.pumpAndSettle();
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Nonaktifkan').last);
          await tester.pumpAndSettle();
          _expectTarget(tester, find.widgetWithText(TextButton, 'Batal'));
          _expectTarget(
            tester,
            find.widgetWithText(FilledButton, 'Nonaktifkan'),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
