import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/store_service.dart';
import '../utils/app_logger.dart';
import 'auth_provider.dart';

class SettingsState {
  /// id toko aktif (profiles.store_id). Null jika user belum punya toko.
  final String? storeId;

  // ── Data toko: otoritas di tabel `stores` (Supabase) ──
  final String storeName;
  final String storeAddress;
  final String storePhone;
  final bool taxEnabled;
  final double taxRate;

  /// stores.inventory_enabled — fitur stok/inventaris per toko. Default OFF.
  final bool inventoryEnabled;

  // ── Preferensi lokal (SharedPreferences, per toko) ──
  final String taxName;
  final String receiptType;
  final String? printerMacAddress;
  final String? printerName;
  final bool isLoaded;

  // Order & Store Preferences
  final bool dineInEnabled;
  final bool takeAwayEnabled;
  final bool deliveryEnabled;
  final String openingHours;

  // Payment Preferences
  final bool qrisEnabled;
  final bool transferEnabled;
  final String bankName;
  final String bankAccount;
  final String bankAccountHolder;

  // Receipt & Printing Preferences
  final String paperSize;
  final String receiptFooter;

  // Shipping Preferences
  final bool selfPickupEnabled;
  final bool courierEnabled;
  final int standardDeliveryFee;

  // Tax & Additional Fees
  final bool taxInclusive;
  final bool serviceFeeEnabled;
  final String serviceFeeName;
  final double serviceFeeRate;
  final bool packagingFeeEnabled;
  final String packagingFeeName;
  final int packagingFeeAmount;
  final String taxLastUpdated;
  final String taxLastUpdatedBy;

  SettingsState({
    this.storeId,
    required this.storeName,
    required this.storeAddress,
    required this.storePhone,
    required this.taxEnabled,
    required this.taxName,
    required this.taxRate,
    required this.receiptType,
    this.printerMacAddress,
    this.printerName,
    this.isLoaded = false,
    this.inventoryEnabled = false,
    this.dineInEnabled = true,
    this.takeAwayEnabled = true,
    this.deliveryEnabled = false,
    this.openingHours = '08:00 - 22:00',
    this.qrisEnabled = true,
    this.transferEnabled = true,
    this.bankName = '',
    this.bankAccount = '',
    this.bankAccountHolder = '',
    this.paperSize = '58mm',
    this.receiptFooter = 'Terima kasih atas kunjungan Anda!',
    this.selfPickupEnabled = true,
    this.courierEnabled = false,
    this.standardDeliveryFee = 10000,
    this.taxInclusive = false,
    this.serviceFeeEnabled = false,
    this.serviceFeeName = 'Biaya Layanan',
    this.serviceFeeRate = 5.0,
    this.packagingFeeEnabled = false,
    this.packagingFeeName = 'Biaya Kemasan',
    this.packagingFeeAmount = 2000,
    this.taxLastUpdated = '',
    this.taxLastUpdatedBy = '',
  });

  factory SettingsState.initial() => SettingsState(
    storeId: null,
    storeName: '',
    storeAddress: '',
    storePhone: '',
    taxEnabled: false,
    taxName: 'PPN',
    taxRate: 11.0,
    receiptType: 'Pembayaran',
    printerMacAddress: null,
    printerName: null,
    inventoryEnabled: false,
    isLoaded: false,
  );

