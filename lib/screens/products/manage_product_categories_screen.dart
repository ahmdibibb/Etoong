import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_theme.dart';
import '../../features/devices/providers/device_providers.dart';
import '../../models/product_category.dart';
import '../../providers/product_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/workspace_provider.dart';
import '../../utils/app_error_message.dart';
import '../../utils/outlet_change_notice.dart';
import '../../widgets/app_bar_navigation_lead.dart';
import '../reports/widgets/report_filter_sheet.dart';

class ManageProductCategoriesScreen extends ConsumerStatefulWidget {
  const ManageProductCategoriesScreen({super.key});

  @override
  ConsumerState<ManageProductCategoriesScreen> createState() =>
      _ManageProductCategoriesScreenState();
}

class _ManageProductCategoriesScreenState
    extends ConsumerState<ManageProductCategoriesScreen> {
  bool _changingStatus = false;
  String? _selectedStoreId;

  Future<void> _edit([ProductCategory? category]) async {
    final notifier = ref.read(productCategoriesProvider.notifier);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CategoryNameDialog(
        originalName: category?.name,
        save: category == null
            ? notifier.createCategory
            : (name) => notifier.renameCategory(category.id, name),
      ),
    );
    if (saved == true && mounted) {
      showOutletChangeNotice(context, ref, 'kategori produk');
    }
  }

  Future<void> _toggle(ProductCategory category) async {
    if (_changingStatus) return;
    if (category.isActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Nonaktifkan ${category.name}?'),
          scrollable: true,
          content: const Text(
            'Produk yang sudah memakai kategori ini tetap bisa dijual.',
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Nonaktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _changingStatus = true);
    try {
      await ref
          .read(productCategoriesProvider.notifier)
          .setCategoryActive(category.id, !category.isActive);
      if (mounted) {
        showOutletChangeNotice(context, ref, 'kategori produk');
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _changingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(productCategoriesProvider);
    final role = ref.watch(currentRoleProvider);
    final cashierMode = ref.watch(cashierModeProvider);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final inPusat = isOwnerRole(role) && workspace == OwnerWorkspace.pusat;
    final usageAsync = inPusat ? ref.watch(productCategoryUsageProvider) : null;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 24;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        toolbarHeight: largeText ? 84 : null,
        title: const Text('Kategori Produk', maxLines: 2),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: LayoutBuilder(
              builder: (context, constraints) => ListView(
                padding: EdgeInsets.fromLTRB(
                  constraints.maxWidth < 450 ? 16 : 24,
                  12,
                  constraints.maxWidth < 450 ? 16 : 24,
                  24,
                ),
                children: inPusat
                    ? _buildPusatBody(context, categories, usageAsync!)
                    : _buildOutletBody(context, categories),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPusatBody(
    BuildContext context,
    AsyncValue<List<ProductCategory>> categories,
    AsyncValue<List<ProductCategoryUsage>> usageAsync,
  ) {
    final usageRows = usageAsync.asData?.value ?? const <ProductCategoryUsage>[];
    final outletMap = <String, String>{};
    for (final row in usageRows) {
      outletMap.putIfAbsent(
        row.storeId,
        () => row.storeName.isNotEmpty ? row.storeName : 'Outlet',
      );
    }
    final outletOptions = [
      for (final entry in outletMap.entries)
        ReportFilterOption(id: entry.key, label: entry.value),
    ]..sort((a, b) => a.label.compareTo(b.label));
    final selectedStoreId =
        outletOptions.any((option) => option.id == _selectedStoreId)
        ? _selectedStoreId
        : null;

    final hasError = categories.hasError || usageAsync.hasError;
    final firstError = categories.error ?? usageAsync.error;
    final isLoading =
        (categories.isLoading && !categories.hasValue) ||
        (usageAsync.isLoading && !usageAsync.hasValue);

    return [
      const _NoticeBanner(
        icon: Icons.info_outline_rounded,
        text: 'Untuk mengubah kategori, masuk ke outlet.',
        backgroundColor: AppColors.accentSurface,
        borderColor: AppColors.accent,
        textColor: AppColors.ink,
      ),
      const SizedBox(height: 12),
      ReportOutletField(
        key: const ValueKey('category-outlet-filter'),
        storeId: selectedStoreId,
        activeName: 'Semua outlet',
        outlets: outletOptions,
        onChanged: usageAsync.hasValue
            ? (value) => setState(() => _selectedStoreId = value)
            : null,
      ),
      const SizedBox(height: 16),
      if (isLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Align(
            child: CircularProgressIndicator(
              semanticsLabel: 'Memuat kategori',
            ),
          ),
        )
      else if (hasError)
        _ErrorRetry(
          message: userMessage(firstError),
          onRetry: () {
            ref.invalidate(productCategoriesProvider);
            ref.invalidate(productCategoryUsageProvider);
          },
        )
      else
        ..._buildPusatCategoryCards(
          context,
          categories.value ?? const <ProductCategory>[],
          usageRows,
          selectedStoreId,
        ),
    ];
  }

  List<Widget> _buildPusatCategoryCards(
    BuildContext context,
    List<ProductCategory> categories,
    List<ProductCategoryUsage> usageRows,
    String? selectedStoreId,
  ) {
    final uncategorized = [
      for (final row in usageRows)
        if (row.categoryId == null &&
            (selectedStoreId == null || row.storeId == selectedStoreId) &&
            row.totalProductCount > 0)
          row,
    ];
    if (categories.isEmpty && uncategorized.isEmpty) {
      return const [Text('Belum ada kategori produk.')];
    }

    return [
      for (final category in categories) ...[
        _PusatCategoryCard(
          category: category,
          usage: [
            for (final row in usageRows)
              if (row.categoryId == category.id &&
                  (selectedStoreId == null || row.storeId == selectedStoreId))
                row,
          ],
          showPerOutlet: selectedStoreId == null,
        ),
        const SizedBox(height: 12),
      ],
      if (uncategorized.isNotEmpty)
        _PusatCategoryCard(
          category: const ProductCategory(
            id: '',
            name: 'Tanpa kategori',
            isActive: true,
          ),
          usage: uncategorized,
          showPerOutlet: selectedStoreId == null,
          showStatus: false,
        ),
    ];
  }

  List<Widget> _buildOutletBody(
    BuildContext context,
    AsyncValue<List<ProductCategory>> categories,
  ) {
    return [
      _NoticeBanner(
        icon: Icons.warning_amber_rounded,
        text: 'Perubahan kategori berlaku untuk semua outlet.',
        backgroundColor: AppColors.warningSurface,
        borderColor: AppColors.warning,
        textColor: AppColors.warningOn,
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _changingStatus || !categories.hasValue
              ? null
              : () => _edit(),
          child: const Text('Tambah kategori'),
        ),
      ),
      const SizedBox(height: 16),
      categories.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Align(
            child: CircularProgressIndicator(
              semanticsLabel: 'Memuat kategori',
            ),
          ),
        ),
        error: (error, _) => _ErrorRetry(
          message: userMessage(error),
          onRetry: () => ref.invalidate(productCategoriesProvider),
        ),
        data: (rows) => rows.isEmpty
            ? const Text('Belum ada kategori produk.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final category in rows) ...[
                    _OutletCategoryCard(
                      category: category,
                      busy: _changingStatus,
                      onRename: () => _edit(category),
                      onToggle: () => _toggle(category),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    ];
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.text,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
    this.action,
  });

  final IconData icon;
  final String text;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: borderColor.withValues(alpha: 0.4)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: textColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          ?action,
        ],
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  const _ErrorRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(message),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: onRetry,
          child: const Text('Coba lagi'),
        ),
      ],
    );
  }
}

