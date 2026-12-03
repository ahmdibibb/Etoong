import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../business_onboarding/widgets/searchable_picker_sheet.dart';
import '../../regions/models/region.dart';
import '../../regions/providers/region_provider.dart';
import 'branch_create_wizard_picker_button.dart';

/// Pemilih wilayah outlet bersama (Provinsi, Kota/Kabupaten, dan aksi hapus)
/// yang dipakai oleh wizard pembuatan cabang maupun form ubah cabang (U4-3).
class BranchLocationFields extends ConsumerWidget {
  const BranchLocationFields({
    super.key,
    required this.provinceName,
    required this.cityName,
    required this.onProvinceSelected,
    required this.onCitySelected,
    this.enabled = true,
  });

  final String? provinceName;
  final String? cityName;
  final bool enabled;
  final ValueChanged<Province?> onProvinceSelected;
  final ValueChanged<Regency?> onCitySelected;

  Province? _matchProvince(List<Province> provinces, String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    for (final p in provinces) {
      if (p.name == trimmed) return p;
    }
    final lower = trimmed.toLowerCase();
    for (final p in provinces) {
      if (p.name.trim().toLowerCase() == lower) return p;
    }
    return null;
  }

  Regency? _matchCity(List<Regency> cities, String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    for (final c in cities) {
      if (c.name == trimmed) return c;
    }
    final lower = trimmed.toLowerCase();
    for (final c in cities) {
      if (c.name.trim().toLowerCase() == lower) return c;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final regions = ref.watch(regionCatalogProvider);
    final provinces = regions.value?.provinces ?? const <Province>[];
    final currentProvinceText = provinceName?.trim();
    final currentCityText = cityName?.trim();
    final matchedProvince = _matchProvince(provinces, currentProvinceText);
    final cities = matchedProvince?.regencies ?? const <Regency>[];
    final matchedCity = _matchCity(cities, currentCityText);
    final buttonStyle = TextButton.styleFrom(minimumSize: const Size(48, 48));

    final hasProvince =
        currentProvinceText != null && currentProvinceText.isNotEmpty;
    final hasCity = currentCityText != null && currentCityText.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Lokasi (opsional)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        BranchCreateWizardPickerButton(
          key: const Key('branch-province-picker'),
          label: 'Provinsi',
          value: matchedProvince?.name ?? (hasProvince ? currentProvinceText : null),
          onPressed: !enabled || provinces.isEmpty
              ? null
              : () async {
                  final selected = await showSearchablePicker<Province>(
                    context: context,
                    title: 'Pilih provinsi',
                    items: provinces,
                    labelOf: (item) => item.name,
                    valueOf: (item) => item.code,
                    selectedValue: matchedProvince?.code,
                    searchHint: 'Cari provinsi',
                  );
                  if (context.mounted && selected != null) {
                    onProvinceSelected(selected);
                  }
                },
        ),
        if (regions.isLoading && provinces.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Memuat wilayah…'),
          )
        else if (provinces.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: buttonStyle,
              onPressed: enabled
                  ? () => ref.invalidate(regionCatalogProvider)
                  : null,
              child: const Text('Muat ulang wilayah'),
            ),
          ),
        const SizedBox(height: 8),
        BranchCreateWizardPickerButton(
          key: const Key('branch-city-picker'),
          label: 'Kota atau kabupaten',
          value: matchedCity?.name ?? (hasCity ? currentCityText : null),
          onPressed: !enabled || cities.isEmpty
              ? null
              : () async {
                  final selected = await showSearchablePicker<Regency>(
                    context: context,
                    title: 'Pilih kota atau kabupaten',
                    items: cities,
                    labelOf: (item) => item.name,
                    valueOf: (item) => item.code,
                    selectedValue: matchedCity?.code,
                    searchHint: 'Cari kota atau kabupaten',
                  );
                  if (context.mounted && selected != null) {
                    onCitySelected(selected);
                  }
                },
        ),
        if (hasProvince)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                style: buttonStyle,
                onPressed: enabled ? () => onProvinceSelected(null) : null,
                child: const Text('Hapus provinsi'),
              ),
              if (hasCity)
                TextButton(
                  style: buttonStyle,
                  onPressed: enabled ? () => onCitySelected(null) : null,
                  child: const Text('Hapus kota'),
                ),
            ],
          ),
      ],
    );
  }
}
