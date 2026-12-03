import 'package:etoong/features/branches/widgets/branch_create_wizard_picker_button.dart';
import 'package:etoong/features/branches/widgets/branch_form_dialog.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/regions/models/region.dart';
import 'package:etoong/features/regions/providers/region_provider.dart';
import 'package:etoong/models/branch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../business_onboarding/pk05_fixtures.dart';

const _branch = Branch(
  id: 'store-2',
  organizationId: 'org-1',
  organizationName: 'Organisasi Uji',
  name: 'Cabang Barat',
  address: 'Jl. Asia Afrika',
  phone: '08123456',
  businessTypeCode: 'fnb_cafe',
  businessType: 'culinary_cafe',
  province: 'Jawa Barat',
  city: 'Kota Bandung',
  inventoryEnabled: false,
  isActive: true,
  role: 'owner',
  isCurrent: false,
  canManage: true,
);

const _testRegions = RegionCatalog(
  source: 'test',
  retrieved: '2026-12-03',
  provinces: [
    Province(
      code: '32',
      name: 'Jawa Barat',
      regencies: [
        Regency(code: '3273', name: 'Kota Bandung'),
        Regency(code: '3275', name: 'Kota Bekasi'),
      ],
    ),
    Province(
      code: '31',
      name: 'DKI Jakarta',
      regencies: [
        Regency(code: '3171', name: 'Jakarta Selatan'),
        Regency(code: '3173', name: 'Jakarta Barat'),
      ],
    ),
  ],
);

Future<List<Map<String, Object?>>> _pump(
  WidgetTester tester, {
  Branch branch = _branch,
  bool catalogError = false,
  bool regionError = false,
}) async {
  tester.view.physicalSize = const Size(600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final submissions = <Map<String, Object?>>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessTypesProvider.overrideWith((ref) async {
          if (catalogError) throw StateError('katalog gagal');
          return buildCatalog();
        }),
        regionCatalogProvider.overrideWith((ref) async {
          if (regionError) throw StateError('wilayah gagal');
          return _testRegions;
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => BranchFormDialog(
                    branch: branch,
                    onSubmit:
                        ({
                          required String name,
                          String? address,
                          String? phone,
                          required String businessType,
                          required bool inventoryEnabled,
                          String? province,
                          String? city,
                          required bool setRegion,
                        }) async {
                          submissions.add({
                            'name': name,
                            'address': address,
                            'phone': phone,
                            'businessType': businessType,
                            'inventoryEnabled': inventoryEnabled,
                            'province': province,
                            'city': city,
                            'setRegion': setRegion,
                          });
                          return null;
                        },
                  ),
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
  return submissions;
}

void main() {
  testWidgets('menampilkan jenis usaha, lokasi, dan urutan kolom lengkap', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Ubah cabang'), findsOneWidget);
    expect(find.text(cafeLabel), findsOneWidget);
    expect(find.text('Jawa Barat'), findsOneWidget);
    expect(find.text('Kota Bandung'), findsOneWidget);

    final labels = [
      'Nama outlet',
      'Jenis usaha',
      'Lokasi (opsional)',
      'Alamat',
      'Nomor telepon',
      'Aktifkan pencatatan stok',
    ];
    var prevY = -double.infinity;
    for (final label in labels) {
      final y = tester.getTopLeft(find.text(label)).dy;
      expect(y, greaterThan(prevY), reason: label);
      prevY = y;
    }
  });

  testWidgets('pemilih jenis usaha bisa dicari dan memuat seluruh 21 kode', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await tester.tap(find.byKey(const Key('branch-business-type-picker')));
    await tester.pumpAndSettle();

    expect(find.text('Pilih jenis usaha'), findsOneWidget);
    final searchField = find.widgetWithText(TextField, 'Cari jenis usaha');
    expect(searchField, findsOneWidget);

    for (final label in [
      'Bengkel dan Otomotif',
      'Toko Makanan dan Minuman Kemasan',
      'Warung dan Kedai Minuman',
    ]) {
      await tester.enterText(searchField, label);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(ListView), matching: find.text(label)),
        findsOneWidget,
      );
    }
  });

  testWidgets('jenis usaha yang dipilih dikirim sebagai kode baru dan wilayah terkirim', (
    tester,
  ) async {
    final submissions = await _pump(tester);

    await tester.tap(find.byKey(const Key('branch-business-type-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Cari jenis usaha'),
      'Laundry',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laundry').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    expect(submissions, hasLength(1));
    expect(submissions.single['businessType'], 'service_laundry');
    expect(submissions.single['name'], 'Cabang Barat');
    expect(submissions.single['province'], 'Jawa Barat');
    expect(submissions.single['city'], 'Kota Bandung');
    expect(submissions.single['setRegion'], isTrue);
  });

  testWidgets(
    'ubah provinsi mengosongkan kota, hapus provinsi mengosongkan keduanya',
    (tester) async {
      final submissions = await _pump(tester);

      // Ganti provinsi ke DKI Jakarta -> Kota Bandung terhapus.
      await tester.tap(find.byKey(const Key('branch-province-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('DKI Jakarta').last);
      await tester.pumpAndSettle();

      final cityBtn = tester.widget<BranchCreateWizardPickerButton>(
        find.byKey(const Key('branch-city-picker')),
      );
      expect(cityBtn.value, isNull);

      // Pilih kota baru Jakarta Selatan.
      await tester.tap(find.byKey(const Key('branch-city-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jakarta Selatan').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BranchCreateWizardPickerButton>(
              find.byKey(const Key('branch-city-picker')),
            )
            .value,
        'Jakarta Selatan',
      );

      // Hapus provinsi -> provinsi & kota kosong.
      final clearProvince = find.text('Hapus provinsi');
      await tester.ensureVisible(clearProvince);
      await tester.tap(clearProvince);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<BranchCreateWizardPickerButton>(
              find.byKey(const Key('branch-province-picker')),
            )
            .value,
        isNull,
      );
      expect(
        tester
            .widget<BranchCreateWizardPickerButton>(
              find.byKey(const Key('branch-city-picker')),
            )
            .value,
        isNull,
      );

      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(submissions.single['province'], isNull);
      expect(submissions.single['city'], isNull);
      expect(submissions.single['setRegion'], isTrue);
    },
  );

  testWidgets(
    'nilai wilayah bebas lama tampil apa adanya dan dipertahankan bila tidak diubah',
    (tester) async {
      final submissions = await _pump(
        tester,
        branch: _branch.copyWith(
          province: 'Kalimantan Lama',
          city: 'Kota Lama',
        ),
      );

      expect(find.text('Kalimantan Lama'), findsOneWidget);
      expect(find.text('Kota Lama'), findsOneWidget);

      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();

      expect(submissions.single['province'], 'Kalimantan Lama');
      expect(submissions.single['city'], 'Kota Lama');
      expect(submissions.single['setRegion'], isTrue);
    },
  );

  testWidgets(
    'katalog gagal dimuat menawarkan muat ulang dan tetap simpan (setRegion = false bila wilayah gagal)',
    (tester) async {
      final submissions = await _pump(
        tester,
        catalogError: true,
        regionError: true,
      );

      expect(find.text('Daftar jenis usaha belum termuat'), findsOneWidget);
      expect(find.text('Muat ulang daftar jenis usaha'), findsOneWidget);
      expect(find.text('Muat ulang wilayah'), findsOneWidget);

      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();

      // Kode tersimpan tetap kode baru milik cabang; wilayah tidak disentuh (p_set_region = false).
      expect(submissions.single['businessType'], 'fnb_cafe');
      expect(submissions.single['setRegion'], isFalse);
    },
  );
}
