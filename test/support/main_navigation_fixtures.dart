import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/product_category.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:supabase_flutter/supabase_flutter.dart';

const outletName = 'Cabang Utama Jalan Merdeka Nomor 123 Kelurahan Sukamaju';
const employeeName = 'Ratna Dewi Puspitasari Kusumawardani';

List<Branch> navigationBranches({
  String name = outletName,
  bool canManage = true,
}) => [
  Branch(
    id: 'outlet',
    organizationId: 'usaha',
    organizationName: 'Usaha Uji',
    name: name,
    inventoryEnabled: false,
    isActive: true,
    role: canManage ? StoreRole.owner : StoreRole.cashier,
    isCurrent: true,
    canManage: canManage,
  ),
  Branch(
    id: 'outlet-b',
    organizationId: 'usaha',
    organizationName: 'Usaha Uji',
    name: 'Cabang Barat',
    inventoryEnabled: false,
    isActive: true,
    role: canManage ? StoreRole.owner : StoreRole.cashier,
    isCurrent: false,
    canManage: canManage,
  ),
];

StoreAccess navigationAccess(String role) =>
    StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());

List<Override> mainNavigationOverrides({
  String role = StoreRole.owner,
  String userName = employeeName,
  String settingsName = 'Nama dari pengaturan',
  List<Branch>? branches,
  FutureOr<StoreAccess> Function()? loadAccess,
  StoreAccessNotifier Function()? accessNotifier,
  FutureOr<String?> Function(Ref)? loadToken,
  User? Function(Ref)? sessionUser,
  bool offline = false,
  bool hasProducts = true,
  bool fakeEmailMembers = true,
  bool fakeRegister = true,
  bool fakeBranches = true,
  bool fakeSettings = true,
  bool fakeProducts = true,
  bool fakeSales = true,
}) => [
  currentUserProvider.overrideWith(sessionUser ?? (_) => null),
  profileProvider.overrideWith(
    (_) => Profile(
      id: 'user-uji',
      fullName: userName,
      email: 'user@example.test',
      createdAt: DateTime(2026),
    ),
  ),
  if (fakeSettings) settingsProvider.overrideWith(() => _Settings(settingsName)),
  if (fakeBranches)
    branchesProvider.overrideWith(
      () => _Branches(
        branches ?? navigationBranches(canManage: role == StoreRole.owner),
      ),
    ),
  storeAccessProvider.overrideWith(
    accessNotifier ?? () => _Access(loadAccess ?? () => navigationAccess(role)),
  ),
  deviceTokenProvider.overrideWith(loadToken ?? (_) => null),
  isOfflineProvider.overrideWithValue(offline),
  if (fakeEmailMembers) hasEmailMembersProvider.overrideWithValue(false),
  if (fakeRegister)
    cashRegisterStatusProvider.overrideWithValue(
      CashRegisterStatus(
        role == StoreRole.staff
            ? CashRegisterMode.noPermission
            : CashRegisterMode.open,
      ),
    ),
  if (fakeProducts) productsProvider.overrideWith(() => _Products(hasProducts)),
  if (fakeProducts) productCategoriesProvider.overrideWith(_Categories.new),
  savedOrdersProvider.overrideWith(_SavedOrders.new),
  if (fakeRegister) activeShiftProvider.overrideWith(_ActiveShift.new),
  shiftHistoryProvider.overrideWith(_ShiftHistory.new),
  if (fakeRegister) authorizedRegistersProvider.overrideWith((_) => []),
  if (fakeSales) dailySalesProvider.overrideWith((_) => []),
  if (fakeSales) recentTransactionsProvider.overrideWith((_) => []),
  todayStatsProvider.overrideWith((_) => {'count': 0, 'total': 0}),
  todaySummaryProvider.overrideWithValue(
    AsyncError(StateError('Ringkasan tidak tersedia'), StackTrace.empty),
  ),
  reportDataProvider.overrideWith((_) => FinancialReport.fromJson({})),
];

class _Settings extends SettingsNotifier {
  _Settings(this.name);
  final String name;

  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeName: name, isLoaded: true);
}

class _Branches extends BranchesNotifier {
  _Branches(this.branches);
  final List<Branch> branches;

  @override
  Future<List<Branch>> build() async => branches;
}

class _Access extends StoreAccessNotifier {
  _Access(this.load);
  final FutureOr<StoreAccess> Function() load;

  @override
  Future<StoreAccess> build() async => load();
}

class _Products extends ProductsNotifier {
  _Products(this.hasProducts);
  final bool hasProducts;

  @override
  Future<List<Product>> build() async => [
    if (hasProducts)
      Product(
        id: 'kopi',
        name: 'Kopi Susu',
        category: 'Minuman',
        price: 15000,
        currentStock: 8,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
  ];
}

class _Categories extends ProductCategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => [];
}

class _SavedOrders extends SavedOrderNotifier {
  @override
  List<SavedOrder> build() => [];
}

class _ActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _ShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => [];
}
