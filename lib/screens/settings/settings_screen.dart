import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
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
    final profileAsync = ref.watch(profileProvider);
    final settings = ref.watch(settingsProvider);
    
    // Sync initial controllers
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncControllers(settings);
    });

    // Light theme colors matching dashboard
    const bgColor = Color(0xFFF7F9FB);
    const cardColor = Colors.white;
    const textPrimary = Color(0xFF1A2B48);
    const textSecondary = Color(0xFF6B7280);
    const accentColor = Color(0xFF1A2B48);
    const borderColor = Color(0xFFE5E7EB);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Text(
                'Pengaturan',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 24),

              // Profile card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor,
                      ),
                      child: const Icon(Icons.person,
                          color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: profileAsync.when(
                        data: (profile) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile?.fullName ?? 'Pengguna',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              profile?.email ?? '',
                              style: const TextStyle(
                                fontSize: 14,
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                        loading: () => const Text('Loading...',
                            style: TextStyle(color: textSecondary)),
                        error: (_, __) => const Text('Pengguna',
                            style: TextStyle(color: textSecondary)),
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
                          activeTrackColor: const Color(0xFF1A2B48).withValues(alpha: 0.5),
                          activeColor: const Color(0xFF1A2B48),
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

  Widget _expandableSection({
    required IconData icon,
    required String title,
    required bool isExpanded,
    required VoidCallback onTap,
    required Widget child,
  }) {
    const cardColor = Colors.white;
    const textPrimary = Color(0xFF1A2B48);
    const textSecondary = Color(0xFF6B7280);
    const accentColor = Color(0xFF1A2B48);
    const borderColor = Color(0xFFE5E7EB);
    
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
                Icon(
                  isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  color: textSecondary,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: child,
          ),
        ],
      ],
    );
  }

  Widget _inputField(String label, TextEditingController controller,
      {String? hint, TextInputType? keyboardType, ValueChanged<String>? onChanged}) {
    const textPrimary = Color(0xFF1A2B48);
    const textSecondary = Color(0xFF6B7280);
    const bgColor = Color(0xFFF7F9FB);
    const borderColor = Color(0xFFE5E7EB);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14, color: textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: textSecondary, fontSize: 14),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            filled: true,
            fillColor: bgColor,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: textPrimary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