  SettingsState copyWith({
    String? storeId,
    String? storeName,
    String? storeAddress,
    String? storePhone,
    bool? taxEnabled,
    String? taxName,
    double? taxRate,
    bool? inventoryEnabled,
    String? receiptType,
    String? printerMacAddress,
    String? printerName,
    bool? isLoaded,
    bool? dineInEnabled,
    bool? takeAwayEnabled,
    bool? deliveryEnabled,
    String? openingHours,
    bool? qrisEnabled,
    bool? transferEnabled,
    String? bankName,
    String? bankAccount,
    String? bankAccountHolder,
    String? paperSize,
    String? receiptFooter,
    bool? selfPickupEnabled,
    bool? courierEnabled,
    int? standardDeliveryFee,
    bool? taxInclusive,
    bool? serviceFeeEnabled,
    String? serviceFeeName,
    double? serviceFeeRate,
    bool? packagingFeeEnabled,
    String? packagingFeeName,
    int? packagingFeeAmount,
    String? taxLastUpdated,
    String? taxLastUpdatedBy,
  }) {
    return SettingsState(
      storeId: storeId ?? this.storeId,
      storeName: storeName ?? this.storeName,
      storeAddress: storeAddress ?? this.storeAddress,
      storePhone: storePhone ?? this.storePhone,
      taxEnabled: taxEnabled ?? this.taxEnabled,
      taxName: taxName ?? this.taxName,
      taxRate: taxRate ?? this.taxRate,
      inventoryEnabled: inventoryEnabled ?? this.inventoryEnabled,
      receiptType: receiptType ?? this.receiptType,
      printerMacAddress: printerMacAddress ?? this.printerMacAddress,
      printerName: printerName ?? this.printerName,
      isLoaded: isLoaded ?? this.isLoaded,
      dineInEnabled: dineInEnabled ?? this.dineInEnabled,
      takeAwayEnabled: takeAwayEnabled ?? this.takeAwayEnabled,
      deliveryEnabled: deliveryEnabled ?? this.deliveryEnabled,
      openingHours: openingHours ?? this.openingHours,
      qrisEnabled: qrisEnabled ?? this.qrisEnabled,
      transferEnabled: transferEnabled ?? this.transferEnabled,
      bankName: bankName ?? this.bankName,
      bankAccount: bankAccount ?? this.bankAccount,
      bankAccountHolder: bankAccountHolder ?? this.bankAccountHolder,
      paperSize: paperSize ?? this.paperSize,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      selfPickupEnabled: selfPickupEnabled ?? this.selfPickupEnabled,
      courierEnabled: courierEnabled ?? this.courierEnabled,
      standardDeliveryFee: standardDeliveryFee ?? this.standardDeliveryFee,
      taxInclusive: taxInclusive ?? this.taxInclusive,
      serviceFeeEnabled: serviceFeeEnabled ?? this.serviceFeeEnabled,
      serviceFeeName: serviceFeeName ?? this.serviceFeeName,
      serviceFeeRate: serviceFeeRate ?? this.serviceFeeRate,
      packagingFeeEnabled: packagingFeeEnabled ?? this.packagingFeeEnabled,
      packagingFeeName: packagingFeeName ?? this.packagingFeeName,
      packagingFeeAmount: packagingFeeAmount ?? this.packagingFeeAmount,
      taxLastUpdated: taxLastUpdated ?? this.taxLastUpdated,
      taxLastUpdatedBy: taxLastUpdatedBy ?? this.taxLastUpdatedBy,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  final _storeService = StoreService();

  /// Key lama (tidak ber-scope) yang pernah ditulis versi aplikasi sebelumnya.
  static const List<String> _stringKeys = [
    'storeName',
    'storeAddress',
    'storePhone',
    'taxName',
    'receiptType',
    'printerMacAddress',
    'printerName',
    'openingHours',
    'bankName',
    'bankAccount',
    'bankAccountHolder',
    'paperSize',
    'receiptFooter',
    'serviceFeeName',
    'packagingFeeName',
    'taxLastUpdated',
    'taxLastUpdatedBy',
  ];

  static const List<String> _boolKeys = [
    'taxEnabled',
    'dineInEnabled',
    'takeAwayEnabled',
    'deliveryEnabled',
    'qrisEnabled',
    'transferEnabled',
    'selfPickupEnabled',
    'courierEnabled',
    'taxInclusive',
    'serviceFeeEnabled',
    'packagingFeeEnabled',
  ];

  static const List<String> _intKeys = [
    'standardDeliveryFee',
    'packagingFeeAmount',
  ];

  static const List<String> _doubleKeys = ['taxRate', 'serviceFeeRate'];

  /// Prefix lama per user: `u_{userId}`. Prefix baru per toko: `s_{storeId}`.
  /// Preferensi UI terikat ke toko, bukan ke akun.
  String _scope(String? storeId, String userId) =>
      storeId != null && storeId.isNotEmpty ? 's_$storeId' : 'u_$userId';

  String _scoped(String scope, String key) => '${scope}_$key';

  @override
  SettingsState build() {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return SettingsState.initial();
    }
    _loadSettings(userId);
    return SettingsState.initial();
  }

  Future<void> _loadSettings(String userId) async {
    // Data toko dibaca dari Supabase (otoritas), preferensi UI dari prefs.
    Map<String, dynamic>? store;
    try {
      store = await _storeService.fetchCurrentStore();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Gagal memuat data toko dari Supabase',
        tag: 'SettingsNotifier',
        error: e,
        stackTrace: stackTrace,
      );
    }
    if (ref.read(currentUserIdProvider) != userId) return;

    final storeId = store?['id'] as String?;
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return;

    final scope = _scope(storeId, userId);
    await _migrateLegacyIfNeeded(prefs, userId, scope);

    String str(String key, String fallback) =>
        prefs.getString(_scoped(scope, key)) ?? fallback;
    bool boolean(String key, bool fallback) =>
        prefs.getBool(_scoped(scope, key)) ?? fallback;
    int intVal(String key, int fallback) =>
        prefs.getInt(_scoped(scope, key)) ?? fallback;
    double doubleVal(String key, double fallback) =>
        prefs.getDouble(_scoped(scope, key)) ?? fallback;

    state = SettingsState(
      storeId: storeId,
      // Supabase adalah sumber kebenaran; prefs hanya cache/fallback offline.
      storeName: (store?['name'] as String?) ?? str('storeName', ''),
      storeAddress: (store?['address'] as String?) ?? str('storeAddress', ''),
      storePhone: (store?['phone'] as String?) ?? str('storePhone', ''),
      taxEnabled: (store?['tax_enabled'] as bool?) ?? boolean('taxEnabled', false),
      taxRate:
          (store?['tax_rate'] as num?)?.toDouble() ??
          doubleVal('taxRate', 11.0),
      inventoryEnabled:
          (store?['inventory_enabled'] as bool?) ?? boolean('inventoryEnabled', false),
      taxName: str('taxName', 'PPN'),
      receiptType: str('receiptType', 'Pembayaran'),
      printerMacAddress: prefs.getString(_scoped(scope, 'printerMacAddress')),
      printerName: prefs.getString(_scoped(scope, 'printerName')),
      isLoaded: true,
      dineInEnabled: boolean('dineInEnabled', true),
      takeAwayEnabled: boolean('takeAwayEnabled', true),
      deliveryEnabled: boolean('deliveryEnabled', false),
      openingHours: str('openingHours', '08:00 - 22:00'),
      qrisEnabled: boolean('qrisEnabled', true),
      transferEnabled: boolean('transferEnabled', true),
      bankName: str('bankName', ''),
      bankAccount: str('bankAccount', ''),
      bankAccountHolder: str('bankAccountHolder', ''),
      paperSize: str('paperSize', '58mm'),
      receiptFooter: str(
        'receiptFooter',
        'Terima kasih atas kunjungan Anda!',
      ),
      selfPickupEnabled: boolean('selfPickupEnabled', true),
      courierEnabled: boolean('courierEnabled', false),
      standardDeliveryFee: intVal('standardDeliveryFee', 10000),
      taxInclusive: boolean('taxInclusive', false),
      serviceFeeEnabled: boolean('serviceFeeEnabled', false),
      serviceFeeName: str('serviceFeeName', 'Biaya Layanan'),
      serviceFeeRate: doubleVal('serviceFeeRate', 5.0),
      packagingFeeEnabled: boolean('packagingFeeEnabled', false),
      packagingFeeName: str('packagingFeeName', 'Biaya Kemasan'),
      packagingFeeAmount: intVal('packagingFeeAmount', 2000),
      taxLastUpdated: str('taxLastUpdated', ''),
      taxLastUpdatedBy: str('taxLastUpdatedBy', ''),
    );
  }

