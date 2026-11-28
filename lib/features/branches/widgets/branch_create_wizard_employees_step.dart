import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../employees/providers/team_providers.dart';
import '../controllers/branch_create_wizard_controller.dart';

class BranchCreateWizardEmployeesStep extends ConsumerWidget {
  const BranchCreateWizardEmployeesStep({super.key, required this.draft});

  final BranchCreateWizardController draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Centang karyawan yang juga bekerja di outlet ini. Boleh dilewati.',
        ),
        const SizedBox(height: 12),
        ref
            .watch(teamListProvider)
            .when(
              loading: () => const Text('Memuat karyawan…'),
              error: (_, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Daftar karyawan gagal dimuat.'),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => ref.invalidate(teamListProvider),
                    child: const Text('Muat ulang karyawan'),
                  ),
                ],
              ),
              data: (team) {
                final available = team.where(
                  BranchCreateWizardController.canSelectEmployee,
                );
                if (available.isEmpty) {
                  return const Text(
                    'Belum ada karyawan aktif yang bisa ditugaskan.',
                  );
                }
                return Column(
                  children: [
                    for (final member in available)
                      CheckboxListTile(
                        minTileHeight: 48,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(member.name),
                        subtitle: Text(StoreRole.labelOf(member.role)),
                        value: draft.isEmployeeSelected(member),
                        onChanged: (value) =>
                            draft.selectEmployee(member, value ?? false),
                      ),
                  ],
                );
              },
            ),
      ],
    );
  }
}
