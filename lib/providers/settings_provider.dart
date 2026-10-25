import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_provider.dart';

class SettingsState {
  final String storeName;
  final String storeAddress;
  final String storePhone;
  final bool taxEnabled;
  final String taxName;
  final double taxRate;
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
    storeName: '',
    storeAddress: '',
    storePhone: '',
    taxEnabled: false,
    taxName: 'PPN',
    taxRate: 11.0,
    receiptType: 'Pembayaran',
    printerMacAddress: null,
    printerName: null,
    isLoaded: false,
  );

  SettingsState copyWith({
    String? storeName,
    String? storeAddress,
    String? storePhone,
    bool? taxEnabled,
    String? taxName,
    double? taxRate,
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
      storeName: storeName ?? this.storeName,
      storeAddress: storeAddress ?? this.storeAddress,
      storePhone: storePhone ?? this.storePhone,
      taxEnabled: taxEnabled ?? this.taxEnabled,
      taxName: taxName ?? this.taxName,
      taxRate: taxRate ?? this.taxRate,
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
  static const _legacyKeys = [
    'storeName',
    'storeAddress',
    'storePhone',
    'taxEnabled',
    'taxName',
    'taxRate',
    'receiptType',
    'printerMacAddress',
    'printerName',
  ];

  String _scoped(String userId, String key) => 'u_${userId}_$key';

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
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return;

    await _migrateLegacyIfNeeded(prefs, userId);
    if (ref.read(currentUserIdProvider) != userId) return;

    state = SettingsState(
      storeName: prefs.getString(_scoped(userId, 'storeName')) ?? '',
      storeAddress: prefs.getString(_scoped(userId, 'storeAddress')) ?? '',
      storePhone: prefs.getString(_scoped(userId, 'storePhone')) ?? '',
      taxEnabled: prefs.getBool(_scoped(userId, 'taxEnabled')) ?? false,
      taxName: prefs.getString(_scoped(userId, 'taxName')) ?? 'PPN',
      taxRate: prefs.getDouble(_scoped(userId, 'taxRate')) ?? 11.0,
      receiptType:
          prefs.getString(_scoped(userId, 'receiptType')) ?? 'Pembayaran',
      printerMacAddress: prefs.getString(_scoped(userId, 'printerMacAddress')),
      printerName: prefs.getString(_scoped(userId, 'printerName')),
      isLoaded: true,
      dineInEnabled: prefs.getBool(_scoped(userId, 'dineInEnabled')) ?? true,
      takeAwayEnabled:
          prefs.getBool(_scoped(userId, 'takeAwayEnabled')) ?? true,
      deliveryEnabled:
          prefs.getBool(_scoped(userId, 'deliveryEnabled')) ?? false,
      openingHours:
          prefs.getString(_scoped(userId, 'openingHours')) ?? '08:00 - 22:00',
      qrisEnabled: prefs.getBool(_scoped(userId, 'qrisEnabled')) ?? true,
      transferEnabled:
          prefs.getBool(_scoped(userId, 'transferEnabled')) ?? true,
      bankName: prefs.getString(_scoped(userId, 'bankName')) ?? '',
      bankAccount: prefs.getString(_scoped(userId, 'bankAccount')) ?? '',
      bankAccountHolder:
          prefs.getString(_scoped(userId, 'bankAccountHolder')) ?? '',
      paperSize: prefs.getString(_scoped(userId, 'paperSize')) ?? '58mm',
      receiptFooter:
          prefs.getString(_scoped(userId, 'receiptFooter')) ??
          'Terima kasih atas kunjungan Anda!',
      selfPickupEnabled:
          prefs.getBool(_scoped(userId, 'selfPickupEnabled')) ?? true,
      courierEnabled: prefs.getBool(_scoped(userId, 'courierEnabled')) ?? false,
      standardDeliveryFee:
          prefs.getInt(_scoped(userId, 'standardDeliveryFee')) ?? 10000,
      taxInclusive: prefs.getBool(_scoped(userId, 'taxInclusive')) ?? false,
      serviceFeeEnabled:
          prefs.getBool(_scoped(userId, 'serviceFeeEnabled')) ?? false,
      serviceFeeName:
          prefs.getString(_scoped(userId, 'serviceFeeName')) ?? 'Biaya Layanan',
      serviceFeeRate: prefs.getDouble(_scoped(userId, 'serviceFeeRate')) ?? 5.0,
      packagingFeeEnabled:
          prefs.getBool(_scoped(userId, 'packagingFeeEnabled')) ?? false,
      packagingFeeName:
          prefs.getString(_scoped(userId, 'packagingFeeName')) ??
          'Biaya Kemasan',
      packagingFeeAmount:
          prefs.getInt(_scoped(userId, 'packagingFeeAmount')) ?? 2000,
      taxLastUpdated: prefs.getString(_scoped(userId, 'taxLastUpdated')) ?? '',
      taxLastUpdatedBy:
          prefs.getString(_scoped(userId, 'taxLastUpdatedBy')) ?? '',
    );
  }

  Future<void> _migrateLegacyIfNeeded(
    SharedPreferences prefs,
    String userId,
  ) async {
    final alreadyScoped =
        prefs.containsKey(_scoped(userId, 'storeName')) ||
        prefs.containsKey(_scoped(userId, 'taxEnabled'));
    if (alreadyScoped) return;

    final hasLegacy = _legacyKeys.any(prefs.containsKey);
    if (!hasLegacy) return;

    Future<void> copyString(String key) async {
      final value = prefs.getString(key);
      if (value != null) {
        await prefs.setString(_scoped(userId, key), value);
      }
    }

    Future<void> copyBool(String key) async {
      final value = prefs.getBool(key);
      if (value != null) {
        await prefs.setBool(_scoped(userId, key), value);
      }
    }

    Future<void> copyDouble(String key) async {
      final value = prefs.getDouble(key);
      if (value != null) {
        await prefs.setDouble(_scoped(userId, key), value);
      }
    }

    await copyString('storeName');
    await copyString('storeAddress');
    await copyString('storePhone');
    await copyBool('taxEnabled');
    await copyString('taxName');
    await copyDouble('taxRate');
    await copyString('receiptType');
    await copyString('printerMacAddress');
    await copyString('printerName');

    for (final key in _legacyKeys) {
      await prefs.remove(key);
    }
  }

  Future<void> updateSettings(SettingsState newState) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    state = newState.copyWith(isLoaded: true);
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return;

    await prefs.setString(_scoped(userId, 'storeName'), newState.storeName);
    await prefs.setString(
      _scoped(userId, 'storeAddress'),
      newState.storeAddress,
    );
    await prefs.setString(_scoped(userId, 'storePhone'), newState.storePhone);
    await prefs.setBool(_scoped(userId, 'taxEnabled'), newState.taxEnabled);
    await prefs.setString(_scoped(userId, 'taxName'), newState.taxName);
    await prefs.setDouble(_scoped(userId, 'taxRate'), newState.taxRate);
    await prefs.setString(_scoped(userId, 'receiptType'), newState.receiptType);
    if (newState.printerMacAddress != null) {
      await prefs.setString(
        _scoped(userId, 'printerMacAddress'),
        newState.printerMacAddress!,
      );
    } else {
      await prefs.remove(_scoped(userId, 'printerMacAddress'));
    }
    if (newState.printerName != null) {
      await prefs.setString(
        _scoped(userId, 'printerName'),
        newState.printerName!,
      );
    } else {
      await prefs.remove(_scoped(userId, 'printerName'));
    }

    await prefs.setBool(
      _scoped(userId, 'dineInEnabled'),
      newState.dineInEnabled,
    );
    await prefs.setBool(
      _scoped(userId, 'takeAwayEnabled'),
      newState.takeAwayEnabled,
    );
    await prefs.setBool(
      _scoped(userId, 'deliveryEnabled'),
      newState.deliveryEnabled,
    );
    await prefs.setString(
      _scoped(userId, 'openingHours'),
      newState.openingHours,
    );
    await prefs.setBool(_scoped(userId, 'qrisEnabled'), newState.qrisEnabled);
    await prefs.setBool(
      _scoped(userId, 'transferEnabled'),
      newState.transferEnabled,
    );
    await prefs.setString(_scoped(userId, 'bankName'), newState.bankName);
    await prefs.setString(_scoped(userId, 'bankAccount'), newState.bankAccount);
    await prefs.setString(
      _scoped(userId, 'bankAccountHolder'),
      newState.bankAccountHolder,
    );
    await prefs.setString(_scoped(userId, 'paperSize'), newState.paperSize);
    await prefs.setString(
      _scoped(userId, 'receiptFooter'),
      newState.receiptFooter,
    );
    await prefs.setBool(
      _scoped(userId, 'selfPickupEnabled'),
      newState.selfPickupEnabled,
    );
    await prefs.setBool(
      _scoped(userId, 'courierEnabled'),
      newState.courierEnabled,
    );
    await prefs.setInt(
      _scoped(userId, 'standardDeliveryFee'),
      newState.standardDeliveryFee,
    );

    await prefs.setBool(_scoped(userId, 'taxInclusive'), newState.taxInclusive);
    await prefs.setBool(
      _scoped(userId, 'serviceFeeEnabled'),
      newState.serviceFeeEnabled,
    );
    await prefs.setString(
      _scoped(userId, 'serviceFeeName'),
      newState.serviceFeeName,
    );
    await prefs.setDouble(
      _scoped(userId, 'serviceFeeRate'),
      newState.serviceFeeRate,
    );
    await prefs.setBool(
      _scoped(userId, 'packagingFeeEnabled'),
      newState.packagingFeeEnabled,
    );
    await prefs.setString(
      _scoped(userId, 'packagingFeeName'),
      newState.packagingFeeName,
    );
    await prefs.setInt(
      _scoped(userId, 'packagingFeeAmount'),
      newState.packagingFeeAmount,
    );
    await prefs.setString(
      _scoped(userId, 'taxLastUpdated'),
      newState.taxLastUpdated,
    );
    await prefs.setString(
      _scoped(userId, 'taxLastUpdatedBy'),
      newState.taxLastUpdatedBy,
    );
  }

  void updateStoreProfile({String? name, String? address, String? phone}) {
    updateSettings(
      state.copyWith(storeName: name, storeAddress: address, storePhone: phone),
    );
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
