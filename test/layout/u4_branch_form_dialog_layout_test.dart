import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/branches/widgets/branch_form_dialog.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/regions/models/region.dart';
import 'package:etoong/features/regions/providers/region_provider.dart';
import 'package:etoong/models/branch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../features/business_onboarding/pk05_fixtures.dart';

const _branchLong = Branch(
  id: 'store-long',
  organizationId: 'org-1',
  organizationName: 'Kopi Nusantara Sejahtera Mandiri Utama',
  name: 'Outlet Kemang Selatan Raya Nomor 128',
  address: 'Jl. Kemang Raya Selatan Nomor 128 RT 04 RW 02, Bangka',
  phone: '08123456789012',
  businessTypeCode: 'fnb_cafe',
  businessType: 'culinary_cafe',
  province: 'Daerah Khusus Ibukota Jakarta',
  city: 'Kota Administrasi Jakarta Selatan',
  inventoryEnabled: true,
  isActive: true,
  role: 'owner',
  isCurrent: true,
  canManage: true,
);

const _regions = RegionCatalog(
  source: 'test',
  retrieved: '2026-12-03',
  provinces: [
    Province(
      code: '31',
      name: 'Daerah Khusus Ibukota Jakarta',
      regencies: [
        Regency(code: '3171', name: 'Kota Administrasi Jakarta Selatan'),
        Regency(code: '3173', name: 'Kota Administrasi Jakarta Pusat'),
      ],
    ),
    Province(
      code: '32',
      name: 'Jawa Barat',
      regencies: [Regency(code: '3273', name: 'Kota Bandung')],
    ),
  ],
);

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const viewports = [Size(360, 800), Size(1024, 720), Size(1280, 800)];

  for (final size in viewports) {
    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets(
        'U4-3 BranchFormDialog ${size.width.toInt()}x${size.height.toInt()} skala $scale tanpa overflow',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          var submitted = false;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                businessTypesProvider.overrideWith((_) async => buildCatalog()),
                regionCatalogProvider.overrideWith((_) async => _regions),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: ElevatedButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => BranchFormDialog(
                            branch: _branchLong,
                            onSubmit:
                                ({
                                  required name,
                                  address,
                                  phone,
                                  required businessType,
                                  required inventoryEnabled,
                                  province,
                                  city,
                                  required setRegion,
                                }) async {
                                  submitted = true;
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

          expect(tester.takeException(), isNull);
          expect(find.byType(AlertDialog), findsOneWidget);

          final saveBtn = find.widgetWithText(FilledButton, 'Simpan perubahan');
          final cancelBtn = find.widgetWithText(TextButton, 'Batal');
          _expectTarget(tester, saveBtn);
          _expectTarget(tester, cancelBtn);
          expect(tester.getBottomRight(saveBtn).dy, lessThanOrEqualTo(size.height));

          for (final key in const [
            Key('branch-business-type-picker'),
            Key('branch-province-picker'),
            Key('branch-city-picker'),
          ]) {
            final finder = find.byKey(key);
            await tester.ensureVisible(finder);
            await tester.pumpAndSettle();
            _expectTarget(tester, finder);
          }

          await tester.tap(saveBtn);
          await tester.pumpAndSettle();
          expect(submitted, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
