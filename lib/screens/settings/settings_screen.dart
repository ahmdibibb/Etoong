import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../config/app_theme.dart';
import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import 'widgets/profile_card.dart';
import 'widgets/store_settings_section.dart';
import 'widgets/tax_settings_section.dart';
import 'widgets/printer_settings_section.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isInit = false;
  bool _isStoreExpanded = false;
  bool _isTaxExpanded = false;
  bool _isPrinterExpanded = false;

  bool _taxEnabledLocal = false;

  BlueThermalPrinter bluetooth = BlueThermalPrinter.instance;
  List<BluetoothDevice> _devices = [];
  BluetoothDevice? _selectedDevice;
  bool _isBluetoothOn = false;
  bool _isScanning = false;

  final _storeNameController = TextEditingController();
  final _storeAddressController = TextEditingController();
  final _storePhoneController = TextEditingController();
  final _taxNameController = TextEditingController();
  final _taxRateController = TextEditingController();

  @override
  void dispose() {
    _storeNameController.dispose();
    _storeAddressController.dispose();
    _storePhoneController.dispose();
    _taxNameController.dispose();
    _taxRateController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    bool? isOn = await bluetooth.isOn;
    if (mounted) setState(() => _isBluetoothOn = isOn ?? false);
  }

  Future<void> _scanPrinters() async {
    await Permission.bluetooth.request();
    await Permission.bluetoothScan.request();
    await Permission.bluetoothConnect.request();
    await Permission.location.request();

    setState(() {
      _isScanning = true;
      _devices = [];
    });
    try {
      List<BluetoothDevice> devices = await bluetooth.getBondedDevices();
      setState(() {
        _devices = devices;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal scan bluetooth: $e')));
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  /// Sync text controllers with settings loaded from SharedPreferences.
  /// Only syncs when settings are fully loaded (isLoaded == true) and
  /// only on the first successful load to avoid overwriting user edits.
  void _syncControllers(SettingsState settings) {
    if (!_isInit && settings.isLoaded) {
      _storeNameController.text = settings.storeName;
      _storeAddressController.text = settings.storeAddress;
      _storePhoneController.text = settings.storePhone;
      _taxNameController.text = settings.taxName;
      _taxRateController.text = settings.taxRate.toString();
      _taxEnabledLocal = settings.taxEnabled;
      
      // Auto-select matched device if any
      if (settings.printerMacAddress != null && _devices.isNotEmpty) {
        final match = _devices.where((d) => d.address == settings.printerMacAddress);
        _selectedDevice = match.isNotEmpty ? match.first : null;
      }

      _isInit = true;
    }
  }

  void _saveAllSettings() {
    // Validasi taxRate antara 0-100
    final taxRateRaw = double.tryParse(_taxRateController.text) ?? 11.0;
    final taxRate = taxRateRaw.clamp(0.0, 100.0);
    if (taxRateRaw != taxRate) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rate pajak harus antara 0-100%'),
          backgroundColor: Colors.orange,
        ),
      );
      _taxRateController.text = taxRate.toString();
      return;
    }

    final newState = SettingsState(
      storeName: _storeNameController.text,
      storeAddress: _storeAddressController.text,
      storePhone: _storePhoneController.text,
      taxEnabled: _taxEnabledLocal,
      taxName: _taxNameController.text.isEmpty ? 'PPN' : _taxNameController.text,
      taxRate: taxRate,
      receiptType: ref.read(settingsProvider).receiptType,
      printerMacAddress: _selectedDevice?.address ?? ref.read(settingsProvider).printerMacAddress,
      printerName: _selectedDevice?.name ?? ref.read(settingsProvider).printerName,
    );
    ref.read(settingsProvider.notifier).updateSettings(newState);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pengaturan berhasil disimpan!'),
        backgroundColor: AppTheme.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    
    // Sync initial controllers
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncControllers(settings);
    });

    // Light theme colors matching dashboard
    const bgColor = Color(0xFFF7F9FB);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  const AppHamburgerButton(),
                  const SizedBox(width: 14),
                  Text(
                    'Pengaturan',
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A2B48),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Profile card
              const ProfileCard(),

              const SizedBox(height: 24),

              // Store profile section
              StoreSettingsSection(
                isExpanded: _isStoreExpanded,
                onTap: () => setState(() => _isStoreExpanded = !_isStoreExpanded),
                storeNameController: _storeNameController,
                storeAddressController: _storeAddressController,
                storePhoneController: _storePhoneController,
              ),

              const SizedBox(height: 16),

              // Tax section
              TaxSettingsSection(
                isExpanded: _isTaxExpanded,
                onTap: () => setState(() => _isTaxExpanded = !_isTaxExpanded),
                taxEnabled: _taxEnabledLocal,
                onTaxEnabledChanged: (val) => setState(() => _taxEnabledLocal = val),
                taxNameController: _taxNameController,
                taxRateController: _taxRateController,
              ),

              const SizedBox(height: 16),

              // Printer section
              PrinterSettingsSection(
                isExpanded: _isPrinterExpanded,
                onTap: () => setState(() => _isPrinterExpanded = !_isPrinterExpanded),
                isBluetoothOn: _isBluetoothOn,
                isScanning: _isScanning,
                currentPrinterName: settings.printerName,
                devices: _devices,
                selectedDevice: _selectedDevice,
                onDeviceSelected: (device) => setState(() => _selectedDevice = device),
                onScanPressed: _scanPrinters,
                onSavePrinterPressed: () {
                  if (_selectedDevice != null) {
                    ref.read(settingsProvider.notifier).updatePrinter(_selectedDevice!.address, _selectedDevice!.name);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Printer tersimpan!')));
                  }
                },
              ),

              const SizedBox(height: 32),

              // Save button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saveAllSettings,
                  icon: const Icon(Icons.save, size: 20),
                  label: const Text('Simpan Pengaturan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A2B48),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Logout button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    ref.read(authNotifierProvider.notifier).signOut();
                  },
                  icon: const Icon(Icons.logout, size: 20),
                  label: const Text('Keluar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: const BorderSide(color: Color(0xFFEF4444)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