  /// Migrasi key lama → key ber-scope toko. Sumber migrasi:
  /// 1) key tanpa prefix (versi paling lama), 2) prefix `u_{userId}`.
  Future<void> _migrateLegacyIfNeeded(
    SharedPreferences prefs,
    String userId,
    String scope,
  ) async {
    final alreadyScoped =
        prefs.containsKey(_scoped(scope, 'receiptType')) ||
        prefs.containsKey(_scoped(scope, 'taxName'));
    if (alreadyScoped) return;

    final legacyPrefix = 'u_${userId}_';

    for (final key in _stringKeys) {
      if (prefs.containsKey(_scoped(scope, key))) continue;
      final value =
          prefs.getString('$legacyPrefix$key') ?? prefs.getString(key);
      if (value != null) await prefs.setString(_scoped(scope, key), value);
    }
    for (final key in _boolKeys) {
      if (prefs.containsKey(_scoped(scope, key))) continue;
      final value = prefs.getBool('$legacyPrefix$key') ?? prefs.getBool(key);
      if (value != null) await prefs.setBool(_scoped(scope, key), value);
    }
    for (final key in _intKeys) {
      if (prefs.containsKey(_scoped(scope, key))) continue;
      final value = prefs.getInt('$legacyPrefix$key') ?? prefs.getInt(key);
      if (value != null) await prefs.setInt(_scoped(scope, key), value);
    }
    for (final key in _doubleKeys) {
      if (prefs.containsKey(_scoped(scope, key))) continue;
      final value =
          prefs.getDouble('$legacyPrefix$key') ?? prefs.getDouble(key);
      if (value != null) await prefs.setDouble(_scoped(scope, key), value);
    }

    // Key lama tidak berlaku lagi: setting toko sudah pindah ke Supabase.
    final legacyKeys = [
      ..._stringKeys,
      ..._boolKeys,
      ..._intKeys,
      ..._doubleKeys,
    ];
    for (final key in legacyKeys) {
      await prefs.remove('$legacyPrefix$key');
      await prefs.remove(key);
    }
  }

