import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/features/branches/screens/branch_management_screen.dart';
import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/providers/business_types_provider.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/services/branch_service.dart';

class _FakeBranchService extends BranchService {
  _FakeBranchService({
    required this.authorized,
    required this.organization,
  });

  List<Branch> authorized;
  List<Branch> organization;
  final calls = <String>[];
  String? switchedTo;

  @override
  Future<List<Branch>> fetchBranches() async {
    calls.add('fetchBranches');
    return authorized;
  }

  @override
  Future<List<Branch>> fetchOrganizationBranches() async {
    calls.add('fetchOrganizationBranches');
    return organization;
  }

  @override
  Future<Branch> switchActiveBranch(String branchId) async {
    calls.add('switchActiveBranch:$branchId');
    switchedTo = branchId;
    authorized = [
      for (final b in authorized) b.copyWith(isCurrent: b.id == branchId),
    ];
    return authorized.firstWhere((b) => b.id == branchId);
  }

  @override
  Future<void> setBranchActive({
    required String branchId,
    required bool isActive,
  }) async {
    calls.add('setBranchActive:$branchId:$isActive');
    organization = [
      for (final b in organization)
        if (b.id == branchId) b.copyWith(isActive: isActive) else b,
    ];
    authorized = organization.where((b) => b.isActive).toList();
  }
}

class _Settings extends SettingsNotifier {
  _Settings(this.storeId);
  final String storeId;
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: storeId, isLoaded: true);
}

class _Cart extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

class _Workspace extends WorkspaceNotifier {
  _Workspace() : super(OwnerWorkspace.pusat);
}

