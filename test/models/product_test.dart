import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/models/product.dart';

void main() {
  group('Product model (B-04 regression)', () {
    test('fromJson parses current_stock when present in database row', () {
      final json = {
        'id': 'p-123',
        'name': 'Kopi Susu Gula Aren',
        'category': 'Minuman',
        'price': 18000,
        'description': 'Kopi susu dengan gula aren asli',
        'created_by': 'u-456',
        'current_stock': 42,
        'created_at': '2026-10-25T10:00:00Z',
        'updated_at': '2026-10-25T10:00:00Z',
      };

      final product = Product.fromJson(json);

      expect(product.id, equals('p-123'));
      expect(product.name, equals('Kopi Susu Gula Aren'));
      expect(product.price, equals(18000));
      expect(product.currentStock, equals(42));
    });

    test('fromJson defaults current_stock to 0 when null or absent', () {
      final json = {
        'id': 'p-124',
        'name': 'Teh Tarik',
        'category': 'Minuman',
        'price': 12000,
        'created_at': '2026-10-25T10:00:00Z',
        'updated_at': '2026-10-25T10:00:00Z',
      };

      final product = Product.fromJson(json);

      expect(product.currentStock, equals(0));
    });

    test('toFullJson includes current_stock for local persistence', () {
      final product = Product(
        id: 'p-125',
        name: 'Croissant',
        category: 'Makanan',
        price: 25000,
        currentStock: 15,
        createdAt: DateTime.parse('2026-10-25T10:00:00Z'),
        updatedAt: DateTime.parse('2026-10-25T10:00:00Z'),
      );

      final fullJson = product.toFullJson();

      expect(fullJson['current_stock'], equals(15));
      expect(fullJson['name'], equals('Croissant'));
    });
  });
group('Product model — track_stock', () {
    Map<String, dynamic> baseJson(Map<String, dynamic> extra) => {
      'id': 'p-200',
      'name': 'Americano',
      'category': 'Minuman',
      'price': 15000,
      'created_at': '2026-10-25T10:00:00Z',
      'updated_at': '2026-10-25T10:00:00Z',
      ...extra,
    };

    test('trackStock defaults to false when column absent', () {
      final product = Product.fromJson(baseJson({}));
      expect(product.trackStock, isFalse);
    });

    test('trackStock defaults to false when column is null', () {
      final product = Product.fromJson(baseJson({'track_stock': null}));
      expect(product.trackStock, isFalse);
    });

    test('fromJson parses track_stock true', () {
      final product = Product.fromJson(baseJson({'track_stock': true}));
      expect(product.trackStock, isTrue);
    });

    test('copyWith can toggle trackStock', () {
      final product = Product.fromJson(baseJson({'track_stock': true}));
      expect(product.copyWith(trackStock: false).trackStock, isFalse);
      expect(product.copyWith(trackStock: false).currentStock, equals(0));
    });

    test('toJson sends track_stock for Supabase insert', () {
      final product = Product.fromJson(baseJson({'track_stock': true}));
      expect(product.toJson()['track_stock'], isTrue);
      // store_id sengaja tidak dikirim: diisi trigger DB.
      expect(product.toJson().containsKey('store_id'), isFalse);
    });

    test('toFullJson includes track_stock', () {
      final product = Product.fromJson(baseJson({'track_stock': true}));
      expect(product.toFullJson()['track_stock'], isTrue);
    });
  });

  group('Product model — store_id (tenant)', () {
    Map<String, dynamic> baseJson(Map<String, dynamic> extra) => {
      'id': 'p-300',
      'name': 'Es Teh',
      'category': 'Minuman',
      'price': 8000,
      'created_at': '2026-10-25T10:00:00Z',
      'updated_at': '2026-10-25T10:00:00Z',
      ...extra,
    };

    test('fromJson parses store_id from database row', () {
      final product = Product.fromJson(
        baseJson({'store_id': 'store-abc'}),
      );
      expect(product.storeId, equals('store-abc'));
    });

    test('fromJson leaves storeId null when column absent', () {
      final product = Product.fromJson(baseJson({}));
      expect(product.storeId, isNull);
    });

    test('toFullJson includes store_id for local persistence', () {
      final product = Product.fromJson(
        baseJson({'store_id': 'store-abc'}),
      );
      expect(product.toFullJson()['store_id'], equals('store-abc'));
    });

    test('copyWith keeps and replaces storeId', () {
      final product = Product.fromJson(
        baseJson({'store_id': 'store-abc'}),
      );
      expect(product.copyWith(name: 'Es Teh Manis').storeId, equals('store-abc'));
      expect(product.copyWith(storeId: 'store-xyz').storeId, equals('store-xyz'));
    });
  });
}
