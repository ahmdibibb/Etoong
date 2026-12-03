import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/screens/settings/widgets/setting_group_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Outlet Jalan Kemang Raya Selatan Nomor 128',
    isLoaded: true,
  );
}

class _AccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: StoreRole.owner,
    permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
  );
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-a',
      organizationName: 'Kopi Nusantara Sejahtera Mandiri Utama',
      name: 'Outlet Jalan Kemang Raya Selatan Nomor 128',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  const viewports = [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ];

  for (final workspace in [OwnerWorkspace.pusat, OwnerWorkspace.outlet]) {
    for (final size in viewports) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          'F3-1 Settings ${workspace.name} ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final container = ProviderContainer(
              retry: (_, _) => null,
              overrides: [
                currentUserProvider.overrideWithValue(null),
                branchesProvider.overrideWith(_BranchesNotifier.new),
                cartProvider.overrideWith(_CartNotifier.new),
                settingsProvider.overrideWith(_SettingsNotifier.new),
                teamListProvider.overrideWith(_TeamNotifier.new),
                storeAccessProvider.overrideWith(_AccessNotifier.new),
                registerManagementProvider.overrideWith(_RegistersNotifier.new),
                profileProvider.overrideWith(
                  (_) async => Profile(
                    id: 'user-a',
                    fullName: 'Pemilik Usaha Panjang',
                    email: 'pemilik@example.com',
                    storeId: 'store-a',
                    createdAt: DateTime.utc(2026, 1, 1),
                  ),
                ),
              ],
            );
            addTearDown(container.dispose);
            if (workspace == OwnerWorkspace.outlet) {
              container.read(workspaceProvider.notifier).enterOutlet();
            }

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                  home: const SettingsScreen(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            if (size.shortestSide >= 600) {
              // U2-3: tablet menampilkan grid 2 kolom dan kartu Akun & Sesi tidak melebar penuh sendirian.
              final cards = find.byType(SettingGroupCard);
              expect(cards, findsAtLeastNWidgets(2));
              final firstRect = tester.getRect(cards.at(0));
              final secondRect = tester.getRect(cards.at(1));
              expect((firstRect.top - secondRect.top).abs(), lessThan(2));
              final accountCard = find.ancestor(
                of: find.text('AKUN & SESI'),
                matching: find.byType(SettingGroupCard),
              );
              expect(
                tester.getSize(accountCard).width,
                lessThan(size.width * 0.6),
              );
            }
            if (size.shortestSide < 600) {
              _expectTarget(tester, find.byTooltip('Buka menu'));
            } else {
              expect(find.byTooltip('Buka menu'), findsNothing);
            }
            if (workspace == OwnerWorkspace.pusat) {
              final tile = find.text('Nama usaha');
              await tester.ensureVisible(tile);
              _expectTarget(tester, find.ancestor(of: tile, matching: find.byType(InkWell)));
              await tester.tap(tile);
              await tester.pumpAndSettle();
              _expectTarget(tester, find.widgetWithText(TextButton, 'Batal'));
              _expectTarget(tester, find.widgetWithText(FilledButton, 'Simpan'));
              expect(tester.takeException(), isNull);
            } else {
              expect(
                find.textContaining('Outlet Jalan Kemang Raya Selatan Nomor 128'),
                findsWidgets,
              );
            }
          },
        );
      }
    }
  }
}
