import 'package:etoong/features/branches/widgets/branch_form_dialog.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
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
  businessTypeCode: 'fnb_cafe',
  businessType: 'culinary_cafe',
  inventoryEnabled: false,
  isActive: true,
  role: 'owner',
  isCurrent: false,
  canManage: true,
);

Future<List<Map<String, String?>>> _pump(
  WidgetTester tester, {
  bool catalogError = false,
}) async {
  tester.view.physicalSize = const Size(600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final submissions = <Map<String, String?>>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessTypesProvider.overrideWith((ref) async {
          if (catalogError) throw StateError('katalog gagal');
          return buildCatalog();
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
                    branch: _branch,
                    onSubmit:
                        ({
                          required String name,
                          String? address,
                          String? phone,
                          required String businessType,
                          required bool inventoryEnabled,
                        }) async {
                          submissions.add({
                            'name': name,
                            'businessType': businessType,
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
  testWidgets('menampilkan jenis usaha cabang dari satu sumber daftar', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Ubah cabang'), findsOneWidget);
    expect(find.text(cafeLabel), findsOneWidget);
  });

  testWidgets('daftar jenis usaha memuat seluruh 21 kode', (tester) async {
    await _pump(tester);

    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(
      dropdown.items!.map((item) => item.value),
      buildCatalog().types.map((type) => type.code),
    );
    await tester.tap(find.text(cafeLabel));
    await tester.pumpAndSettle();

    for (final label in [
      'Bengkel dan Otomotif',
      'Toko Makanan dan Minuman Kemasan',
      'Warung dan Kedai Minuman',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('jenis usaha yang dipilih dikirim sebagai kode baru', (
    tester,
  ) async {
    final submissions = await _pump(tester);

    await tester.tap(find.text(cafeLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laundry').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    expect(submissions, hasLength(1));
    expect(submissions.single['businessType'], 'service_laundry');
    expect(submissions.single['name'], 'Cabang Barat');
  });

  testWidgets('katalog gagal dimuat menawarkan muat ulang dan tetap simpan', (
    tester,
  ) async {
    final submissions = await _pump(tester, catalogError: true);

    expect(find.text('Daftar jenis usaha belum termuat'), findsOneWidget);
    expect(find.text('Muat ulang daftar jenis usaha'), findsOneWidget);

    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    // Kode tersimpan tetap kode baru milik cabang, bukan kode lama.
    expect(submissions.single['businessType'], 'fnb_cafe');
  });
}
