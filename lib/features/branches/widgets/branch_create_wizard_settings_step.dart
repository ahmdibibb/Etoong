import 'package:flutter/material.dart';

import '../../../models/branch.dart';
import '../../business_onboarding/widgets/searchable_picker_sheet.dart';
import '../controllers/branch_create_wizard_controller.dart';
import 'branch_create_wizard_picker_button.dart';

class BranchCreateWizardSettingsStep extends StatelessWidget {
  const BranchCreateWizardSettingsStep({
    super.key,
    required this.draft,
    required this.onChanged,
  });

  final BranchCreateWizardController draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final source = draft.sources
        .where((branch) => branch.id == draft.catalogSourceId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          title: const Text('Pencatatan stok'),
          value: draft.inventoryEnabled,
          onChanged: (value) {
            draft.inventoryEnabled = value;
            onChanged();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          title: const Text('Pajak penjualan'),
          value: draft.taxEnabled,
          onChanged: (value) {
            draft.taxEnabled = value;
            onChanged();
          },
        ),
        if (draft.taxEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextFormField(
              initialValue: draft.taxRateText,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Tarif pajak (%)'),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (_) => draft.enteredTaxRate == null
                  ? 'Isi 0–100, maksimal 2 desimal.'
                  : null,
              onChanged: (value) {
                draft.taxRateText = value;
                onChanged();
              },
            ),
          ),
        const Divider(height: 32),
        Text('Katalog awal', style: Theme.of(context).textTheme.titleMedium),
        RadioGroup<bool>(
          groupValue: draft.copyProducts,
          onChanged: (value) {
            if (value != null) draft.chooseCopy(value);
          },
          child: Column(
            children: [
              RadioListTile<bool>(
                value: true,
                minTileHeight: 48,
                contentPadding: EdgeInsets.zero,
                enabled: draft.sources.isNotEmpty,
                title: const Text('Salin produk dari cabang lain'),
              ),
              const RadioListTile<bool>(
                value: false,
                minTileHeight: 48,
                contentPadding: EdgeInsets.zero,
                title: Text('Mulai dari template jenis usaha'),
              ),
            ],
          ),
        ),
        if (draft.copyProducts)
          BranchCreateWizardPickerButton(
            label: 'Cabang sumber',
            value: source?.name,
            onPressed: () async {
              final selected = await showSearchablePicker<Branch>(
                context: context,
                title: 'Pilih cabang sumber',
                items: draft.sources,
                labelOf: (branch) => branch.name,
                valueOf: (branch) => branch.id,
                selectedValue: source?.id,
                searchHint: 'Cari cabang',
              );
              if (context.mounted && selected != null) {
                draft.chooseCatalogSource(selected.id);
              }
            },
          ),
        const SizedBox(height: 12),
        Text(
          draft.copyProducts
              ? 'Harga dan status produk ikut disalin. Stok mulai dari 0.'
              : 'Template menyiapkan kategori. Stok mulai dari 0.',
        ),
      ],
    );
  }
}
