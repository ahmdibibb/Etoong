import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/widgets/business_group_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pk05_fixtures.dart';

void main() {
  group('foldForSearch', () {
    test('membuang huruf besar-kecil dan spasi tepi', () {
      expect(foldForSearch('  KaFe '), 'kafe');
    });

    test('membuang diakritik', () {
      expect(foldForSearch('Café Crème'), 'cafe creme');
    });
  });

  group('BusinessTypesCatalog', () {
    final catalog = buildCatalog();

    test('membaca kelompok, tipe, dan template dari json', () {
      expect(catalog.groups.map((group) => group.label), [
        'Kuliner',
        'Retail',
        'Jasa',
        'Lainnya',
      ]);
      expect(catalog.types, hasLength(21));
      expect(catalog.templates.keys, containsAll(['food_beverage', 'retail']));
    });

    test('typeByCode mengembalikan tipe yang cocok', () {
      expect(catalog.typeByCode('retail_grocery')?.label, 'Toko Kelontong');
      expect(catalog.typeByCode('tidak_ada'), isNull);
      expect(catalog.typeByCode(null), isNull);
    });

    test('template mengikuti kelompok tipe', () {
      final template = catalog.templateForType('retail_grocery');
      expect(template.inventoryEnabled, isTrue);
      expect(template.productCategories, ['Umum']);
      expect(
        catalog.templateForType('service_laundry').isServiceDefault,
        isTrue,
      );
      expect(catalog.templateForType('tidak_ada').hasCategories, isFalse);
    });

    test('pencarian menyaring nama tipe tanpa peduli huruf besar-kecil', () {
      expect(catalog.search('KAFE').map((type) => type.code), ['fnb_cafe']);
      expect(catalog.search('COFFEE SHOP').single.label, cafeLabel);
      expect(catalog.search('  ').length, catalog.types.length);
    });

    test('pencarian juga mencocokkan nama kelompok', () {
      final results = catalog.search('kuliner').map((type) => type.code);
      expect(results, [
        'fnb_restaurant',
        'fnb_cafe',
        'fnb_pizza',
        'fnb_food_stall',
        'fnb_drink_stall',
        'fnb_bakery',
        'fnb_catering',
        'fnb_other',
      ]);
    });

    test('kode Lampiran D memakai ikon kelompoknya', () {
      const examples = {
        'fnb_drink_stall': Icons.restaurant_outlined,
        'retail_cosmetics': Icons.storefront_outlined,
        'service_automotive': Icons.design_services_outlined,
        'other': Icons.business_outlined,
      };
      for (final MapEntry(:key, :value) in examples.entries) {
        expect(businessGroupIcon(catalog.typeByCode(key)!.groupCode), value);
      }
    });

    test('katalog kosong tetap dapat dipakai', () {
      expect(BusinessTypesCatalog.empty.search('apa').isEmpty, isTrue);
      expect(BusinessTypesCatalog.empty.typeByCode('x'), isNull);
      expect(BusinessTypesCatalog.empty.groupLabel(null), 'Lainnya');
      expect(
        BusinessTypesCatalog.empty.templateForType('x').hasCategories,
        isFalse,
      );
    });
  });
}