  /// Push perubahan field toko ke Supabase.
  ///
  /// Mengembalikan `false` bila gagal agar pemanggil bisa menahan state lokal
  /// dan membiarkan pengguna mencoba menyimpan ulang.
  Future<bool> _pushStoreChanges(
    Map<String, dynamic> changes, {
    String? storeId,
  }) async {
    if (changes.isEmpty) return true;
    final id = storeId ?? state.storeId;
    if (id == null || id.isEmpty) return false;
    try {
      await _storeService.updateStore(id, changes);
      return true;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Gagal menyimpan pengaturan toko ke Supabase',
        tag: 'SettingsNotifier',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// Simpan state. Field toko/pajak/inventaris dikirim ke Supabase,
  /// sisanya tetap sebagai preferensi lokal (per toko).
  ///
  /// Urutannya sengaja: push ke server DULU, baru state lokal diperbarui.
  /// Jika push gagal, state tetap seperti semula sehingga percobaan simpan
  /// berikutnya tidak terhalang oleh diffing `newState == previous`.
  Future<bool> updateSettings(SettingsState newState) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return false;

    final previous = state;
    final storeId = newState.storeId ?? previous.storeId;

    // ── 1. Push field toko ke Supabase ──
    final changes = <String, dynamic>{
      if (newState.storeName != previous.storeName) 'name': newState.storeName,
      if (newState.storeAddress != previous.storeAddress)
        'address': newState.storeAddress,
      if (newState.storePhone != previous.storePhone)
        'phone': newState.storePhone,
      if (newState.taxEnabled != previous.taxEnabled)
        'tax_enabled': newState.taxEnabled,
      if (newState.taxRate != previous.taxRate) 'tax_rate': newState.taxRate,
      if (newState.inventoryEnabled != previous.inventoryEnabled)
        'inventory_enabled': newState.inventoryEnabled,
    };

    final pushed = await _pushStoreChanges(changes, storeId: storeId);
    if (!pushed) return false;

    // Server sudah menerima perubahan: sekarang state lokal aman diperbarui.
    state = newState.copyWith(isLoaded: true, storeId: storeId);

    // ── 2. Simpan preferensi lokal (scope per toko) ──
    final scope = _scope(storeId, userId);
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return false;

    // Cache field toko agar tampilan tetap benar saat offline.
    await prefs.setString(_scoped(scope, 'storeName'), newState.storeName);
    await prefs.setString(_scoped(scope, 'storeAddress'), newState.storeAddress);
    await prefs.setString(_scoped(scope, 'storePhone'), newState.storePhone);
    await prefs.setBool(_scoped(scope, 'taxEnabled'), newState.taxEnabled);
    await prefs.setDouble(_scoped(scope, 'taxRate'), newState.taxRate);
    await prefs.setBool(
      _scoped(scope, 'inventoryEnabled'),
      newState.inventoryEnabled,
    );

    await prefs.setString(_scoped(scope, 'taxName'), newState.taxName);
    await prefs.setString(_scoped(scope, 'receiptType'), newState.receiptType);
    if (newState.printerMacAddress != null) {
      await prefs.setString(
        _scoped(scope, 'printerMacAddress'),
        newState.printerMacAddress!,
      );
    } else {
      await prefs.remove(_scoped(scope, 'printerMacAddress'));
    }
    if (newState.printerName != null) {
      await prefs.setString(
        _scoped(scope, 'printerName'),
        newState.printerName!,
      );
    } else {
      await prefs.remove(_scoped(scope, 'printerName'));
    }

    await prefs.setBool(_scoped(scope, 'dineInEnabled'), newState.dineInEnabled);
    await prefs.setBool(
      _scoped(scope, 'takeAwayEnabled'),
      newState.takeAwayEnabled,
    );
    await prefs.setBool(
      _scoped(scope, 'deliveryEnabled'),
      newState.deliveryEnabled,
    );
    await prefs.setString(_scoped(scope, 'openingHours'), newState.openingHours);
    await prefs.setBool(_scoped(scope, 'qrisEnabled'), newState.qrisEnabled);
    await prefs.setBool(
      _scoped(scope, 'transferEnabled'),
      newState.transferEnabled,
    );
    await prefs.setString(_scoped(scope, 'bankName'), newState.bankName);
    await prefs.setString(_scoped(scope, 'bankAccount'), newState.bankAccount);
    await prefs.setString(
      _scoped(scope, 'bankAccountHolder'),
      newState.bankAccountHolder,
    );
    await prefs.setString(_scoped(scope, 'paperSize'), newState.paperSize);
    await prefs.setString(
      _scoped(scope, 'receiptFooter'),
      newState.receiptFooter,
    );
    await prefs.setBool(
      _scoped(scope, 'selfPickupEnabled'),
      newState.selfPickupEnabled,
    );
    await prefs.setBool(_scoped(scope, 'courierEnabled'), newState.courierEnabled);
    await prefs.setInt(
      _scoped(scope, 'standardDeliveryFee'),
      newState.standardDeliveryFee,
    );

    await prefs.setBool(_scoped(scope, 'taxInclusive'), newState.taxInclusive);
    await prefs.setBool(
      _scoped(scope, 'serviceFeeEnabled'),
      newState.serviceFeeEnabled,
    );
    await prefs.setString(
      _scoped(scope, 'serviceFeeName'),
      newState.serviceFeeName,
    );
    await prefs.setDouble(
      _scoped(scope, 'serviceFeeRate'),
      newState.serviceFeeRate,
    );
    await prefs.setBool(
      _scoped(scope, 'packagingFeeEnabled'),
      newState.packagingFeeEnabled,
    );
    await prefs.setString(
      _scoped(scope, 'packagingFeeName'),
      newState.packagingFeeName,
    );
    await prefs.setInt(
      _scoped(scope, 'packagingFeeAmount'),
      newState.packagingFeeAmount,
    );
    await prefs.setString(
      _scoped(scope, 'taxLastUpdated'),
      newState.taxLastUpdated,
    );
    await prefs.setString(
      _scoped(scope, 'taxLastUpdatedBy'),
      newState.taxLastUpdatedBy,
    );

    return true;
  }

  /// Simpan identitas outlet ke Supabase.
  ///
  /// `true` = tersimpan (atau tidak ada perubahan). `false` = gagal di server
  /// dan state lokal sengaja TIDAK diubah agar pengguna bisa mencoba lagi.
  Future<bool> updateStoreProfile({
    String? name,
    String? address,
    String? phone,
  }) {
    return updateSettings(
      state.copyWith(storeName: name, storeAddress: address, storePhone: phone),
    );
  }

  /// Toggle fitur manajemen stok/inventaris untuk toko aktif.
  Future<bool> updateInventoryEnabled(bool enabled) {
    return updateSettings(state.copyWith(inventoryEnabled: enabled));
  }

  void updateTax(bool enabled, String name, double rate) {
    updateSettings(
      state.copyWith(taxEnabled: enabled, taxName: name, taxRate: rate),
    );
  }

  void updateTaxAndFees({
    bool? taxEnabled,
    String? taxName,
    double? taxRate,
    bool? taxInclusive,
    bool? serviceFeeEnabled,
    String? serviceFeeName,
    double? serviceFeeRate,
    bool? packagingFeeEnabled,
    String? packagingFeeName,
    int? packagingFeeAmount,
    String? lastUpdated,
    String? lastUpdatedBy,
  }) {
    updateSettings(
      state.copyWith(
        taxEnabled: taxEnabled,
        taxName: taxName,
        taxRate: taxRate,
        taxInclusive: taxInclusive,
        serviceFeeEnabled: serviceFeeEnabled,
        serviceFeeName: serviceFeeName,
        serviceFeeRate: serviceFeeRate,
        packagingFeeEnabled: packagingFeeEnabled,
        packagingFeeName: packagingFeeName,
        packagingFeeAmount: packagingFeeAmount,
        taxLastUpdated: lastUpdated,
        taxLastUpdatedBy: lastUpdatedBy,
      ),
    );
  }

  void updateReceiptType(String type) {
    updateSettings(state.copyWith(receiptType: type));
  }

  void updatePrinter(String? mac, String? name) {
    updateSettings(state.copyWith(printerMacAddress: mac, printerName: name));
  }

  void updateOrderMethods({
    bool? dineIn,
    bool? takeAway,
    bool? delivery,
    String? openingHours,
  }) {
    updateSettings(
      state.copyWith(
        dineInEnabled: dineIn,
        takeAwayEnabled: takeAway,
        deliveryEnabled: delivery,
        openingHours: openingHours,
      ),
    );
  }

  void updatePaymentMethods({
    bool? qris,
    bool? transfer,
    String? bankName,
    String? bankAccount,
    String? bankAccountHolder,
  }) {
    updateSettings(
      state.copyWith(
        qrisEnabled: qris,
        transferEnabled: transfer,
        bankName: bankName,
        bankAccount: bankAccount,
        bankAccountHolder: bankAccountHolder,
      ),
    );
  }

  void updateReceiptSettings({
    String? paperSize,
    String? receiptFooter,
    String? receiptType,
  }) {
    updateSettings(
      state.copyWith(
        paperSize: paperSize,
        receiptFooter: receiptFooter,
        receiptType: receiptType,
      ),
    );
  }

  void updateShippingMethods({
    bool? selfPickup,
    bool? courier,
    int? courierFee,
  }) {
    updateSettings(
      state.copyWith(
        selfPickupEnabled: selfPickup,
        courierEnabled: courier,
        standardDeliveryFee: courierFee,
      ),
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
