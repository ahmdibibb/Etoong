import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../controllers/branch_create_wizard_controller.dart';
import '../widgets/branch_create_wizard_employees_step.dart';
import '../widgets/branch_create_wizard_info_step.dart';
import '../widgets/branch_create_wizard_settings_step.dart';
import '../widgets/branch_create_wizard_summary.dart';

Future<String?> showBranchCreateWizard(
  BuildContext context,
  BranchCreateWizardController controller,
) {
  final screenKey = GlobalKey();
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    useSafeArea: false,
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final screen = BranchCreateWizardScreen(
        key: screenKey,
        controller: controller,
      );
      if (size.shortestSide < AppTheme.kTabletBreakpoint) return screen;

      return SafeArea(
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radius2xl),
          ),
          child: SizedBox(width: 720, height: size.height - 32, child: screen),
        ),
      );
    },
  );
}

class BranchCreateWizardScreen extends ConsumerStatefulWidget {
  const BranchCreateWizardScreen({super.key, required this.controller});

  final BranchCreateWizardController controller;

  @override
  ConsumerState<BranchCreateWizardScreen> createState() =>
      _BranchCreateWizardScreenState();
}

class _BranchCreateWizardScreenState
    extends ConsumerState<BranchCreateWizardScreen> {
  static const _titles = [
    'Info outlet',
    'Pengaturan dan katalog',
    'Karyawan',
    'Ringkasan',
  ];
  final _scroll = ScrollController();
  int _page = 0;
  bool _confirmingExit = false;
  bool _settingsReady = false;

  BranchCreateWizardController get _draft => widget.controller;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_update);
  }

  @override
  void dispose() {
    _draft.removeListener(_update);
    _scroll.dispose();
    super.dispose();
  }

  void _update() => setState(() {});

  void _showPage(int page) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _page = page);
  }

  Future<void> _requestClose() async {
    if (_draft.busy || _confirmingExit) return;
    if (_draft.branchId == null && _draft.hasEdits) {
      _confirmingExit = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Keluar dari wizard?'),
          content: const Text('Isian outlet ini akan hilang.'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Tetap di sini'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buang isian'),
            ),
          ],
        ),
      );
      _confirmingExit = false;
      if (discard != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    if (!_settingsReady && settings.storeId == _draft.activeBranch.id) {
      _draft.inheritSettings(
        inventory: settings.inventoryEnabled,
        tax: settings.taxEnabled,
        rate: settings.taxRate,
      );
      _settingsReady = true;
    }
    final theme = Theme.of(context);
    final body = switch (_page) {
      0 => BranchCreateWizardInfoStep(draft: _draft, onChanged: _update),
      1 when _settingsReady => BranchCreateWizardSettingsStep(
        draft: _draft,
        onChanged: _update,
      ),
      1 when settings.isLoaded => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pengaturan cabang aktif belum bisa dimuat.'),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => ref.invalidate(settingsProvider),
            child: const Text('Muat ulang pengaturan'),
          ),
        ],
      ),
      1 => const Text('Memuat pengaturan cabang aktif…'),
      2 => BranchCreateWizardEmployeesStep(draft: _draft),
      _ => BranchCreateWizardSummary(draft: _draft),
    };
    final enabled = switch (_page) {
      0 => _draft.infoValid,
      1 => _settingsReady && _draft.settingsValid,
      _ => true,
    };
    final actions = _page == 3
        ? [
            if (_draft.branchId != null) ...[
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _draft.busy
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Selesai'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _draft.busy
                    ? null
                    : () => Navigator.of(context).pop(_draft.branchId),
                child: const Text('Pasang tablet'),
              ),
            ],
          ]
        : [
            if (_page > 0)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => _showPage(_page - 1),
                child: const Text('Kembali'),
              ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: !enabled
                  ? null
                  : () {
                      final submitting = _page == 2;
                      _showPage(_page + 1);
                      if (submitting) _draft.submit();
                    },
              child: Text(_page == 2 ? 'Buat outlet' : 'Lanjut'),
            ),
          ];
    final footer = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: actions,
        ),
      ),
    );

    return PopScope<String>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _requestClose,
        },
        child: Scaffold(
          backgroundColor: AppColors.surface,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scrollActions = constraints.maxHeight < 360;
                return Column(
                  children: [
                    Material(
                      color: AppColors.surfaceMuted,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Tutup wizard',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              onPressed: _draft.busy ? null : _requestClose,
                              icon: const Icon(Icons.close),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Buat cabang',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: AppTheme.kMaxFormWidth,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_page < 3) ...[
                                  Text(
                                    'Langkah ${_page + 1} dari 3',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      for (var step = 0; step < 3; step++)
                                        Expanded(
                                          child: Container(
                                            margin: EdgeInsets.only(
                                              right: step == 2 ? 0 : 4,
                                            ),
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: step <= _page
                                                  ? AppColors.primary
                                                  : AppColors.border,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                Semantics(
                                  header: true,
                                  child: Text(
                                    _titles[_page],
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                body,
                                if (scrollActions && actions.isNotEmpty) footer,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!scrollActions && actions.isNotEmpty) ...[
                      const Divider(height: 1),
                      footer,
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
