import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/models/transaction.dart';

void main() {
  group('Transaction model (B-01, B-02 regression)', () {
    test('fromJson parses status completed and isVoided is false', () {
      final json = {
        'id': 'tx-001',
        'invoice_number': 'INV-20261025-103000-1234',
        'subtotal': 50000,
        'discount_amount': 5000,
        'tax_amount': 4500,
        'total_amount': 49500,
        'payment_method': 'Cash',
        'cashier_id': 'u-001',
        'status': 'completed',
        'is_tax_exempt': false,
        'tax_exempt_reason': null,
        'created_at': '2026-10-25T10:30:00Z',
        'transaction_items': [],
      };

      final tx = Transaction.fromJson(json);

      expect(tx.id, equals('tx-001'));
      expect(tx.status, equals('completed'));
      expect(tx.isVoided, isFalse);
      expect(tx.totalAmount, equals(49500));
      expect(tx.discountAmount, equals(5000));
      expect(tx.taxAmount, equals(4500));
    });

    test('fromJson parses status voided and isVoided is true', () {
      final json = {
        'id': 'tx-002',
        'invoice_number': 'INV-20261025-104500-5678',
        'subtotal': 30000,
        'discount_amount': 0,
        'tax_amount': 0,
        'total_amount': 30000,
        'payment_method': 'Cash',
        'cashier_id': 'u-001',
        'status': 'voided',
        'is_tax_exempt': false,
        'tax_exempt_reason': null,
        'voided_at': '2026-10-25T11:00:00Z',
        'voided_by': 'u-001',
        'void_reason': 'Customer cancelled order',
        'created_at': '2026-10-25T10:45:00Z',
        'transaction_items': [],
      };

      final tx = Transaction.fromJson(json);

      expect(tx.id, equals('tx-002'));
      expect(tx.status, equals('voided'));
      expect(tx.isVoided, isTrue);
      expect(tx.voidReason, equals('Customer cancelled order'));
      expect(tx.voidedBy, equals('u-001'));
      expect(tx.voidedAt, isNotNull);
    });

    test('inferred tax calculates correctly from total, subtotal, and discount', () {
      // Subtotal 100.000, discount 10.000, total paid 99.000 => tax is 9.000
      final tx = Transaction(
        id: 'tx-003',
        invoiceNumber: 'INV-20261025-110000-9999',
        subtotalAmount: 100000,
        discountAmount: 10000,
        totalAmount: 99000,
        paymentMethod: 'Cash',
        createdAt: DateTime.now(),
      );

      expect(tx.resolvedTax, equals(9000));
    });
  });
}
