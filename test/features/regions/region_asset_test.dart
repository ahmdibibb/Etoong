import 'dart:convert';
import 'dart:io';

import 'package:etoong/features/regions/models/region.dart';
import 'package:flutter_test/flutter_test.dart';

/// Aset wilayah dibaca sebagai berkas agar jumlah dan kode diperiksa apa adanya.
void main() {
  late RegionCatalog catalog;

  setUpAll(() {
    final raw = File('assets/data/wilayah.json').readAsStringSync();
    catalog = RegionCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  test('memuat 38 provinsi dan 514 kabupaten atau kota', () {
    expect(catalog.provinces, hasLength(38));
    final regencies = catalog.provinces.expand(
      (province) => province.regencies,
    );
    expect(regencies, hasLength(514));
  });

  test('kode provinsi dan kabupaten unik', () {
    final provinceCodes = catalog.provinces.map((p) => p.code).toSet();
    expect(provinceCodes, hasLength(catalog.provinces.length));

    final regencyCodes = <String>{};
    for (final province in catalog.provinces) {
      for (final regency in province.regencies) {
        expect(regencyCodes.add(regency.code), isTrue, reason: regency.code);
      }
    }
    expect(regencyCodes, hasLength(514));
  });

  test('kode kabupaten memakai prefiks kode provinsi', () {
    for (final province in catalog.provinces) {
      for (final regency in province.regencies) {
        expect(
          regency.code.startsWith('${province.code}.'),
          isTrue,
          reason: '${regency.code} tidak berada di ${province.code}',
        );
      }
    }
  });

  test('setiap nama wilayah terisi', () {
    for (final province in catalog.provinces) {
      expect(province.name.trim(), isNotEmpty);
      for (final regency in province.regencies) {
        expect(regency.name.trim(), isNotEmpty);
        expect(regency.name, isNot(contains('  ')));
      }
    }
  });

  test('sumber dan tanggal pengambilan tercatat', () {
    expect(catalog.source, isNotEmpty);
    expect(catalog.source.toLowerCase(), contains('kepmendagri'));
    expect(catalog.retrieved, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
  });

  test('pencarian kode dan penyaringan kabupaten bekerja', () {
    expect(catalog.byCode('11')?.name, 'Aceh');
    expect(catalog.byCode(null), isNull);
    expect(catalog.byCode('99'), isNull);
    final first = catalog.provinces.first;
    expect(catalog.regenciesOf(first.code), hasLength(first.regencies.length));
    expect(catalog.regenciesOf('99'), isEmpty);
  });
}