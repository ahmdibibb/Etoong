import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/receipt_service.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/outlet_change_notice.dart';

class PrinterSettingsSheet extends ConsumerStatefulWidget {
  const PrinterSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PrinterSettingsSheet(),
    );
  }

  @override
  ConsumerState<PrinterSettingsSheet> createState() =>
      _PrinterSettingsSheetState();
}

class _PrinterSettingsSheetState extends ConsumerState<PrinterSettingsSheet> {
  final BlueThermalPrinter _bluetooth = BlueThermalPrinter.instance;
  List<BluetoothDevice> _devices = [];
  BluetoothDevice? _selectedDevice;
  bool _isBluetoothOn = false;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    _checkBluetooth();
  }

  Future<void> _checkBluetooth() async {
    final bool? isOn = await _bluetooth.isOn;
    if (mounted) {
      setState(() => _isBluetoothOn = isOn ?? false);
      if (_isBluetoothOn) {
        _scanPrinters();
      }
    }
  }

  Future<void> _scanPrinters() async {
    setState(() => _isScanning = true);
    try {
      await Permission.bluetooth.request();
      await Permission.bluetoothScan.request();
      await Permission.bluetoothConnect.request();
      await Permission.location.request();

      final List<BluetoothDevice> bonded = await _bluetooth.getBondedDevices();
      final currentMac = ref.read(settingsProvider).printerMacAddress;

      BluetoothDevice? match;
      if (currentMac != null && bonded.isNotEmpty) {
        final matches = bonded.where((d) => d.address == currentMac);
        if (matches.isNotEmpty) match = matches.first;
      }

      if (mounted) {
        setState(() {
          _devices = bonded;
          _selectedDevice = match ?? (bonded.isNotEmpty ? bonded.first : null);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  void _savePrinter() {
    if (_selectedDevice != null) {
      final messenger = ScaffoldMessenger.of(context);
      ref
          .read(settingsProvider.notifier)
          .updatePrinter(_selectedDevice!.address, _selectedDevice!.name);
      Navigator.of(context).pop();
      showOutletChangeNotice(
        context,
        ref,
        'printer thermal',
        fallbackMessage:
            'Printer ${_selectedDevice!.name ?? "Thermal"} berhasil disimpan!',
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        messenger: messenger,
      );
    }
  }

  void _testPreview() {
    final settings = ref.read(settingsProvider);
    ReceiptService.showSampleReceiptDialog(context, settings);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E8FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.print_outlined,
                    color: Color(0xFF9333EA),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengaturan Printer',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Hubungkan printer thermal Bluetooth kasir',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Bluetooth state alert
            if (!_isBluetoothOn)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.bluetooth_disabled,
                      color: Color(0xFFEF4444),
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bluetooth nonaktif. Silakan aktifkan Bluetooth perangkat Anda.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Currently connected printer card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: settings.printerName != null
                          ? const Color(0xFF10B981)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Printer Tersimpan Saat Ini:',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          settings.printerName ?? 'Belum ada printer dipilih',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _testPreview,
                    icon: const Icon(Icons.receipt_long, size: 16),
                    label: const Text(
                      'Preview Struk',
                      style: TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1A2B48),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Scan / Refresh Button
            Row(
              children: [
                const Text(
                  'Perangkat Bluetooth Terpasang',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _isScanning ? null : _scanPrinters,
                  icon: _isScanning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 16),
                  label: Text(_isScanning ? 'Memindai...' : 'Pindai Ulang'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF9333EA),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // List of devices
            if (_devices.isEmpty && !_isScanning)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.print_disabled_outlined,
                      size: 36,
                      color: Color(0xFF94A3B8),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Tidak ada perangkat Bluetooth ditemukan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Pastikan printer thermal sudah dipasangkan (pair) di Pengaturan Bluetooth HP/Tablet Anda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _devices.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  itemBuilder: (context, index) {
                    final device = _devices[index];
                    final isSelected =
                        _selectedDevice?.address == device.address;

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
                      leading: Icon(
                        Icons.print_rounded,
                        color: isSelected
                            ? const Color(0xFF9333EA)
                            : const Color(0xFF64748B),
                        size: 22,
                      ),
                      title: Text(
                        device.name ?? 'Unknown Printer',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? const Color(0xFF9333EA)
                              : const Color(0xFF1E293B),
                        ),
                      ),
                      subtitle: Text(
                        device.address ?? '',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF9333EA),
                              size: 22,
                            )
                          : const Icon(
                              Icons.radio_button_unchecked,
                              color: Color(0xFFCBD5E1),
                              size: 22,
                            ),
                      onTap: () => setState(() => _selectedDevice = device),
                    );
                  },
                ),
              ),

            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _selectedDevice == null ? null : _savePrinter,
                icon: const Icon(Icons.check_circle_outline, size: 20),
                label: const Text(
                  'Simpan Printer Terpilih',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A2B48),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFCBD5E1),
                  disabledForegroundColor: Colors.white70,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
