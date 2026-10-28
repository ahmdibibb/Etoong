import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/features/rekap_kas/models/expense_category.dart';

void main() {
  group('ExpenseCategory model — isolasi per toko', () {
    test('fromJson parses store_id when present', () {
      final category = ExpenseCategory.fromJson({
        'id': 'c-1',
        'name': 'Gas & Listrik',
        'icon': '💡',
        'is_default': false,
        'store_id': 'store-a',
      });

      expect(category.id, equals('c-1'));
      expect(category.name, equals('Gas & Listrik'));
      expect(category.icon, equals('💡'));
      expect(category.storeId, equals('store-a'));
    });

    test('storeId is null when column absent (legacy row)', () {
      final category = ExpenseCategory.fromJson({
        'id': 'c-2',
        'name': 'Transport',
        'is_default': true,
      });

      expect(category.storeId, isNull);
      expect(category.isDefault, isTrue);
      expect(category.icon, isNull);
    });

    test('toJson does not send store_id — trigger DB mengisinya', () {
      const category = ExpenseCategory(
        id: 'c-3',
        name: 'Kemasan',
        icon: '📦',
        isDefault: false,
        storeId: 'store-a',
      );

      final json = category.toJson();

      expect(json.containsKey('store_id'), isFalse);
      expect(json['name'], equals('Kemasan'));
      expect(json['icon'], equals('📦'));
      expect(json['is_default'], isFalse);
    });

    test('copyWith keeps storeId when not provided', () {
      const category = ExpenseCategory(
        id: 'c-4',
        name: 'Sewa',
        isDefault: false,
        storeId: 'store-a',
      );

      expect(category.copyWith(name: 'Sewa Tempat').storeId, equals('store-a'));
      expect(
        category.copyWith(storeId: 'store-b').storeId,
        equals('store-b'),
      );
    });
  });
}
