import 'package:flutter/material.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import '../../../config/app_theme.dart';
import 'settings_helpers.dart';

class PrinterSettingsSection extends StatelessWidget {
  final bool isExpanded;
  final VoidCallback onTap;
  final bool isBluetoothOn;
  final bool isScanning;
  final String? currentPrinterName;
  final List<BluetoothDevice> devices;
  final BluetoothDevice? selectedDevice;
  final ValueChanged<BluetoothDevice?> onDeviceSelected;
  final VoidCallback onScanPressed;
  final VoidCallback onSavePrinterPressed;
  final VoidCallback? onPreviewReceiptPressed;

  const PrinterSettingsSection({
    super.key,
    required this.isExpanded,
    required this.onTap,
    required this.isBluetoothOn,
    required this.isScanning,
    required this.currentPrinterName,
    required this.devices,
    required this.selectedDevice,
    required this.onDeviceSelected,
    required this.onScanPressed,
    required this.onSavePrinterPressed,
    this.onPreviewReceiptPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ExpandableSettingSection(
      icon: Icons.print_rounded,
      title: 'Perangkat Printer',
      isExpanded: isExpanded,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isBluetoothOn)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.bluetooth_disabled, color: Colors.red, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bluetooth dimatikan.',
                      style: TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Printer Terpilih:',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              Text(
                currentPrinterName ?? 'Belum ada',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isScanning ? null : onScanPressed,
                  icon: isScanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bluetooth_searching, size: 18),
                  label: Text(isScanning ? 'Mencari...' : 'Scan Printer'),
                ),
              ),
              if (onPreviewReceiptPressed != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPreviewReceiptPressed,
                    icon: const Icon(Icons.receipt_long, size: 18),
                    label: const Text('Preview Struk'),
                  ),
                ),
              ],
            ],
          ),

          if (devices.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: devices.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final device = devices[index];
                  final isSelected = selectedDevice?.address == device.address;
                  return ListTile(
                    title: Text(
                      device.name ?? 'Unknown',
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: Text(
                      device.address ?? '',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppTheme.primary,
                          )
                        : null,
                    onTap: () => onDeviceSelected(device),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: selectedDevice == null
                        ? null
                        : onSavePrinterPressed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Simpan Printer'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
