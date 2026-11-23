import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../models/register.dart';

class CashShiftRegisterContextCard extends ConsumerWidget {
  const CashShiftRegisterContextCard({
    super.key,
    required this.registersAsync,
    required this.selectedAsync,
  });

  final AsyncValue<List<Register>> registersAsync;
  final AsyncValue<Register?> selectedAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: registersAsync.when(
        loading: () => const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Memuat register cabang...')),
          ],
        ),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Register cabang gagal dimuat.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  ref.invalidate(authorizedRegistersProvider);
                  ref.read(selectedRegisterProvider.notifier).refresh();
                },
                child: const Text('Coba lagi'),
              ),
            ),
          ],
        ),
        data: (registers) {
          if (registers.isEmpty) {
            return const Text(
              'Tidak ada register aktif di cabang ini. Hubungi pemilik toko.',
              style: TextStyle(color: AppColors.textSecondary),
            );
          }
          final selected = selectedAsync.asData?.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Register perangkat ini',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pilih laci kas yang dipakai pada perangkat ini. Pilihan tetap divalidasi server.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: registers.any((item) => item.id == selected?.id)
                    ? selected?.id
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Register',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final register in registers)
                    DropdownMenuItem(
                      value: register.id,
                      child: Text(register.label),
                    ),
                ],
                onChanged: selectedAsync.isLoading
                    ? null
                    : (id) async {
                        final chosen = registers
                            .where((item) => item.id == id)
                            .firstOrNull;
                        await ref
                            .read(selectedRegisterProvider.notifier)
                            .select(chosen);
                      },
              ),
              if (selected?.hasOpenShift == true &&
                  selected?.activeShiftOwnerId != null) ...[
                const SizedBox(height: 8),
                Text(
                  selected!.activeShiftOwnerId ==
                          ref.read(currentUserIdProvider)
                      ? 'Shift Anda sedang aktif pada register ini.'
                      : 'Register ini sedang dipakai kasir lain.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
