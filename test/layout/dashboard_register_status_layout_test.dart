import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/open_shift_overview.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/cash_shift/screens/close_cash_register_panel.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/main_navigation_fixtures.dart';

const _register = Register(
  id: 'laci',
  storeId: 'outlet',
  code: '01',
  name: 'Laci Utama',
  isActive: true,
);
const _opener = DeviceEmployee(
  employeeId: 'orang-lain',
  name: 'Nina Puspitasari Kurniawan Wiratmadja Suryanegara',
  locked: false,
);

class _SelectedRegister extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => _register;
}

class _CashShiftRepository extends CashShiftRepository {
  CashShift? shift;
  var reads = 0;

  @override
  Future<CashShift?> fetchActiveShift(String registerId) async {
    expect(registerId, _register.id);
    reads++;
    return shift;
  }

  @override
  Future<List<OpenShiftOverview>> fetchOpenShifts(
    List<String>? storeIds,
  ) async => [];
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final size in [
    const Size(360, 800),
    const Size(1024, 720),
    const Size(1280, 800),
  ]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('Beranda memuat ulang status laci $size × $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final repository = _CashShiftRepository();
        final canClose = scale != 2;
        final container = ProviderContainer.test(
          overrides: [
            ...mainNavigationOverrides(
              fakeRegister: false,
              loadToken: (_) => 'token-uji',
              loadAccess: () => canClose
                  ? navigationAccess(StoreRole.owner)
                  : const StoreAccess(
                      role: StoreRole.owner,
                      permissions: {Perm.posSell},
                    ),
              sessionUser: (_) => const User(
                id: 'user-uji',
                appMetadata: {},
                userMetadata: {},
                aud: 'authenticated',
                createdAt: '',
              ),
            ),
            cashShiftRepositoryProvider.overrideWithValue(repository),
            authorizedRegistersProvider.overrideWith((_) async => [_register]),
            selectedRegisterProvider.overrideWith(_SelectedRegister.new),
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: _register.storeId, employees: [_opener]),
            ),
          ],
        );
        await container.read(activeShiftProvider.future);
        final previousReads = repository.reads;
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
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final closed = find.text('Kasir belum dibuka');
        expect(closed, findsWidgets);

        repository.shift = CashShift(
          id: 'shift-a',
          storeId: _register.storeId,
          registerId: _register.id,
          shiftNumber: '01',
          status: 'open',
          openedBy: _opener.employeeId,
          openingCash: 100000,
          expectedCash: 987654,
          openedAt: DateTime.utc(2026, 12, 1, 6, 46),
        );
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show();
        await tester.pumpAndSettle();
        final occupied = find.text('Laci dibuka ${_opener.name}');
        expect(occupied, findsWidgets);
        expect(closed, findsNothing);
        expect(find.text('Buka Kasir POS'), findsNothing);
        expect(find.text('Buka Kasir'), findsNothing);
        if (size.width > size.height) {
          expect(
            find.text('Rp 987.654'),
            canClose ? findsOneWidget : findsNothing,
          );
        }
        final close = find.widgetWithText(OutlinedButton, 'Tutup Kasir');
        expect(close, canClose ? findsOneWidget : findsNothing);
        if (canClose) {
          await tester.ensureVisible(close);
          await tester.pumpAndSettle();
          expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(close).width, greaterThanOrEqualTo(48));
          expect(close.hitTestable(), findsOneWidget);
          await tester.tap(close);
          await tester.pumpAndSettle();
          final panel = find.byType(CloseCashRegisterPanel);
          expect(panel, findsOneWidget);
          expect(
            tester.widget<CloseCashRegisterPanel>(panel).shift.id,
            'shift-a',
          );
          await tester.tap(find.byTooltip('Tutup panel'));
          await tester.pumpAndSettle();
          expect(panel, findsNothing);
        }
        expect(
          repository.reads,
          greaterThan(previousReads + 1),
          reason: 'Beranda memuat saat dibuka dan saat ditarik',
        );
        repository.shift = null;
        final beforeResumeReads = repository.reads;
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        await tester.pumpAndSettle();
        expect(repository.reads, greaterThan(beforeResumeReads));
        expect(
          closed,
          findsWidgets,
          reason: '${container.read(activeShiftProvider)}',
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
