import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../controllers/branch_create_wizard_controller.dart';

class BranchCreateWizardSummary extends StatelessWidget {
  const BranchCreateWizardSummary({super.key, required this.draft});

  final BranchCreateWizardController draft;

  @override
  Widget build(BuildContext context) {
    final name = draft.name.trim();
    final steps = draft.employeeSteps;
    final headline = switch (draft.create.status) {
      BranchWizardStatus.succeeded =>
        'Outlet $name siap. Pasang tablet di lokasi untuk mulai berjualan.',
      BranchWizardStatus.failed => 'Pembuatan outlet belum terkonfirmasi.',
      _ => 'Menyiapkan outlet $name…',
    };
    final copyResult = draft.catalogResult;
    final copyMessage = switch (copyResult) {
      (alreadyCopied: true, copied: _) => 'Katalog sudah pernah disalin.',
      (alreadyCopied: false, copied: 0) => 'Cabang sumber belum punya produk.',
      (alreadyCopied: false, copied: final count) => '$count produk disalin.',
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(headline, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 16),
        _ResultRow(
          title: 'Buat outlet',
          step: draft.create,
          onRetry: draft.existingBranches.isEmpty ? draft.retryCreate : null,
          busy: draft.busy,
        ),
        if (draft.recoveryError case final message?) ...[
          const Text('Daftar cabang belum bisa diperiksa.'),
          Text(message),
        ],
        if (draft.existingBranches.isNotEmpty) ...[
          const Text(
            'Ada cabang baru dengan nama yang sama. Pilih untuk melanjutkan.',
          ),
          for (final branch in draft.existingBranches)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: draft.busy
                    ? null
                    : () => draft.useExistingBranch(branch.id),
                child: Text(
                  draft.existingBranches.length == 1
                      ? 'Lanjutkan dengan cabang ini'
                      : 'Lanjutkan dengan cabang ini: ${branch.address ?? branch.name} '
                            '(ID ${branch.id.split('-').first})',
                ),
              ),
            ),
        ],
        if (draft.copyProducts) ...[
          _ResultRow(
            title: 'Salin katalog',
            step: draft.catalog,
            successMessage: copyMessage,
            onRetry: draft.retryCatalog,
            busy: draft.busy,
          ),
          const Text('Kategori produk ikut disalin dari outlet sumber.'),
        ] else if (draft.branchId != null)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Katalog'),
            subtitle: Text(
              'Kategori mengikuti template jenis usaha outlet baru.',
            ),
          ),
        for (final member in draft.selectedEmployees)
          _ResultRow(
            title: 'Tugaskan ${member.name}',
            step: steps[member.employeeId]!,
            onRetry: () => draft.retryEmployee(member.employeeId!),
            busy: draft.busy,
          ),
        if (draft.selectedEmployees.isEmpty && draft.branchId != null)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Karyawan'),
            subtitle: Text('Tidak ada karyawan yang dipilih.'),
          ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.title,
    required this.step,
    required this.busy,
    this.successMessage,
    this.onRetry,
  });

  final String title;
  final BranchWizardStep step;
  final bool busy;
  final String? successMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final failed = step.status == BranchWizardStatus.failed;
    final status = switch (step.status) {
      BranchWizardStatus.pending => 'Menunggu',
      BranchWizardStatus.running => 'Sedang diproses…',
      BranchWizardStatus.succeeded => successMessage ?? 'Berhasil',
      BranchWizardStatus.failed => 'Gagal',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          Semantics(
            liveRegion: true,
            child: Text(
              status,
              style: failed
                  ? const TextStyle(color: AppColors.onErrorSurface)
                  : null,
            ),
          ),
          if (step.message case final message?) Text(message),
          if (failed && onRetry != null)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: busy ? null : onRetry,
              child: const Text('Coba lagi'),
            ),
        ],
      ),
    );
  }
}