Branch _branch(
  String id,
  String name, {
  bool isActive = true,
  bool isCurrent = false,
  String? city,
  String? province,
}) {
  return Branch(
    id: id,
    organizationId: 'org-1',
    organizationName: 'Usaha Nusantara',
    name: name,
    address: 'Jl. Asia Afrika No. 1',
    city: city,
    province: province,
    phone: '022-555-0101',
    businessType: 'retail_store',
    businessTypeCode: 'retail_grocery',
    inventoryEnabled: true,
    isActive: isActive,
    role: 'owner',
    isCurrent: isCurrent,
    canManage: true,
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('fetchOrganizationBranches memanggil RPC list_organization_branches dan memetakan kota/provinsi', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/list_organization_branches');
        return Response(
          jsonEncode([
            {
              'id': 'b-1',
              'name': 'Outlet Pusat',
              'address': 'Jl. Merdeka 1',
              'phone': '022-111',
              'province': 'Jawa Barat',
              'city': 'Kota Bandung',
              'is_active': true,
              'business_type_code': 'retail_grocery',
            },
            {
              'id': 'b-2',
              'name': 'Outlet Nonaktif',
              'address': 'Jl. Sudirman 2',
              'phone': '022-222',
              'province': 'Jawa Barat',
              'city': 'Kota Cimahi',
              'is_active': false,
              'business_type_code': 'fnb_cafe',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);

    final service = BranchService(client: client);
    final rows = await service.fetchOrganizationBranches();
    expect(rows, hasLength(2));
    expect(rows[0].city, 'Kota Bandung');
    expect(rows[0].province, 'Jawa Barat');
    expect(rows[0].canManage, isTrue);
    expect(rows[1].isActive, isFalse);
    expect(rows[1].businessTypeCode, 'fnb_cafe');
  });

  test(
    'K1c-d nonaktifkan cabang aktif memindahkan cabang dulu tanpa dialog, menolak cabang terakhir tanpa panggil server, dan memetakan pesan',
    () async {
      final branchA = _branch('a', 'Cabang A', isCurrent: true, isActive: true);
      final branchB = _branch('b', 'Cabang B', isCurrent: false, isActive: true);
      final service = _FakeBranchService(
        authorized: [branchA, branchB],
        organization: [branchA, branchB],
      );

      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('owner-1'),
          settingsProvider.overrideWith(() => _Settings('a')),
          profileProvider.overrideWith((_) async => null),
          branchServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await container.read(branchesProvider.future);
      await container.read(organizationBranchesProvider.future);
      service.calls.clear();

      // Nonaktifkan cabang aktif 'a' -> pindah dulu ke 'b', lalu set_branch_active('a', false).
      final err = await container
          .read(branchesProvider.notifier)
          .setBranchActive(branchId: 'a', isActive: false);
      expect(err, isNull);
      expect(service.calls, [
        'switchActiveBranch:b',
        'fetchBranches',
        'setBranchActive:a:false',
        'fetchBranches',
      ]);
      await container.read(organizationBranchesProvider.future);
      expect(service.calls, contains('fetchOrganizationBranches'));

      // Sekarang hanya 'b' yang aktif, 'a' nonaktif. Menolak menonaktifkan 'b' tanpa memanggil server.
      service.calls.clear();
      final lastErr = await container
          .read(branchesProvider.notifier)
          .setBranchActive(branchId: 'b', isActive: false);
      expect(lastErr, 'Usaha harus punya minimal satu outlet aktif.');
      expect(service.calls, isEmpty);

      // Pemetaan pesan galat server via branchStatusErrorMessage & userMessage.
      expect(
        branchStatusErrorMessage(
          const PostgrestException(
            code: '23514',
            message: 'Organisasi harus memiliki minimal satu branch aktif',
          ),
        ),
        'Usaha harus punya minimal satu outlet aktif.',
      );
      expect(
        branchStatusErrorMessage(
          const PostgrestException(
            code: '23514',
            message: 'Branch aktif saat ini tidak dapat dinonaktifkan',
          ),
        ),
        isNot(contains('Branch')),
      );
      expect(
        branchStatusErrorMessage(
          const PostgrestException(code: '42501', message: 'Akses ditolak'),
        ),
        'Anda tidak berhak melakukan tindakan ini.',
      );
    },
  );

  testWidgets(
    'K1b halaman Cabang pusat menampilkan cabang nonaktif di bawah aktif dengan kota/provinsi dan bisa mengaktifkan kembali',
    (tester) async {
      final branchInactive = _branch(
        'b',
        'Cabang Cimahi Nonaktif',
        isActive: false,
        city: 'Kota Cimahi',
        province: 'Jawa Barat',
      );
      final branchActive = _branch(
        'a',
        'Cabang Bandung Aktif',
        isActive: true,
        isCurrent: true,
        city: 'Kota Bandung',
        province: 'Jawa Barat',
      );
      // Kirim urutan terbalik untuk membuktikan pengurutan aktif dulu lalu nonaktif.
      final service = _FakeBranchService(
        authorized: [branchActive],
        organization: [branchInactive, branchActive],
      );

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            isOfflineProvider.overrideWithValue(false),
            deviceTokenProvider.overrideWith((_) => null),
            currentRoleProvider.overrideWithValue('owner'),
            currentUserIdProvider.overrideWithValue('owner-1'),
            workspaceProvider.overrideWith(_Workspace.new),
            settingsProvider.overrideWith(() => _Settings('a')),
            profileProvider.overrideWith((_) async => null),
            cartProvider.overrideWith(_Cart.new),
            teamListProvider.overrideWith(_Team.new),
            branchServiceProvider.overrideWithValue(service),
            businessTypesProvider.overrideWith(
              (_) async => const BusinessTypesCatalog(
                groups: [],
                types: [
                  BusinessType(
                    code: 'retail_grocery',
                    label: 'Toko Kelontong',
                    groupCode: 'retail',
                    sortOrder: 0,
                  ),
                ],
                templates: {},
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const BranchManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cabang Bandung Aktif'), findsOneWidget);
      expect(find.text('Cabang Cimahi Nonaktif'), findsOneWidget);
      expect(
        find.text('Jl. Asia Afrika No. 1, Kota Bandung, Jawa Barat'),
        findsOneWidget,
      );
      expect(
        find.text('Jl. Asia Afrika No. 1, Kota Cimahi, Jawa Barat'),
        findsOneWidget,
      );
      final activePos = tester.getTopLeft(find.text('Cabang Bandung Aktif'));
      final inactivePos = tester.getTopLeft(
        find.text('Cabang Cimahi Nonaktif'),
      );
      // U2-5 grid 2/3 kolom tablet: cabang aktif berada sebelum cabang nonaktif.
      expect(
        activePos.dy < inactivePos.dy ||
            (activePos.dy == inactivePos.dy && activePos.dx < inactivePos.dx),
        isTrue,
      );

      final activateBtn = find.widgetWithText(OutlinedButton, 'Aktifkan');
      await tester.ensureVisible(activateBtn);
      await tester.pumpAndSettle();
      await tester.tap(activateBtn);
      await tester.pumpAndSettle();

      expect(service.calls, contains('setBranchActive:b:true'));
      expect(find.text('Cabang Cimahi Nonaktif diaktifkan.'), findsOneWidget);
      // Kedua provider dimuat ulang sehingga tombol Aktifkan hilang dan kedua cabang aktif memakai Ubah + menu titik tiga.
      expect(find.widgetWithText(OutlinedButton, 'Aktifkan'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Ubah'), findsNWidgets(2));
    },
  );
}
