import 'package:flutter/material.dart';
import '../../../config/app_theme.dart';
import 'settings_helpers.dart';

class TaxSettingsSection extends StatelessWidget {
  final bool isExpanded;
  final VoidCallback onTap;
  final bool taxEnabled;
  final ValueChanged<bool> onTaxEnabledChanged;
  final TextEditingController taxNameController;
  final TextEditingController taxRateController;

  const TaxSettingsSection({
    super.key,
    required this.isExpanded,
    required this.onTap,
    required this.taxEnabled,
    required this.onTaxEnabledChanged,
    required this.taxNameController,
    required this.taxRateController,
  });

  @override
  Widget build(BuildContext context) {
    return ExpandableSettingSection(
      icon: Icons.receipt_long,
      title: 'Pajak & Biaya',
      isExpanded: isExpanded,
      onTap: onTap,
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
                value: taxEnabled,
                onChanged: onTaxEnabledChanged,
                activeTrackColor: const Color(0xFF1A2B48).withValues(alpha: 0.5),
                activeThumbColor: const Color(0xFF1A2B48),
              ),
            ],
          ),
          if (taxEnabled) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SettingInputField(
                    label: 'Nama Pajak',
                    controller: taxNameController,
                    hint: 'PPN',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SettingInputField(
                    label: 'Rate (%)',
                    controller: taxRateController,
                    keyboardType: TextInputType.number,
                    hint: '11',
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
