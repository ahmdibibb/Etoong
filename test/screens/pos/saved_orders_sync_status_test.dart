import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/screens/pos/widgets/saved_orders_sheet.dart';

class TestSavedOrdersNotifier extends SavedOrderNotifier {
  TestSavedOrdersNotifier(this.orders);

  final List<SavedOrder> orders;
  int retries = 0;
  bool? lastForce;

  @override
  List<SavedOrder> build() => orders;

  @override
  Future<void> retrySync({bool force = false}) async {
    retries++;
    lastForce = force;
  }
}

SavedOrder testOrder(SavedOrderSyncStatus status, {String? name}) => SavedOrder(
  id: 'local-${status.name}',
  serverId: status == SavedOrderSyncStatus.acknowledged ? 'server-1' : null,
  tableName: name ?? 'Meja ${status.name}',
  items: const [],
  totalAmount: 18000,
  syncStatus: status,
  createdAt: DateTime.utc(2026, 11, 6, 8),
  updatedAt: DateTime.utc(2026, 11, 6, 8),
);

Future<TestSavedOrdersNotifier> pumpSheet(
  WidgetTester tester, {
  required Size size,
  required double textScale,
  required List<SavedOrder> orders,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final notifier = TestSavedOrdersNotifier(orders);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [savedOrdersProvider.overrideWith(() => notifier)],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const Scaffold(body: SavedOrdersSheet()),
        ),
      ),
    ),
  );
  await tester.pump();
  return notifier;
}

void main() {
  testWidgets('setiap sync state memiliki label teks yang dapat dibaca', (
    tester,
  ) async {
    const labels = {
      SavedOrderSyncStatus.queued: 'Menunggu sinkronisasi',
      SavedOrderSyncStatus.syncing: 'Sedang menyinkronkan',
      SavedOrderSyncStatus.acknowledged: 'Tersinkron',
      SavedOrderSyncStatus.retry: 'Akan dicoba lagi',
      SavedOrderSyncStatus.conflict: 'Perlu ditinjau',
      SavedOrderSyncStatus.blocked: 'Sinkronisasi terhenti',
    };

    for (final entry in labels.entries) {
      await pumpSheet(
        tester,
        size: const Size(393, 852),
        textScale: 1,
        orders: [testOrder(entry.key)],
      );
      expect(find.text(entry.value), findsOneWidget);
    }
  });

  testWidgets('empty state menjelaskan cara membuat pesanan tersimpan', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      size: const Size(360, 800),
      textScale: 1,
      orders: const [],
    );

    expect(find.text('Belum ada pesanan tersimpan'), findsOneWidget);
    expect(
      find.text('Simpan keranjang dari kasir agar pesanan muncul di sini.'),
      findsOneWidget,
    );
  });

  testWidgets('retry control menjalankan manual sync', (tester) async {
    final notifier = await pumpSheet(
      tester,
      size: const Size(393, 852),
      textScale: 1,
      orders: [testOrder(SavedOrderSyncStatus.retry)],
    );

    await tester.tap(find.widgetWithText(TextButton, 'Coba sinkronkan'));
    await tester.pump();
    expect(notifier.retries, 1);
    expect(notifier.lastForce, isTrue);
  });

  testWidgets('status terminal tidak menawarkan retry yang tidak berlaku', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      size: const Size(393, 852),
      textScale: 1,
      orders: [testOrder(SavedOrderSyncStatus.blocked)],
    );

    expect(find.text('Sinkronisasi terhenti'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Coba sinkronkan'), findsNothing);
  });

  for (final size in const [
    Size(320, 640),
    Size(360, 800),
    Size(393, 852),
    Size(412, 915),
    Size(600, 960),
    Size(800, 1280),
    Size(1024, 1366),
    Size(1280, 800),
  ]) {
    for (final scale in const [1.0, 1.5]) {
      testWidgets(
        'tidak overflow pada ${size.width.toInt()}x${size.height.toInt()} scale $scale',
        (tester) async {
          await pumpSheet(
            tester,
            size: size,
            textScale: scale,
            orders: [
              testOrder(
                SavedOrderSyncStatus.retry,
                name:
                    'Pesanan pelanggan dengan nama meja yang sangat panjang untuk pengujian',
              ),
            ],
          );

          expect(tester.takeException(), isNull);
          expect(find.byType(SavedOrdersSheet), findsOneWidget);
          expect(find.text('Akan dicoba lagi'), findsOneWidget);
        },
      );
    }
  }
}
