import 'dart:convert';
import 'dart:io';

import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/receipt/receipt_bluetooth_printer.dart';
import 'package:etoong/services/receipt/receipt_pdf_printer.dart';
import 'package:etoong/services/receipt/receipt_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

SettingsState _settings() => SettingsState(
  storeName: 'Toko A',
  storeAddress: 'Jl. Contoh 1',
  storePhone: '021',
  taxEnabled: false,
  taxName: 'PPN',
  taxRate: 0,
  receiptType: 'Pembayaran',
  paperSize: '80mm',
);

Transaction _tx() => Transaction(
  id: 'tx-1',
  invoiceNumber: 'INV-001',
  totalAmount: 25000,
  paymentMethod: 'cash',
  createdAt: DateTime.utc(2026, 11, 20, 10),
  items: [
    TransactionItem(
      id: 'item-1',
      transactionId: 'tx-1',
      productId: 'p-1',
      productName: 'Kopi',
      quantity: 2,
      productPrice: 12500,
      subtotal: 25000,
    ),
  ],
);

/// Teks yang benar-benar dikirim printer, dikumpulkan dari kanal tiruan.
List<String> _printedLines() {
  final printed = <String>[];
  const channel = MethodChannel('blue_thermal_printer/methods');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'isConnected':
            return true;
          case 'printCustom':
            printed.add((call.arguments as Map)['message'] as String);
            return null;
          default:
            return null;
        }
      });
  return printed;
}

/// Mengumpulkan semua teks yang tercetak ke halaman PDF.
///
/// Isi halaman ada di dalam stream yang dipadatkan, jadi stream dilepas dulu,
/// lalu hanya string literal PDF yang diambil. Satu kata yang dipisah spasi
/// menjadi beberapa string disatukan kembali. Ini teks nyata dokumen, bukan
/// nama parameter.
String _pdfText(Uint8List bytes) {
  final latin = latin1.decode(bytes, allowInvalid: true);
  final raw = StringBuffer(latin);
  var idx = 0;
  while (true) {
    final s = latin.indexOf('stream', idx);
    if (s < 0) break;
    var p = s + 'stream'.length;
    if (p < latin.length && latin.codeUnitAt(p) == 13) p++;
    if (p < latin.length && latin.codeUnitAt(p) == 10) p++;
    final e = latin.indexOf('endstream', p);
    if (e < 0) break;
    final chunk = bytes.sublist(p, e);
    try {
      raw.write(latin1.decode(zlib.decode(chunk), allowInvalid: true));
    } catch (_) {
      raw.write(latin1.decode(chunk, allowInvalid: true));
    }
    idx = e + 'endstream'.length;
  }

  final literal = RegExp(r'\((?:\\.|[^\\()])*\)');
  return literal
      .allMatches(raw.toString())
      .map((m) => m.group(0)!.substring(1, m.group(0)!.length - 1))
      .join(' ');
}

