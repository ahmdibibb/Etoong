import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../models/business_type.dart';
import '../onboarding_error.dart';
import '../providers/business_onboarding_provider.dart';
import '../providers/business_types_provider.dart';
import '../widgets/onboarding_feedback.dart';
import '../widgets/reveal_on_focus.dart';

/// Langkah 2/2: saklar stok, pajak, dan pratinjau kategori template.
class InitialSetupScreen extends ConsumerStatefulWidget {
  const InitialSetupScreen({super.key});

  @override
  ConsumerState<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends ConsumerState<InitialSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _taxRate = TextEditingController();
  bool _inventoryEnabled = false;
  bool _taxEnabled = false;
  bool _inventoryTouched = false;
  bool _saving = false;

  @override
  void dispose() {
    _taxRate.dispose();
    super.dispose();
  }

  void _applyDefaults(String? businessTypeCode, BusinessTypesCatalog? catalog) {
    // Default menunggu katalog kelompok; sentuhan pengguna tidak ditimpa.
    if (_inventoryTouched) return;
    final template = catalog?.templateForType(businessTypeCode);
    if (template == null) return;
    _inventoryEnabled = template.inventoryEnabled;
  }

  Future<void> _save() async {
    final valid = _formKey.currentState!.validate();
    if (!valid) return;
    final rate = _taxEnabled ? _parseRate(_taxRate.text) : 0.0;
    setState(() => _saving = true);
    try {
      await ref
          .read(businessOnboardingProvider.notifier)
          .saveInitialSettings(
            inventoryEnabled: _inventoryEnabled,
            taxEnabled: _taxEnabled,
            taxRate: rate,
          );
      if (!mounted) return;
      context.go('/setup-progress');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (isOnboardingAlreadyDone(error)) {
        // Status lokal usang: muat ulang supaya router memindahkan ke layar
        // yang benar, tanpa pesan galat yang tidak bisa ditindaklanjuti.
        ref.invalidate(businessOnboardingProvider);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(onboardingErrorMessage(error)),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  double? _parseRate(String value) {
    final normalized = value.trim().replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  String? _validateRate(String? value) {
    if (!_taxEnabled) return null;
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Isi tarif pajak atau matikan saklar pajak';
    if (!RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(text)) {
      return 'Gunakan angka 0 sampai 100 dengan maksimal dua desimal';
    }
    final rate = _parseRate(text);
    if (rate == null || rate < 0 || rate > 100) {
      return 'Tarif harus antara 0 dan 100';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final onboarding = ref.watch(businessOnboardingProvider);
    final catalog = ref.watch(businessTypesProvider);
    final data = onboarding.value;
    _applyDefaults(data?.businessTypeCode, catalog.value);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan awal')),
      body: SafeArea(
        child: onboarding.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => OnboardingLoadFailure(
            message: 'Pengaturan awal belum dapat dimuat.',
            onRetry: () => ref.invalidate(businessOnboardingProvider),
          ),
          data: (_) {
            final type = catalog.value?.typeByCode(data?.businessTypeCode);
            final template = catalog.value?.templateForType(
              data?.businessTypeCode,
            );
            return LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                final horizontal = wide ? 40.0 : 20.0;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(horizontal, 24, horizontal, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 780),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Card(
                              child: Padding(
                                padding: EdgeInsets.all(wide ? 32 : 20),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Langkah 2 dari 2',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pengaturan awal',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.headlineSmall,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      type == null
                                          ? 'Atur pencatatan stok dan pajak '
                                                'sebelum sistem disiapkan.'
                                          : 'Jenis usaha ${type.label} memakai '
                                                'kelompok ${catalog.value?.groupLabel(type.groupCode)}. '
                                                'Nilai di bawah sudah mengikuti '
                                                'kelompok itu.',
                                    ),
                                    const SizedBox(height: 20),
                                    SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Kelola stok'),
                                      subtitle: const Text(
                                        'Penjualan memotong stok dan mutasi '
                                        'barang tercatat per cabang.',
                                      ),
                                      value: _inventoryEnabled,
                                      onChanged: _saving
                                          ? null
                                          : (value) => setState(() {
                                              _inventoryTouched = true;
                                              _inventoryEnabled = value;
                                            }),
                                    ),
                                    const Divider(height: 24),
                                    SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Pajak penjualan'),
                                      subtitle: const Text(
                                        'Struk menambahkan pajak sesuai tarif '
                                        'yang diisi.',
                                      ),
                                      value: _taxEnabled,
                                      onChanged: _saving
                                          ? null
                                          : (value) => setState(() {
                                              _taxEnabled = value;
                                              if (!value) _taxRate.clear();
                                            }),
                                    ),
                                    if (_taxEnabled) ...[
                                      const SizedBox(height: 8),
                                      RevealOnFocus(
                                        child: TextFormField(
                                          controller: _taxRate,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          textInputAction: TextInputAction.done,
                                          decoration: const InputDecoration(
                                            labelText: 'Tarif pajak (%)',
                                            hintText: 'Contoh: 11',
                                            prefixIcon: Icon(
                                              Icons.percent_outlined,
                                            ),
                                          ),
                                          validator: _validateRate,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 28),
                                    SizedBox(
                                      height: 50,
                                      child: ElevatedButton(
                                        onPressed: _saving ? null : _save,
                                        child: Text(
                                          _saving
                                              ? 'Menyimpan...'
                                              : 'Simpan dan siapkan sistem',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            _TemplatePreview(
                              template: template,
                              groupLabel: catalog.value?.groupLabel(
                                type?.groupCode,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _TemplatePreview extends StatelessWidget {
  const _TemplatePreview({required this.template, required this.groupLabel});

  final BusinessTemplate? template;
  final String? groupLabel;

  @override
  Widget build(BuildContext context) {
    final data = template;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kategori awal yang disiapkan',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              data == null
                  ? 'Template kategori belum termuat. Kategori dapat dibuat '
                        'sendiri setelah sistem siap.'
                  : data.hasCategories
                  ? 'Kategori dari kelompok ${groupLabel ?? 'usaha ini'} '
                        'ditambahkan tanpa menghapus kategori yang sudah ada.'
                  : 'Kelompok ${groupLabel ?? 'ini'} tidak memakai kategori '
                        'awal. Kategori dapat dibuat sendiri setelah sistem siap.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
            if (data != null && data.hasCategories) ...[
              const SizedBox(height: 16),
              _CategoryGroup(
                title: 'Kategori produk',
                items: data.productCategories,
              ),
              const SizedBox(height: 12),
              _CategoryGroup(
                title: 'Kategori pengeluaran',
                items: data.expenseCategories,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryGroup extends StatelessWidget {
  const _CategoryGroup({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        '$title belum tersedia untuk kelompok ini.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in items)
              Chip(
                label: Text(
                  item,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                visualDensity: VisualDensity.compact,
                side: const BorderSide(color: AppColors.border),
                backgroundColor: AppColors.surfaceMuted,
              ),
          ],
        ),
      ],
    );
  }
}
