import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../business_onboarding/models/business_type.dart';
import '../../business_onboarding/providers/business_types_provider.dart';
import '../../business_onboarding/widgets/searchable_picker_sheet.dart';
import '../controllers/branch_create_wizard_controller.dart';
import 'branch_create_wizard_picker_button.dart';
import 'branch_location_fields.dart';

class BranchCreateWizardInfoStep extends ConsumerWidget {
  const BranchCreateWizardInfoStep({
    super.key,
    required this.draft,
    required this.onChanged,
  });

  final BranchCreateWizardController draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final types = ref.watch(businessTypesProvider);
    final catalog = types.value;
    final availableTypes = catalog?.types ?? const <BusinessType>[];
    final currentType = availableTypes
        .where((type) => type.code == draft.businessType)
        .firstOrNull;
    final buttonStyle = TextButton.styleFrom(minimumSize: const Size(48, 48));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          initialValue: draft.name,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Nama outlet'),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) =>
              value?.trim().isNotEmpty == true ? null : 'Isi nama outlet.',
          onChanged: (value) {
            draft.name = value;
            onChanged();
          },
        ),
        const SizedBox(height: 16),
        BranchCreateWizardPickerButton(
          label: 'Jenis usaha',
          value: currentType?.label,
          onPressed: availableTypes.isEmpty
              ? null
              : () async {
                  final selected = await showSearchablePicker<BusinessType>(
                    context: context,
                    title: 'Pilih jenis usaha',
                    items: availableTypes,
                    labelOf: (type) => type.label,
                    valueOf: (type) => type.code,
                    subtitleOf: (type) => catalog!.groupLabel(type.groupCode),
                    selectedValue: draft.businessType,
                    searchHint: 'Cari jenis usaha',
                  );
                  if (!context.mounted || selected == null) return;
                  draft.businessType = selected.code;
                  onChanged();
                },
        ),
        if (types.isLoading && availableTypes.isEmpty)
          const Text('Memuat jenis usaha…')
        else if (availableTypes.isEmpty)
          TextButton(
            style: buttonStyle,
            onPressed: () => ref.invalidate(businessTypesProvider),
            child: const Text('Muat ulang jenis usaha'),
          ),
        const SizedBox(height: 16),
        BranchLocationFields(
          provinceName: draft.province?.name,
          cityName: draft.city?.name,
          onProvinceSelected: (selected) => draft.chooseProvince(selected),
          onCitySelected: (selected) {
            draft.city = selected;
            onChanged();
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: draft.address,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Alamat'),
          onChanged: (value) => draft.address = value,
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: draft.phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Nomor telepon'),
          onChanged: (value) => draft.phone = value,
        ),
      ],
    );
  }
}