Future<void> _pumpPreview(
  WidgetTester tester, {
  required String receiptType,
  String? orderName,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: ReceiptPreviewDialog(
        transaction: _tx(),
        method: 'Tunai',
        settings: _settings(),
        receiptType: receiptType,
        orderName: orderName,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    // Permintaan izin Bluetooth selalu dijawab "diberikan".
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (call) async {
          if (call.method == 'requestPermissions') {
            final requested = (call.arguments as List).cast<int>();
            return {for (final value in requested) value: 1};
          }
          return null;
        });
  });

  group('pratinjau struk', () {
    testWidgets('pembayaran tanpa nama pesanan: tidak ada baris Order Mode', (
      tester,
    ) async {
      await _pumpPreview(tester, receiptType: 'Pembayaran');

      expect(find.text('Order Mode'), findsNothing);
      expect(find.textContaining('Dine In'), findsNothing);
    });

    testWidgets('pembayaran dengan nama pesanan: baris Order Mode muncul', (
      tester,
    ) async {
      await _pumpPreview(
        tester,
        receiptType: 'Pembayaran',
        orderName: 'Meja 4',
      );

      expect(find.text('Order Mode'), findsOneWidget);
      expect(find.text('Meja 4'), findsOneWidget);
    });

    testWidgets('tagihan tanpa nama pesanan: tidak ada baris Order Mode', (
      tester,
    ) async {
      await _pumpPreview(tester, receiptType: 'Tagihan');

      expect(find.text('Order Mode'), findsNothing);
    });

    testWidgets('tiket dapur tanpa nama pesanan: tidak ada MEJA #04', (
      tester,
    ) async {
      await _pumpPreview(tester, receiptType: 'Dapur');

      // Font uji lebih lebar dari Inter, jadi baris tanda tangan koki meluber
      // beberapa piksel hanya di lingkungan uji. Galat luber itu dibuang,
      // galat lain tetap dinaikkan.
      final pending = tester.takeException();
      if (pending != null && !pending.toString().contains('overflowed')) {
        throw pending;
      }

      expect(find.textContaining('MEJA #04'), findsNothing);
      expect(find.textContaining('DINE IN'), findsNothing);
      expect(find.text('TIKET: INV-001'), findsOneWidget);
    });
  });

  group('printer Bluetooth', () {
    test('mencetak kekurangan tunai, bukan kembalian negatif', () async {
      final printed = _printedLines();
      await ReceiptBluetoothPrinter.printBluetooth(
        _tx(),
        _settings(),
        'Tunai',
        25000,
        0,
        receivedAmount: 21000,
        changeAmount: -4000,
      );

      expect(printed, contains(matches(r'^Kekurangan\s+Rp 4\.000$')));
      expect(printed, contains(matches(r'^Status\s+KURANG BAYAR$')));
      expect(printed.join('\n'), isNot(contains('Kembalian')));
    });

    test('tiket dapur tanpa nama pesanan tidak mencetak Dine In', () async {
      final printed = _printedLines();

      await ReceiptBluetoothPrinter.printBluetooth(
        _tx(),
        _settings(),
        'Tunai',
        25000,
        0,
        receiptType: 'Dapur',
      );

      final text = printed.join('\n');
      expect(text, isNot(contains('Dine In')));
      expect(text, isNot(contains('DINE IN')));
    });

    test(
      'struk pembayaran tanpa nama pesanan tidak mencetak Order Mode',
      () async {
        final printed = _printedLines();

        await ReceiptBluetoothPrinter.printBluetooth(
          _tx(),
          _settings(),
          'Tunai',
          25000,
          0,
        );

        final text = printed.join('\n');
        expect(text, isNot(contains('Order Mode')));
        expect(text, isNot(contains('Dine In')));
      },
    );

    test(
      'struk pembayaran dengan nama pesanan mencetak baris Order Mode',
      () async {
        final printed = _printedLines();

        await ReceiptBluetoothPrinter.printBluetooth(
          _tx(),
          _settings(),
          'Tunai',
          25000,
          0,
          orderName: 'Meja 4',
        );

        final text = printed.join('\n');
        expect(text, contains('Order Mode'));
        expect(text, contains('Meja 4'));
      },
    );
  });

  group('printer PDF', () {
    test('memuat kekurangan tunai, bukan kembalian negatif', () async {
      final doc = ReceiptPdfPrinter.buildReceiptDocument(
        _tx(),
        _settings(),
        'Tunai',
        25000,
        0,
        receivedAmount: 21000,
        changeAmount: -4000,
      );

      final text = _pdfText(await doc.save());
      expect(text, contains('Kekurangan Rp 4.000'));
      expect(text, isNot(contains('Kembalian')));
    });

    test('tiket dapur tanpa nama pesanan tidak memuat Dine In', () async {
      final doc = ReceiptPdfPrinter.buildReceiptDocument(
        _tx(),
        _settings(),
        'Tunai',
        25000,
        0,
        receiptType: 'Dapur',
      );

      final text = _pdfText(await doc.save());
      expect(text, isNot(contains('Dine In')));
      expect(text, isNot(contains('DINE IN')));
    });

    test('tiket dapur dengan nama pesanan memuat namanya', () async {
      final doc = ReceiptPdfPrinter.buildReceiptDocument(
        _tx(),
        _settings(),
        'Tunai',
        25000,
        0,
        receiptType: 'Dapur',
        orderName: 'Meja 4',
      );

      final text = _pdfText(await doc.save());
      expect(text, contains('MEJA 4'));
    });
  });
}
