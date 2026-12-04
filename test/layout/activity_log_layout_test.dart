import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/activity_log/screens/activity_log_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _LayoutRepo extends ActivityLogRepository {
  _LayoutRepo(this.rows, {this.fail = false});

  final List<ActivityLogEntry> rows;
  final bool fail;

  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) async {
    if (fail) throw StateError('layout error');
    return rows;
  }
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-1',
      organizationName: 'Usaha Nusantara',
      name: 'Cabang Pusat Jalan Merdeka Panjang',
      inventoryEnabled: true,
      isActive: true,
      role: StoreRole.owner,
      isCurrent: true,
      canManage: true,
    ),
    Branch(
      id: 'store-b',
      organizationId: 'org-1',
      organizationName: 'Usaha Nusantara',
      name: 'Cabang Barat',
      inventoryEnabled: true,
      isActive: true,
      role: StoreRole.owner,
      isCurrent: false,
      canManage: true,
    ),
  ];
}

Future<void> _pumpLayout(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required List<ActivityLogEntry> rows,
  bool fail = false,
  bool offline = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        activityLogRepositoryProvider.overrideWithValue(
          _LayoutRepo(rows, fail: fail),
        ),
        currentUserIdProvider.overrideWithValue('owner-1'),
        currentRoleProvider.overrideWithValue(StoreRole.owner),
        cashierModeProvider.overrideWithValue(false),
        isOfflineProvider.overrideWithValue(offline),
        canProvider(Perm.reportsView).overrideWithValue(true),
        canProvider(Perm.staffManage).overrideWithValue(false),
        branchesProvider.overrideWith(_BranchesNotifier.new),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ActivityLogScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  final now = DateTime.now().toUtc();
  final sampleRows = [
    ActivityLogEntry(
      id: '1',
      storeId: 'store-a',
      storeName: 'Cabang Pusat Jalan Merdeka Panjang',
      actorId: 'a1',
      actorName: 'Ratna Dewi Kusumawardani',
      action: 'shift.closed',
      detail: {
        'closing_cash': 1250000,
        'difference': -15000,
        'used_default_pin': true,
      },
      createdAt: now,
    ),
    ActivityLogEntry(
      id: '2',
      storeId: 'store-b',
      storeName: 'Cabang Barat',
      actorId: 'a2',
      actorName: 'Budi',
      action: 'device.registered',
      detail: {'name': 'Perangkat 2 · Kasir Depan'},
      createdAt: now.subtract(const Duration(days: 1)),
    ),
  ];

  const viewports = [
    Size(360, 800),
    Size(393, 851),
    Size(1024, 720),
    Size(1280, 800),
  ];
  const scales = [1.0, 1.3, 1.5, 2.0];
  final scenarios =
      <String, ({List<ActivityLogEntry> rows, bool fail, bool offline})>{
        'daftar dan filter': (rows: sampleRows, fail: false, offline: false),
        'kosong': (rows: const [], fail: false, offline: false),
        'galat': (rows: const [], fail: true, offline: false),
        'offline': (rows: const [], fail: false, offline: true),
      };

  for (final size in viewports) {
    for (final scale in scales) {
      for (final scenario in scenarios.entries) {
        testWidgets(
          'ActivityLog ${scenario.key} ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await _pumpLayout(
              tester,
              size: size,
              scale: scale,
              rows: scenario.value.rows,
              fail: scenario.value.fail,
              offline: scenario.value.offline,
            );

            expect(tester.takeException(), isNull);
            expect(find.text('Log Aktivitas'), findsOneWidget);
            if (scenario.key == 'daftar dan filter') {
              final branchTrigger = find.descendant(
                of: find.byKey(const ValueKey('activity-branch-filter')),
                matching: find.byKey(const ValueKey('anchored-select-trigger')),
              );
              await tester.tap(branchTrigger);
              await tester.pumpAndSettle();
              final option = find.widgetWithText(
                MenuItemButton,
                'Cabang Pusat Jalan Merdeka Panjang',
              );
              expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
              await tester.tap(option);
              await tester.pumpAndSettle();
              final actorTrigger = find.descendant(
                of: find.byKey(const ValueKey('activity-actor-filter')),
                matching: find.byKey(const ValueKey('anchored-select-trigger')),
              );
              await tester.tap(actorTrigger);
              await tester.pumpAndSettle();
              final person = find.widgetWithText(
                MenuItemButton,
                'Ratna Dewi Kusumawardani',
              );
              expect(tester.getSize(person).height, greaterThanOrEqualTo(48));
              expect(find.widgetWithText(MenuItemButton, 'Budi'), findsNothing);
              await tester.tap(person);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }

            for (final button in tester.widgetList<ButtonStyleButton>(
              find.bySubtype<ButtonStyleButton>(),
            )) {
              final box = tester.getSize(find.byWidget(button));
              expect(box.width, greaterThanOrEqualTo(48));
              expect(box.height, greaterThanOrEqualTo(48));
            }
            for (final chip in tester.widgetList<FilterChip>(
              find.byType(FilterChip),
            )) {
              final box = tester.getSize(find.byWidget(chip));
              expect(box.width, greaterThanOrEqualTo(48));
              expect(box.height, greaterThanOrEqualTo(48));
            }
          },
        );
      }
    }
  }

  for (final size in viewports) {
    for (final scale in scales) {
      testWidgets(
        'ActivityLog filter Lainnya ${size.width.toInt()}x${size.height.toInt()} skala $scale',
        (tester) async {
          await _pumpLayout(
            tester,
            size: size,
            scale: scale,
            rows: [
              ActivityLogEntry(
                id: 'other-layout',
                storeId: 'store-a',
                storeName: 'Cabang Pusat Jalan Merdeka Panjang',
                actorId: null,
                actorName: null,
                action: 'custom.system_event',
                detail: const {'k': 'v'},
                createdAt: now,
              ),
            ],
          );

          if (size.shortestSide < 600) {
            final groupBtn = find.byKey(
              const ValueKey('activity-group-sheet-button'),
            );
            expect(tester.getSize(groupBtn).height, greaterThanOrEqualTo(48));
            await tester.tap(groupBtn);
            await tester.pumpAndSettle();
            final otherOption = find.text('Lainnya').last;
            await tester.ensureVisible(otherOption);
            await tester.pumpAndSettle();
            await tester.tap(otherOption);
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(FilledButton, 'Tutup'));
            await tester.pumpAndSettle();
          } else {
            final otherBtn = find.text('Lainnya');
            await tester.ensureVisible(otherBtn);
            await tester.pumpAndSettle();
            await tester.tap(otherBtn);
            await tester.pumpAndSettle();
          }

          await tester.scrollUntilVisible(
            find.textContaining('Aktivitas sistem di'),
            200,
            scrollable: find.byType(Scrollable).last,
          );

          expect(tester.takeException(), isNull);
          expect(find.textContaining('Aktivitas sistem di'), findsOneWidget);
          if (size.shortestSide >= 600) {
            final panel = find.byKey(
              const ValueKey('activity-tablet-filter-panel'),
            );
            expect(panel, findsOneWidget);
            expect(tester.getSize(panel).width, 300);
          }
        },
      );
    }
  }
}
