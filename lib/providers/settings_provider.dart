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
  /// Flag indicating whether settings have been loaded from disk
  final bool isLoaded;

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
    );
  }

  /// Move unscoped keys into the current user's namespace, then drop them
  /// so the next account on this device does not inherit them.
  Future<void> _migrateLegacyIfNeeded(
    SharedPreferences prefs,
    String userId,
  ) async {
    final alreadyScoped = prefs.containsKey(_scoped(userId, 'storeName')) ||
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
    await prefs.setString(_scoped(userId, 'storeAddress'), newState.storeAddress);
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
      await prefs.setString(_scoped(userId, 'printerName'), newState.printerName!);
    } else {
      await prefs.remove(_scoped(userId, 'printerName'));
    }
  }

  void updateStoreProfile({String? name, String? address, String? phone}) {
    updateSettings(state.copyWith(
      storeName: name,
      storeAddress: address,
      storePhone: phone,
    ));
  }

  void updateTax(bool enabled, String name, double rate) {
    updateSettings(state.copyWith(
      taxEnabled: enabled,
      taxName: name,
      taxRate: rate,
    ));
  }

  void updateReceiptType(String type) {
    updateSettings(state.copyWith(receiptType: type));
  }

  void updatePrinter(String? mac, String? name) {
    updateSettings(state.copyWith(
      printerMacAddress: mac,
      printerName: name,
    ));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
