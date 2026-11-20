import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/dashboard/widgets/transaction_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial();
}

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.permissions);

  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.cashier, permissions: permissions);
}

final _transaction = Transaction(
  id: 'tx-1',
  invoiceNumber: 'INV-001',
  subtotalAmount: 20000,
  totalAmount: 20000,
  paymentMethod: 'Tunai',
  createdAt: DateTime.utc(2026, 11, 17),
);

Future<void> _pumpDetail(
  WidgetTester tester, {
  required Set<String> permissions,
  Transaction? transaction,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final detail = transaction ?? _transaction;
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        settingsProvider.overrideWith(_SettingsNotifier.new),
        storeAccessProvider.overrideWith(() => _AccessNotifier(permissions)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => TransactionDetailSheet.show(context, detail),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('pos.void menampilkan Batalkan dan meminta alasan lalu PIN', (
    tester,
  ) async {
    await _pumpDetail(tester, permissions: {Perm.posSell, Perm.posVoid});

    expect(find.text('Batalkan'), findsOneWidget);
    expect(find.text('Cetak Ulang Struk'), findsOneWidget);

    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();

    expect(find.text('Batalkan transaksi?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Salah input');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, batalkan'));
    await tester.pumpAndSettle();

    expect(find.text('Konfirmasi PIN'), findsOneWidget);
  });

  testWidgets('tanpa pos.void tombol Batalkan hilang, cetak ulang tetap ada', (
    tester,
  ) async {
    await _pumpDetail(tester, permissions: {Perm.posSell});

    expect(find.text('Batalkan'), findsNothing);
    expect(find.text('Cetak Ulang Struk'), findsOneWidget);
  });

  testWidgets('transaksi voided tidak menawarkan cetak ulang', (tester) async {
    await _pumpDetail(
      tester,
      permissions: {Perm.posSell, Perm.posVoid},
      transaction: Transaction(
        id: 'tx-2',
        invoiceNumber: 'INV-002',
        subtotalAmount: 20000,
        totalAmount: 20000,
        paymentMethod: 'Tunai',
        createdAt: DateTime.utc(2026, 11, 17),
        status: 'voided',
      ),
    );

    expect(find.text('Batalkan'), findsNothing);
    expect(find.text('Cetak Ulang Struk'), findsNothing);
    expect(
      find.text('Struk transaksi yang dibatalkan tidak dapat dicetak ulang.'),
      findsOneWidget,
    );
  });
}
