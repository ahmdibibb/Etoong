import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/business_onboarding_provider.dart';

class BusinessProfileScreen extends ConsumerStatefulWidget {
  const BusinessProfileScreen({super.key});

  @override
  ConsumerState<BusinessProfileScreen> createState() =>
      _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends ConsumerState<BusinessProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  String? _years;
  bool _initialized = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await ref
        .read(businessOnboardingProvider.notifier)
        .saveBusinessProfile(
          name: _name.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          yearsInBusiness: _years,
        );
    if (saved && mounted) context.go('/initial-setup');
  }

  @override
  Widget build(BuildContext context) {
    final onboarding = ref.watch(businessOnboardingProvider);
    final data = onboarding.value;
    if (!_initialized && data != null) {
      _initialized = true;
      _name.text = data.storeName == 'Toko baru' ? '' : data.storeName;
      _address.text = data.address ?? '';
      _phone.text = data.phone ?? '';
      _years = data.yearsInBusiness;
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/business-type'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Informasi usaha'),
      ),
      body: SafeArea(
        child: onboarding.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: OutlinedButton(
              onPressed: () => ref.invalidate(businessOnboardingProvider),
              child: const Text('Gagal memuat. Coba lagi'),
            ),
          ),
          data: (business) => LayoutBuilder(
            builder: (context, constraints) {
              final horizontal = constraints.maxWidth >= 760;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontal ? 40 : 20,
                  24,
                  horizontal ? 40 : 20,
                  32 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 780),
                    child: Form(
                      key: _formKey,
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.all(horizontal ? 32 : 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Lengkapi profil usaha',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Nama usaha wajib. Alamat, kontak, dan lama '
                                'beroperasi bersifat opsional dan dapat diubah nanti.',
                              ),
                              const SizedBox(height: 24),
                              TextFormField(
                                initialValue: business?.fullName ?? '',
                                readOnly: true,
                                decoration: const InputDecoration(
                                  labelText: 'Nama pemilik',
                                  helperText: 'Diambil dari profil akun',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _name,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'Nama usaha *',
                                  prefixIcon: Icon(Icons.storefront_outlined),
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'Nama usaha wajib diisi'
                                    : null,
                              ),
                              const SizedBox(height: 16),
                              if (horizontal)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _addressField()),
                                    const SizedBox(width: 16),
                                    Expanded(child: _phoneField()),
                                  ],
                                )
                              else ...[
                                _addressField(),
                                const SizedBox(height: 16),
                                _phoneField(),
                              ],
                              const SizedBox(height: 16),
                              DropdownButtonFormField<String>(
                                initialValue: _years,
                                decoration: const InputDecoration(
                                  labelText: 'Lama beroperasi (opsional)',
                                  prefixIcon: Icon(Icons.history_toggle_off),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'less_than_1_year',
                                    child: Text('Kurang dari 1 tahun'),
                                  ),
                                  DropdownMenuItem(
                                    value: '1_to_3_years',
                                    child: Text('1–3 tahun'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'more_than_3_years',
                                    child: Text('Lebih dari 3 tahun'),
                                  ),
                                ],
                                onChanged: (value) => _years = value,
                              ),
                              const SizedBox(height: 28),
                              SizedBox(
                                height: 50,
                                child: ElevatedButton(
                                  onPressed: onboarding.isLoading
                                      ? null
                                      : _save,
                                  child: const Text('Simpan dan lanjut'),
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

  Widget _addressField() => TextFormField(
    controller: _address,
    textInputAction: TextInputAction.next,
    minLines: 1,
    maxLines: 3,
    decoration: const InputDecoration(
      labelText: 'Alamat usaha (opsional)',
      prefixIcon: Icon(Icons.location_on_outlined),
    ),
  );

  Widget _phoneField() => TextFormField(
    controller: _phone,
    keyboardType: TextInputType.phone,
    textInputAction: TextInputAction.next,
    decoration: const InputDecoration(
      labelText: 'Kontak usaha (opsional)',
      prefixIcon: Icon(Icons.phone_outlined),
    ),
    validator: (value) {
      final phone = value?.trim() ?? '';
      if (phone.isNotEmpty &&
          !RegExp(r'^[+0-9()\-\s]{7,20}$').hasMatch(phone)) {
        return 'Masukkan nomor kontak yang valid';
      }
      return null;
    },
  );
}
