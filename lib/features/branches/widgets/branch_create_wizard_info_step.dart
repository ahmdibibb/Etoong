import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../business_onboarding/models/business_type.dart';
import '../../business_onboarding/providers/business_types_provider.dart';
import '../../business_onboarding/widgets/searchable_picker_sheet.dart';
import '../../regions/models/region.dart';
import '../../regions/providers/region_provider.dart';
import '../controllers/branch_create_wizard_controller.dart';
import 'branch_create_wizard_picker_button.dart';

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
    final regions = ref.watch(regionCatalogProvider);
    final catalog = types.value;
    final availableTypes = catalog?.types ?? const <BusinessType>[];
    final currentType = availableTypes
        .where((type) => type.code == draft.businessType)
        .firstOrNull;
    final provinces = regions.value?.provinces ?? const <Province>[];
    final province = draft.province;
    final cities = province?.regencies ?? const <Regency>[];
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
        Text(
          'Lokasi (opsional)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        BranchCreateWizardPickerButton(
          label: 'Provinsi',
          value: province?.name,
          onPressed: provinces.isEmpty
              ? null
              : () async {
                  final selected = await showSearchablePicker<Province>(
                    context: context,
                    title: 'Pilih provinsi',
                    items: provinces,
                    labelOf: (item) => item.name,
                    valueOf: (item) => item.code,
                    selectedValue: province?.code,
                    searchHint: 'Cari provinsi',
                  );
                  if (context.mounted && selected != null) {
                    draft.chooseProvince(selected);
                  }
                },
        ),
        if (regions.isLoading && provinces.isEmpty)
          const Text('Memuat wilayah…')
        else if (provinces.isEmpty)
          TextButton(
            style: buttonStyle,
            onPressed: () => ref.invalidate(regionCatalogProvider),
            child: const Text('Muat ulang wilayah'),
          ),
        const SizedBox(height: 8),
        BranchCreateWizardPickerButton(
          label: 'Kota atau kabupaten',
          value: draft.city?.name,
          onPressed: cities.isEmpty
              ? null
              : () async {
                  final selected = await showSearchablePicker<Regency>(
                    context: context,
                    title: 'Pilih kota atau kabupaten',
                    items: cities,
                    labelOf: (item) => item.name,
                    valueOf: (item) => item.code,
                    selectedValue: draft.city?.code,
                    searchHint: 'Cari kota atau kabupaten',
                  );
                  if (!context.mounted || selected == null) return;
                  draft.city = selected;
                  onChanged();
                },
        ),
        if (province != null)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                style: buttonStyle,
                onPressed: () => draft.chooseProvince(null),
                child: const Text('Hapus provinsi'),
              ),
              if (draft.city != null)
                TextButton(
                  style: buttonStyle,
                  onPressed: () {
                    draft.city = null;
                    onChanged();
                  },
                  child: const Text('Hapus kota'),
                ),
            ],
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