class _PusatCategoryCard extends StatelessWidget {
  const _PusatCategoryCard({
    required this.category,
    required this.usage,
    required this.showPerOutlet,
    this.showStatus = true,
  });

  final ProductCategory category;
  final List<ProductCategoryUsage> usage;
  final bool showPerOutlet;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var activeTotal = 0;
    var allTotal = 0;
    for (final row in usage) {
      activeTotal += row.activeProductCount;
      allTotal += row.totalProductCount;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  category.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (showStatus) ...[
                const SizedBox(width: 8),
                _CategoryStatusChip(isActive: category.isActive),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$activeTotal aktif · $allTotal total produk',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (showPerOutlet && usage.isNotEmpty) ...[
            const Divider(height: 20),
            for (final row in usage)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final countText =
                        '${row.activeProductCount} aktif · ${row.totalProductCount} total';
                    final outletLabel = Text(
                      row.storeName.isEmpty ? 'Outlet' : row.storeName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    );
                    final countLabel = Text(
                      countText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                    final scale =
                        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                          1.0,
                          2.5,
                        );
                    if (constraints.maxWidth < 260 * scale) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [outletLabel, countLabel],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: outletLabel),
                        const SizedBox(width: 12),
                        countLabel,
                      ],
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _OutletCategoryCard extends StatelessWidget {
  const _OutletCategoryCard({
    required this.category,
    required this.busy,
    required this.onRename,
    required this.onToggle,
  });

  final ProductCategory category;
  final bool busy;
  final VoidCallback onRename;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  category.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _CategoryStatusChip(isActive: category.isActive),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${category.productCount} produk di cabang ini',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: busy ? null : onRename,
                child: const Text('Ubah nama'),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: busy ? null : onToggle,
                child: Text(
                  category.isActive ? 'Nonaktifkan' : 'Aktifkan kembali',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryStatusChip extends StatelessWidget {
  const _CategoryStatusChip({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? AppColors.successDim : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Text(
        isActive ? 'Aktif' : 'Nonaktif',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isActive ? const Color(0xFF15803D) : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _CategoryNameDialog extends StatefulWidget {
  const _CategoryNameDialog({required this.originalName, required this.save});

  final String? originalName;
  final Future<void> Function(String) save;

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.originalName);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await widget.save(_name.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = userMessage(error);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.originalName == null ? 'Tambah kategori' : 'Ubah nama'),
    scrollable: true,
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _name,
        autofocus: true,
        readOnly: _saving,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Nama kategori',
          errorText: _error,
          errorMaxLines: 4,
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onFieldSubmitted: (_) => _submit(),
        validator: (value) {
          final name = (value ?? '').trim();
          if (name.isEmpty) return 'Nama kategori wajib diisi.';
          if (name.runes.length > 80) {
            return 'Nama kategori paling banyak 80 karakter.';
          }
          return null;
        },
      ),
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _saving ? null : _submit,
        child: Text(_saving ? 'Menyimpan' : 'Simpan'),
      ),
    ],
  );
}
