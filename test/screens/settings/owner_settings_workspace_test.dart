import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/screens/settings/sheets/outlet_settings_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Outlet Kemang',
    isLoaded: true,
  );

  @override
  Future<bool> updateStoreProfile({
    String? name,
    String? address,
    String? phone,
  }) async {
    state = state.copyWith(
      storeName: name ?? state.storeName,
      storeAddress: address ?? state.storeAddress,
      storePhone: phone ?? state.storePhone,
    );
    return true;
  }
}

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: role,
    permissions: Perm.rolePermissions[role]!.toSet(),
  );
}

class _BranchesNotifier extends BranchesNotifier {
  _BranchesNotifier({
    this.organizationName = 'Usaha Kopi Nusantara',
    this.empty = false,
    this.profileError,
  });

  String organizationName;
  final bool empty;
  Object? profileError;
  String? updatedOrgId;
  String? updatedOrgName;

  @override
  Future<List<Branch>> build() async {
    if (empty) return const [];
    return [
      Branch(
        id: 'store-a',
        organizationId: 'org-a',
        organizationName: organizationName,
        name: 'Outlet Kemang',
        businessType: 'retail_store',
        inventoryEnabled: true,
        isActive: true,
        role: 'owner',
        isCurrent: true,
        canManage: true,
      ),
    ];
  }

  @override
  Future<String?> updateOrganizationProfile({
    required String organizationId,
    required String name,
  }) async {
    updatedOrgId = organizationId;
    updatedOrgName = name;
    if (profileError != null) {
      return profileError is PostgrestException
          ? (profileError as PostgrestException).message
          : 'Gagal menyimpan nama usaha.';
    }
    organizationName = name;
    state = AsyncData([
      for (final b in state.requireValue) b.copyWith(organizationName: name),
    ]);
    return null;
  }
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class _TeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [];
}

Future<(_BranchesNotifier, ProviderContainer)> _pump(
  WidgetTester tester, {
  String role = StoreRole.owner,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  bool offline = false,
  bool emptyBranches = false,
  Object? profileError,
  Widget? child,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final branches = _BranchesNotifier(
    empty: emptyBranches,
    profileError: profileError,
  );
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserProvider.overrideWithValue(null),
      isOfflineProvider.overrideWithValue(offline),
      branchesProvider.overrideWith(() => branches),
      cartProvider.overrideWith(_CartNotifier.new),
      settingsProvider.overrideWith(_SettingsNotifier.new),
      teamListProvider.overrideWith(_TeamNotifier.new),
      storeAccessProvider.overrideWith(() => _AccessNotifier(role)),
      registerManagementProvider.overrideWith(_RegistersNotifier.new),
      profileProvider.overrideWith(
        (ref) async => Profile(
          id: 'user-a',
          fullName: 'Pemilik',
          email: 'owner@example.com',
          storeId: 'store-a',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  if (workspace == OwnerWorkspace.outlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: child ?? const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (branches, container);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'F3-1 Pusat: kalimat penjelas per kelompok dan Profil Usaha memanggil updateOrganizationProfile',
    (tester) async {
      final (branches, _) = await _pump(tester, workspace: OwnerWorkspace.pusat);

      expect(find.text('PROFIL USAHA'), findsOneWidget);
      expect(find.text('TIM & HAK AKSES'), findsOneWidget);
      expect(find.text('PERANGKAT'), findsOneWidget);
      expect(find.text('AKUN & SESI'), findsOneWidget);

      expect(
        find.text('Atur identitas usaha yang berlaku untuk semua outlet.'),
        findsOneWidget,
      );
      expect(
        find.text('Kelola karyawan dan akses masuk tim Anda.'),
        findsOneWidget,
      );
      expect(
        find.text('Kelola perangkat kasir aktif dan kode pasang outlet.'),
        findsOneWidget,
      );
      expect(
        find.text('Lihat profil akun serta ubah atau pulihkan PIN Anda.'),
        findsOneWidget,
      );

      expect(find.text('Nama usaha'), findsOneWidget);
      expect(find.text('Usaha Kopi Nusantara'), findsOneWidget);

      await tester.tap(find.text('Nama usaha'));
      await tester.pumpAndSettle();

      expect(find.text('Ubah nama usaha'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Nama usaha wajib diisi.'), findsOneWidget);
      expect(branches.updatedOrgId, isNull);

      await tester.enterText(find.byType(TextFormField), 'Kopi Jaya Abadi');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();

      expect(branches.updatedOrgId, 'org-a');
      expect(branches.updatedOrgName, 'Kopi Jaya Abadi');
      expect(find.text('Kopi Jaya Abadi'), findsOneWidget);
      expect(find.text('Nama usaha berhasil diperbarui.'), findsOneWidget);
    },
  );

  testWidgets(
    'F3-1 Pusat: galat server dan offline/kosong pada Profil Usaha ditangani aman',
    (tester) async {
      await _pump(
        tester,
        workspace: OwnerWorkspace.pusat,
        profileError: const PostgrestException(
          code: '22023',
          message: 'Nama organisasi wajib diisi',
        ),
      );

      await tester.tap(find.text('Nama usaha'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Baru');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Nama organisasi wajib diisi'), findsOneWidget);
      expect(find.text('Ubah nama usaha'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        workspace: OwnerWorkspace.pusat,
        offline: true,
        emptyBranches: true,
      );
      expect(find.text('Nama usaha'), findsOneWidget);
      await tester.tap(find.text('Nama usaha'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah nama usaha'), findsNothing);
    },
  );

  testWidgets(
    'F3-1 Outlet: judul dan bagian menyebut nama outlet serta memakai alert perubahan Fase 1',
    (tester) async {
      await _pump(tester, workspace: OwnerWorkspace.outlet);

      expect(find.text('Pengaturan · Outlet Kemang'), findsOneWidget);
      expect(find.text('OPERASIONAL TOKO · Outlet Kemang'), findsOneWidget);
      expect(find.text('PERANGKAT KASIR · Outlet Kemang'), findsOneWidget);
      expect(find.text('TIM & PRESENSI · Outlet Kemang'), findsOneWidget);
      expect(
        find.text(
          'Atur profil outlet, rekening transfer, pajak, dan format struk.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Atur register kasir, laci perangkat ini, dan printer thermal.'),
        findsOneWidget,
      );
      expect(
        find.text('Kelola tim outlet dan pantau presensi karyawan.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Profil Toko'));
      await tester.pumpAndSettle();
      expect(find.byType(OutletSettingsSheet), findsOneWidget);
      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Simpan Informasi Outlet'),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Simpan Informasi Outlet'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Anda baru saja mengubah profil toko di outlet Outlet Kemang.'),
        findsOneWidget,
      );
    },
  );
}
