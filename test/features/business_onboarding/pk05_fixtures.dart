import 'package:etoong/features/business_onboarding/models/business_onboarding.dart';
import 'package:etoong/features/business_onboarding/models/business_type.dart';
import 'package:etoong/features/business_onboarding/providers/business_onboarding_provider.dart';
import 'package:etoong/features/regions/models/region.dart';

const cafeLabel = 'Kafe / Kedai Kopi (coffee shop)';
const foodStallLabel = 'Warung dan Kedai Makanan';

const _appendixDTypes = {
  'food_beverage': [
    ('fnb_restaurant', 'Restoran / Rumah Makan'),
    ('fnb_cafe', cafeLabel),
    ('fnb_pizza', 'Toko Pizza dan Makanan Cepat Saji'),
    ('fnb_food_stall', foodStallLabel),
    ('fnb_drink_stall', 'Warung dan Kedai Minuman'),
    ('fnb_bakery', 'Toko Kue (Bakery)'),
    ('fnb_catering', 'Katering'),
    ('fnb_other', 'Usaha Makanan dan Minuman Lainnya'),
  ],
  'retail': [
    ('retail_grocery', 'Toko Kelontong'),
    ('retail_books', 'Toko Buku dan Alat Tulis'),
    ('retail_packaged_food', 'Toko Makanan dan Minuman Kemasan'),
    ('retail_pharmacy', 'Toko Obat / Apotek'),
    ('retail_cosmetics', 'Toko Kosmetik'),
    ('retail_fashion', 'Toko Pakaian dan Tekstil'),
    ('retail_electronics', 'Toko Perangkat Elektronik'),
    ('retail_other', 'Toko Lainnya'),
  ],
  'service': [
    ('service_automotive', 'Bengkel dan Otomotif'),
    ('service_beauty', 'Salon dan Barbershop'),
    ('service_laundry', 'Laundry'),
    ('service_other', 'Usaha Jasa Lainnya'),
  ],
  'other': [('other', 'Lainnya')],
};

Map<String, dynamic> catalogJson() => {
  'groups': [
    {'code': 'food_beverage', 'label': 'Kuliner', 'sort_order': 1},
    {'code': 'retail', 'label': 'Retail', 'sort_order': 2},
    {'code': 'service', 'label': 'Jasa', 'sort_order': 3},
    {'code': 'other', 'label': 'Lainnya', 'sort_order': 4},
  ],
  'types': [
    for (final group in _appendixDTypes.entries)
      for (final (index, (code, label)) in group.value.indexed)
        {
          'code': code,
          'label': label,
          'group_code': group.key,
          'sort_order': index + 1,
        },
  ],
  'templates': {
    'food_beverage': {
      'inventory_enabled': false,
      'is_service_default': false,
      'product_categories': ['Makanan', 'Minuman', 'Snack'],
      'expense_categories': ['Bahan Baku', 'Gas dan Listrik', 'Upah'],
    },
    'retail': {
      'inventory_enabled': true,
      'is_service_default': false,
      'product_categories': ['Umum'],
      'expense_categories': ['Pembelian Barang', 'Upah'],
    },
    'service': {
      'inventory_enabled': false,
      'is_service_default': true,
      'product_categories': ['Layanan', 'Suku Cadang atau Bahan'],
      'expense_categories': ['Bahan dan Suku Cadang'],
    },
    'other': {
      'inventory_enabled': false,
      'is_service_default': false,
      'product_categories': <String>[],
      'expense_categories': <String>[],
    },
  },
};

BusinessTypesCatalog buildCatalog() =>
    BusinessTypesCatalog.fromJson(catalogJson());

Map<String, dynamic> regionJson() => {
  'source': 'uji',
  'retrieved': '2026-11-20',
  'provinces': [
    {
      'code': '11',
      'name': 'Aceh',
      'regencies': [
        {'code': '11.01', 'name': 'Kabupaten Simeulue'},
        {'code': '11.71', 'name': 'Kota Banda Aceh'},
      ],
    },
    {
      'code': '12',
      'name': 'Sumatera Utara',
      'regencies': [
        {'code': '12.09', 'name': 'Kabupaten Asahan'},
      ],
    },
  ],
};

RegionCatalog buildRegions() => RegionCatalog.fromJson(regionJson());

BusinessOnboarding buildOnboarding({
  String? businessTypeCode = 'fnb_cafe',
  String? province,
  String? city,
  BusinessSetupStep step = BusinessSetupStep.needsBusinessProfile,
  String storeName = 'Toko Baru',
  String fullName = 'Siti Pemilik',
  String storeId = 'store-1',
}) {
  return BusinessOnboarding(
    profileId: 'profile-1',
    fullName: fullName,
    email: 'siti@example.com',
    storeId: storeId,
    storeName: storeName,
    businessType: null,
    businessTypeCode: businessTypeCode,
    province: province,
    city: city,
    address: 'Jl. Mawar 1',
    phone: '081234567890',
    step: step,
  );
}

class FakeBusinessOnboardingNotifier extends BusinessOnboardingNotifier {
  FakeBusinessOnboardingNotifier(
    this.initial, {
    this.loadError,
    this.saveInfoError,
    this.saveSettingsError,
  });

  final BusinessOnboarding? initial;
  final Object? loadError;
  final Object? saveInfoError;
  final Object? saveSettingsError;

  int builds = 0;
  int infoSaves = 0;
  int settingsSaves = 0;
  Map<String, Object?>? lastInfo;
  Map<String, Object?>? lastSettings;

  @override
  Future<BusinessOnboarding?> build() async {
    builds += 1;
    if (loadError != null) throw loadError!;
    return initial;
  }

  @override
  Future<BusinessOnboarding> saveBusinessInfo({
    required String ownerName,
    required String businessName,
    required String businessType,
    String? province,
    String? city,
    String? address,
    String? phone,
  }) async {
    infoSaves += 1;
    lastInfo = {
      'ownerName': ownerName,
      'businessName': businessName,
      'businessType': businessType,
      'province': province,
      'city': city,
      'address': address,
      'phone': phone,
    };
    if (saveInfoError != null) throw saveInfoError!;
    return initial ?? buildOnboarding();
  }

  @override
  Future<BusinessOnboarding> saveInitialSettings({
    required bool inventoryEnabled,
    required bool taxEnabled,
    double? taxRate,
  }) async {
    settingsSaves += 1;
    lastSettings = {
      'inventoryEnabled': inventoryEnabled,
      'taxEnabled': taxEnabled,
      'taxRate': taxRate,
    };
    if (saveSettingsError != null) throw saveSettingsError!;
    return initial ?? buildOnboarding(step: BusinessSetupStep.needsInitialSync);
  }
}
