import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../providers/auth_provider.dart';
import '../../regions/models/region.dart';
import '../../regions/providers/region_provider.dart';
import '../models/business_onboarding.dart';
import '../models/business_type.dart';
import '../onboarding_error.dart';
import '../providers/business_onboarding_provider.dart';
import '../providers/business_types_provider.dart';
import '../widgets/business_group_icon.dart';
import '../widgets/onboarding_feedback.dart';
import '../widgets/reveal_on_focus.dart';
import '../widgets/searchable_picker_sheet.dart';

/// Langkah 1/2: identitas pemilik, profil usaha, jenis usaha, dan wilayah.
class BusinessInfoScreen extends ConsumerStatefulWidget {
  const BusinessInfoScreen({super.key});

  @override
  ConsumerState<BusinessInfoScreen> createState() => _BusinessInfoScreenState();
}

class _BusinessInfoScreenState extends ConsumerState<BusinessInfoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ownerName = TextEditingController();
  final _businessName = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  String? _businessTypeCode;
  String? _provinceName;
  String? _cityName;
  String? _businessTypeError;
  bool _prefilled = false;
  bool _saving = false;

  @override
  void dispose() {
    _ownerName.dispose();
    _businessName.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _prefill(BusinessOnboarding business) {
    if (_prefilled) return;
    _prefilled = true;
    _ownerName.text = business.fullName;
    _businessName.text = business.storeName == 'Toko baru'
        ? ''
        : business.storeName;
    _address.text = business.address ?? '';
    _phone.text = business.phone ?? '';
    _businessTypeCode = business.businessTypeCode;
    _provinceName = business.province;
    _cityName = business.city;
  }

  Future<void> _pickBusinessType(BusinessTypesCatalog catalog) async {
    final picked = await showSearchablePicker<BusinessType>(
      context: context,
      title: 'Pilih jenis usaha',
      items: catalog.types,
      labelOf: (type) => type.label,
      valueOf: (type) => type.code,
      subtitleOf: (type) => catalog.groupLabel(type.groupCode),
      searchTextOf: (type) => catalog.groupLabel(type.groupCode),
      selectedValue: _businessTypeCode,
      searchHint: 'Cari jenis usaha',
      emptyMessage: 'Belum ada jenis usaha yang dapat dipilih',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _businessTypeCode = picked.code;
      _businessTypeError = null;
    });
  }

  Future<void> _pickProvince(RegionCatalog regions) async {
    final picked = await showSearchablePicker<Province>(
      context: context,
      title: 'Pilih provinsi',
      items: regions.provinces,
      labelOf: (province) => province.name,
      valueOf: (province) => province.code,
      selectedValue: regions.byCode(_provinceCode(regions))?.code,
      searchHint: 'Cari provinsi',
      emptyMessage: 'Daftar provinsi belum tersedia',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (_provinceName != picked.name) _cityName = null;
      _provinceName = picked.name;
    });
  }

  Future<void> _pickCity(RegionCatalog regions, Province province) async {
    final picked = await showSearchablePicker<Regency>(
      context: context,
      title: 'Pilih kota atau kabupaten',
      items: province.regencies,
      labelOf: (regency) => regency.name,
      valueOf: (regency) => regency.code,
      selectedValue: null,
      searchHint: 'Cari kota atau kabupaten',
      emptyMessage: 'Provinsi ini belum punya daftar kota',
    );
    if (picked == null || !mounted) return;
    setState(() => _cityName = picked.name);
  }

  Province? _provinceOf(RegionCatalog regions) {
    for (final province in regions.provinces) {
      if (province.name == _provinceName) return province;
    }
    return null;
  }

  String? _provinceCode(RegionCatalog regions) => _provinceOf(regions)?.code;

  Future<void> _save() async {
    final missingType = _businessTypeCode == null;
    setState(() {
      _businessTypeError = missingType ? 'Jenis usaha wajib dipilih' : null;
    });
    final formValid = _formKey.currentState!.validate();
    if (!formValid || missingType) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(businessOnboardingProvider.notifier)
          .saveBusinessInfo(
            ownerName: _ownerName.text.trim(),
            businessName: _businessName.text.trim(),
            businessType: _businessTypeCode!,
            province: _trimmed(_provinceName),
            city: _trimmed(_cityName),
            address: _trimmed(_address.text),
            phone: _trimmed(_phone.text),
          );
      if (!mounted) return;
      context.go('/initial-setup');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (isOnboardingAlreadyDone(error)) {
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

  String? _trimmed(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final onboarding = ref.watch(businessOnboardingProvider);
    final catalog = ref.watch(businessTypesProvider);
    final regions = ref.watch(regionCatalogProvider);
    final data = onboarding.value;
    if (data != null) _prefill(data);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil usaha'),
        actions: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: TextButton(
              onPressed: _saving
                  ? null
                  : () => ref.read(authNotifierProvider.notifier).signOut(),
              child: const Text('Keluar'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: onboarding.when(
          loading: () => const _FormSkeleton(),
          error: (error, _) => OnboardingLoadFailure(
            message: 'Profil usaha belum dapat dimuat.',
            onRetry: () => ref.invalidate(businessOnboardingProvider),
          ),
          data: (_) => LayoutBuilder(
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
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.all(wide ? 32 : 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Langkah 1 dari 2',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Informasi usaha',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Isi nama pemilik dan nama usaha. Jenis usaha '
                                'menentukan kategori awal yang disiapkan untuk '
                                'toko ini.',
                              ),
                              const SizedBox(height: 24),
                              RevealOnFocus(
                                child: TextFormField(
                                  controller: _ownerName,
                                  textInputAction: TextInputAction.next,
                                  maxLength: 120,
                                  decoration: const InputDecoration(
                                    labelText: 'Nama pemilik',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                  validator: (value) =>
                                      (value?.trim().isEmpty ?? true)
                                      ? 'Nama pemilik wajib diisi'
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 8),
                              RevealOnFocus(
                                child: TextFormField(
                                  controller: _businessName,
                                  textInputAction: TextInputAction.next,
                                  maxLength: 120,
                                  decoration: const InputDecoration(
                                    labelText: 'Nama usaha',
                                    prefixIcon: Icon(Icons.storefront_outlined),
                                  ),
                                  validator: (value) =>
                                      (value?.trim().isEmpty ?? true)
                                      ? 'Nama usaha wajib diisi'
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildBusinessTypeField(catalog),
                              const SizedBox(height: 16),
                              _buildRegionFields(regions),
                              const SizedBox(height: 20),
                              RevealOnFocus(
                                child: TextFormField(
                                  controller: _address,
                                  textInputAction: TextInputAction.next,
                                  minLines: 1,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    labelText: 'Alamat jalan (opsional)',
                                    prefixIcon: Icon(
                                      Icons.location_on_outlined,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              RevealOnFocus(
                                child: TextFormField(
                                  controller: _phone,
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                    labelText: 'Telepon (opsional)',
                                    prefixIcon: Icon(Icons.phone_outlined),
                                  ),
                                  validator: (value) {
                                    final phone = value?.trim() ?? '';
                                    if (phone.isNotEmpty &&
                                        !RegExp(
                                          r'^[+0-9()\-\s]{7,20}$',
                                        ).hasMatch(phone)) {
                                      return 'Masukkan nomor telepon yang valid';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: 28),
                              SizedBox(
                                height: 50,
                                child: ElevatedButton(
                                  onPressed: _saving ? null : _save,
                                  child: Text(
                                    _saving
                                        ? 'Menyimpan...'
                                        : 'Simpan dan lanjut',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBusinessTypeField(AsyncValue<BusinessTypesCatalog> catalog) {
    final value = catalog.value;
    final selected = value?.typeByCode(_businessTypeCode);
    return _PickerField(
      label: 'Jenis usaha',
      icon: businessGroupIcon(selected?.groupCode),
      value: selected?.label,
      hint: catalog.isLoading
          ? 'Memuat daftar jenis usaha'
          : 'Pilih jenis usaha',
      helper: value == null || value.types.isEmpty
          ? 'Daftar jenis usaha belum termuat. Ketuk untuk mencoba lagi.'
          : null,
      errorText: _businessTypeError,
      enabled: !_saving,
      onTap: () {
        final loaded = catalog.value;
        if (loaded == null || loaded.types.isEmpty) {
          ref.invalidate(businessTypesProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Daftar jenis usaha dimuat ulang. Coba ketuk lagi.',
              ),
            ),
          );
          return;
        }
        _pickBusinessType(loaded);
      },
    );
  }

  Widget _buildRegionFields(AsyncValue<RegionCatalog> regions) {
    final loaded = regions.value;
    final province = loaded == null ? null : _provinceOf(loaded);
    final helper = switch (regions) {
      AsyncError() => 'Daftar wilayah belum termuat. Ketuk untuk mencoba lagi.',
      _ when loaded == null => 'Memuat daftar wilayah',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PickerField(
          label: 'Provinsi (opsional)',
          icon: Icons.map_outlined,
          value: _provinceName,
          hint: 'Pilih provinsi',
          helper: helper,
          enabled: !_saving,
          onTap: () {
            final data = regions.value;
            if (data == null || data.provinces.isEmpty) {
              ref.invalidate(regionCatalogProvider);
              return;
            }
            _pickProvince(data);
          },
        ),
        const SizedBox(height: 16),
        _PickerField(
          label: 'Kota atau kabupaten (opsional)',
          icon: Icons.location_city_outlined,
          value: _cityName,
          hint: 'Pilih kota atau kabupaten',
          helper: province == null ? 'Pilih provinsi dulu' : null,
          enabled: !_saving && province != null,
          onTap: province == null ? null : () => _pickCity(loaded!, province),
        ),
      ],
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.icon,
    required this.hint,
    required this.enabled,
    this.value,
    this.helper,
    this.errorText,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final String hint;
  final String? value;
  final String? helper;
  final String? errorText;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.isNotEmpty;
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        isEmpty: !hasValue,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          helperText: helper,
          helperMaxLines: 2,
          errorText: errorText,
          enabled: enabled,
          suffixIcon: const Icon(Icons.expand_more),
        ),
        child: Text(
          hasValue ? value! : hint,
          style: hasValue
              ? Theme.of(context).textTheme.bodyLarge
              : Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _FormSkeleton extends StatelessWidget {
  const _FormSkeleton();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < 6; index++) ...[
                  Container(
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: null,
                    child: Text('Menyiapkan formulir'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
