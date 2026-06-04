import 'package:flutter/material.dart';
import 'settings_helpers.dart';

class StoreSettingsSection extends StatelessWidget {
  final bool isExpanded;
  final VoidCallback onTap;
  final TextEditingController storeNameController;
  final TextEditingController storeAddressController;
  final TextEditingController storePhoneController;

  const StoreSettingsSection({
    super.key,
    required this.isExpanded,
    required this.onTap,
    required this.storeNameController,
    required this.storeAddressController,
    required this.storePhoneController,
  });

  @override
  Widget build(BuildContext context) {
    return ExpandableSettingSection(
      icon: Icons.storefront,
      title: 'Profil Toko',
      isExpanded: isExpanded,
      onTap: onTap,
      child: Column(
        children: [
          SettingInputField(
            label: 'Nama Toko',
            controller: storeNameController,
            hint: 'Masukkan nama toko',
          ),
          const SizedBox(height: 12),
          SettingInputField(
            label: 'Alamat',
            controller: storeAddressController,
            hint: 'Masukkan alamat toko',
          ),
          const SizedBox(height: 12),
          SettingInputField(
            label: 'Nomor Telepon',
            controller: storePhoneController,
            hint: 'Masukkan nomor telepon',
            keyboardType: TextInputType.phone,
          ),
        ],
      ),
    );
  }
}
