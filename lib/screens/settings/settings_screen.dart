import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';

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
    setState(() => _isBluetoothOn = isOn ?? false);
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
      setState(() => _isScanning = false);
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
        try {
          _selectedDevice = _devices.firstWhere((d) => d.address == settings.printerMacAddress);
        } catch (_) {}
      }

      _isInit = true;
    }
  }

  void _saveAllSettings() {
    final newState = SettingsState(
      storeName: _storeNameController.text,
      storeAddress: _storeAddressController.text,
      storePhone: _storePhoneController.text,
      taxEnabled: _taxEnabledLocal,
      taxName: _taxNameController.text.isEmpty ? 'PPN' : _taxNameController.text,
      taxRate: double.tryParse(_taxRateController.text) ?? 11.0,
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
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);
    
    // Sync initial controllers
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncControllers(settings);
    });

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              const Text(
                'Pengaturan',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 20),

              // Profile card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.navyDark,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: AppTheme.primary, width: 2),
                        color: AppTheme.navyMedium,
                      ),
                      child: const Icon(Icons.person,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: profileAsync.when(
                        data: (profile) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile?.fullName ?? 'Pengguna',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              profile?.email ?? '',
                              style: TextStyle(
                                fontSize: 13,
                                color:
                                    Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                        loading: () => const Text('Loading...',
                            style: TextStyle(color: Colors.white)),
                        error: (_, __) => const Text('Pengguna',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Store profile section
              _expandableSection(
                icon: Icons.storefront,
                title: 'Profil Toko',
                isExpanded: _isStoreExpanded,
                onTap: () => setState(() => _isStoreExpanded = !_isStoreExpanded),
                child: Column(
                  children: [
                    _inputField('Nama Toko', _storeNameController, hint: 'Masukkan nama toko'),
                    const SizedBox(height: 12),
                    _inputField('Alamat', _storeAddressController, hint: 'Masukkan alamat toko'),
                    const SizedBox(height: 12),
                    _inputField('Nomor Telepon', _storePhoneController, hint: 'Masukkan nomor telepon', keyboardType: TextInputType.phone),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Tax section
              _expandableSection(
                icon: Icons.receipt_long,
                title: 'Pajak & Biaya',
                isExpanded: _isTaxExpanded,
                onTap: () => setState(() => _isTaxExpanded = !_isTaxExpanded),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Aktifkan Pajak',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              'Tambahkan pajak ke transaksi',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                        Switch(
                          value: _taxEnabledLocal,
                          onChanged: (val) => setState(() => _taxEnabledLocal = val),
                          activeColor: AppTheme.primary,
                        ),
                      ],
                    ),
                    if (_taxEnabledLocal) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _inputField('Nama Pajak', _taxNameController, hint: 'PPN'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _inputField('Rate (%)', _taxRateController, keyboardType: TextInputType.number, hint: '11'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Printer section
              _expandableSection(
                icon: Icons.print_rounded,
                title: 'Perangkat Printer',
                isExpanded: _isPrinterExpanded,
                onTap: () => setState(() => _isPrinterExpanded = !_isPrinterExpanded),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!_isBluetoothOn)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(8)),
                        child: const Row(
                          children: [
                            Icon(Icons.bluetooth_disabled, color: Colors.red, size: 20),
                            SizedBox(width: 8),
                            Expanded(child: Text('Bluetooth dimatikan.', style: TextStyle(color: Colors.red, fontSize: 13))),
                          ],
                        ),
                      ),
                    
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Printer Terpilih:', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                        Text(
                          settings.printerName ?? 'Belum ada',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isScanning ? null : _scanPrinters,
                        icon: _isScanning 
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.bluetooth_searching, size: 18),
                        label: Text(_isScanning ? 'Mencari...' : 'Scan Printer Paired'),
                      ),
                    ),
                    
                    if (_devices.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: AppTheme.border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _devices.length,
                          separatorBuilder: (context, index) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final device = _devices[index];
                            final isSelected = _selectedDevice?.address == device.address;
                            return ListTile(
                              title: Text(device.name ?? 'Unknown', style: const TextStyle(fontSize: 14)),
                              subtitle: Text(device.address ?? '', style: const TextStyle(fontSize: 11)),
                              trailing: isSelected 
                                  ? const Icon(Icons.check_circle, color: AppTheme.primary)
                                  : null,
                              onTap: () {
                                setState(() {
                                  _selectedDevice = device;
                                });
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _selectedDevice == null ? null : () {
                                ref.read(settingsProvider.notifier).updatePrinter(_selectedDevice!.address, _selectedDevice!.name);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Printer tersimpan!')));
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.white),
                              child: const Text('Simpan Printer'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Save button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saveAllSettings,
                  icon: const Icon(Icons.save, size: 18),
                  label: const Text('Simpan Pengaturan'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Logout button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    ref.read(authNotifierProvider.notifier).signOut();
                  },
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Keluar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.error,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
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

  Widget _expandableSection({
    required IconData icon,
    required String title,
    required bool isExpanded,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primarySurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, color: AppTheme.primary, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              Icon(
                isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                color: AppTheme.textSecondary,
              ),
            ],
          ),
        ),
        if (isExpanded) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: AppTheme.shadowSm,
              border: Border.all(color: AppTheme.border.withValues(alpha: 0.5)),
            ),
            child: child,
          ),
        ],
      ],
    );
  }

  Widget _inputField(String label, TextEditingController controller,
      {String? hint, TextInputType? keyboardType, ValueChanged<String>? onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            filled: true,
            fillColor: AppTheme.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
          ),
        ),
      ],
    );
  }
}
