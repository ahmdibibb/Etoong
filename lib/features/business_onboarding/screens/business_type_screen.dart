import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/auth_provider.dart';
import '../models/business_onboarding.dart';
import '../providers/business_onboarding_provider.dart';

class BusinessTypeScreen extends ConsumerStatefulWidget {
  const BusinessTypeScreen({super.key});

  @override
  ConsumerState<BusinessTypeScreen> createState() => _BusinessTypeScreenState();
}

class _BusinessTypeScreenState extends ConsumerState<BusinessTypeScreen> {
  String? _selection;

  Future<void> _continue() async {
    final selection = _selection;
    if (selection == null) return;
    final saved = await ref
        .read(businessOnboardingProvider.notifier)
        .saveBusinessType(selection);
    if (saved && mounted) context.go('/business-profile');
  }

  @override
  Widget build(BuildContext context) {
    final onboarding = ref.watch(businessOnboardingProvider);
    final data = onboarding.value;
    _selection ??= data?.businessType;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilih jenis usaha'),
        actions: [
          TextButton(
            onPressed: () => ref.read(authNotifierProvider.notifier).signOut(),
            child: const Text('Keluar'),
          ),
        ],
      ),
      body: SafeArea(
        child: onboarding.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _SetupError(
            message: 'Jenis usaha belum dapat dimuat.',
            onRetry: () => ref.invalidate(businessOnboardingProvider),
          ),
          data: (_) => LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 600
                  ? 2
                  : 1;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    children: [
                      Expanded(
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: columns == 1 ? 3.4 : 1.7,
                              ),
                          itemCount: businessTypeOptions.length,
                          itemBuilder: (context, index) {
                            final option = businessTypeOptions[index];
                            final selected = _selection == option.value;
                            return Semantics(
                              selected: selected,
                              button: true,
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _selection = option.value),
                                borderRadius: BorderRadius.circular(16),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFFF3F0FF)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: selected
                                          ? const Color(0xFF4D3CDD)
                                          : const Color(0xFFE2E8F0),
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _icon(option.value),
                                        size: 32,
                                        color: const Color(0xFF4D3CDD),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              option.label,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleMedium,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(option.description),
                                          ],
                                        ),
                                      ),
                                      if (selected)
                                        const Icon(
                                          Icons.check_circle,
                                          color: Color(0xFF4D3CDD),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed:
                                _selection == null || onboarding.isLoading
                                ? null
                                : _continue,
                            child: const Text('Simpan dan lanjut'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  IconData _icon(String value) => switch (value) {
    'culinary_cafe' => Icons.restaurant_outlined,
    'retail_store' => Icons.storefront_outlined,
    'minimarket' => Icons.shopping_cart_outlined,
    'services' => Icons.design_services_outlined,
    _ => Icons.business_outlined,
  };
}

class _SetupError extends StatelessWidget {
  const _SetupError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );
}
