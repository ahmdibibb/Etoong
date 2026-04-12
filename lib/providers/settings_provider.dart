import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  @override
  SettingsState build() {
    _loadSettings();
    return SettingsState.initial();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    // Update state with loaded values and mark as loaded
    state = SettingsState(
      storeName: prefs.getString('storeName') ?? '',
      storeAddress: prefs.getString('storeAddress') ?? '',
      storePhone: prefs.getString('storePhone') ?? '',
      taxEnabled: prefs.getBool('taxEnabled') ?? false,
      taxName: prefs.getString('taxName') ?? 'PPN',
      taxRate: prefs.getDouble('taxRate') ?? 11.0,
      receiptType: prefs.getString('receiptType') ?? 'Pembayaran',
      printerMacAddress: prefs.getString('printerMacAddress'),
      printerName: prefs.getString('printerName'),
      isLoaded: true,
    );
  }

  Future<void> updateSettings(SettingsState newState) async {
    state = newState.copyWith(isLoaded: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('storeName', newState.storeName);
    await prefs.setString('storeAddress', newState.storeAddress);
    await prefs.setString('storePhone', newState.storePhone);
    await prefs.setBool('taxEnabled', newState.taxEnabled);
    await prefs.setString('taxName', newState.taxName);
    await prefs.setDouble('taxRate', newState.taxRate);
    await prefs.setString('receiptType', newState.receiptType);
    if (newState.printerMacAddress != null) {
      await prefs.setString('printerMacAddress', newState.printerMacAddress!);
    } else {
      await prefs.remove('printerMacAddress');
    }
    if (newState.printerName != null) {
      await prefs.setString('printerName', newState.printerName!);
    } else {
      await prefs.remove('printerName');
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
    // Using copyWith ensures we don't accidentally lose other fields
    updateSettings(state.copyWith(
      printerMacAddress: mac,
      printerName: name,
    ));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
