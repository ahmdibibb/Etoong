import 'dart:math' as math;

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
import '../../utils/responsive.dart';
import '../../widgets/app_page.dart';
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

    return AppPage(
      title: 'Kategori Produk',
      scrollable: false,
      actions: [
        if (!inPusat)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _changingStatus || !categories.hasValue
                ? null
                : () => _edit(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tambah kategori'),
          ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: inPusat
            ? _buildPusatBody(context, categories, usageAsync!)
            : _buildOutletBody(context, categories),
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

    if (context.isTablet) {
      final outletColumns = [
        for (final row in usageRows)
          if (selectedStoreId == null || row.storeId == selectedStoreId)
            row,
      ];
      final columnMap = <String, String>{};
      for (final row in outletColumns) {
        columnMap.putIfAbsent(
          row.storeId,
          () => row.storeName.isNotEmpty ? row.storeName : 'Outlet',
        );
      }
      final columns = [
        for (final entry in columnMap.entries)
          ReportFilterOption(id: entry.key, label: entry.value),
      ]..sort((a, b) => a.label.compareTo(b.label));

      return [
        _PusatCategoryMatrix(
          categories: categories,
          usageRows: usageRows,
          uncategorizedRows: uncategorized,
          outletColumns: columns,
          selectedStoreId: selectedStoreId,
        ),
      ];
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
      const _NoticeBanner(
        icon: Icons.warning_amber_rounded,
        text: 'Perubahan kategori berlaku untuk semua outlet.',
        backgroundColor: AppColors.warningSurface,
        borderColor: AppColors.warning,
        textColor: AppColors.warningOn,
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
            : AppResponsiveGrid(
                minTileWidth: context.isTablet ? 340 : 280,
                spacing: 16,
                maxColumns: context.isTablet ? 2 : 1,
                children: [
                  for (final category in rows)
                    _OutletCategoryCard(
                      category: category,
                      busy: _changingStatus,
                      onRename: () => _edit(category),
                      onToggle: () => _toggle(category),
                    ),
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
  });

  final IconData icon;
  final String text;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: borderColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: textColor),
          const SizedBox(width: 8),
          Expanded(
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
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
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
                    fontSize: 16,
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
              fontSize: 13,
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
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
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
                    fontSize: 16,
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
              fontSize: 13,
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

class _PusatCategoryMatrix extends StatelessWidget {
  const _PusatCategoryMatrix({
    required this.categories,
    required this.usageRows,
    required this.uncategorizedRows,
    required this.outletColumns,
    required this.selectedStoreId,
  });

  final List<ProductCategory> categories;
  final List<ProductCategoryUsage> usageRows;
  final List<ProductCategoryUsage> uncategorizedRows;
  final List<ReportFilterOption> outletColumns;
  final String? selectedStoreId;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5);
    final headerHeight = 48.0 + (textScale - 1.0) * 36.0;
    final rowHeight = 88.0 + (textScale - 1.0) * 84.0;

    final rows = <({ProductCategory category, List<ProductCategoryUsage> usage, bool showStatus})>[
      for (final category in categories)
        (
          category: category,
          usage: [
            for (final row in usageRows)
              if (row.categoryId == category.id &&
                  (selectedStoreId == null || row.storeId == selectedStoreId))
                row,
          ],
          showStatus: true,
        ),
      if (uncategorizedRows.isNotEmpty)
        (
          category: const ProductCategory(
            id: '',
            name: 'Tanpa kategori',
            isActive: true,
          ),
          usage: uncategorizedRows,
          showStatus: false,
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 800.0;
          final pinnedWidth = (totalWidth * 0.30).clamp(210.0, 270.0);
          final rightAvailable = math.max(160.0, totalWidth - pinnedWidth);
          final colWidth = outletColumns.isEmpty
              ? rightAvailable
              : math.max(155.0, rightAvailable / outletColumns.length);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                key: const ValueKey('category-matrix-pinned-column'),
                width: pinnedWidth,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(right: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: headerHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      color: const Color(0xFFF8FAFC),
                      alignment: Alignment.centerLeft,
                      child: const Text(
                        'Kategori',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    for (final row in rows) _buildPinnedRowCell(row, rowHeight),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('category-matrix-horizontal-scroll'),
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: outletColumns.isEmpty
                        ? rightAvailable
                        : colWidth * outletColumns.length,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: headerHeight,
                          color: const Color(0xFFF8FAFC),
                          child: Row(
                            children: [
                              for (final outlet in outletColumns)
                                SizedBox(
                                  width: colWidth,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        outlet.label,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        for (final row in rows)
                          Container(
                            height: rowHeight,
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: AppColors.border),
                              ),
                            ),
                            child: Row(
                              children: [
                                for (final outlet in outletColumns)
                                  SizedBox(
                                    width: colWidth,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: _buildOutletCell(
                                          row.usage,
                                          outlet.id,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPinnedRowCell(
    ({ProductCategory category, List<ProductCategoryUsage> usage, bool showStatus})
        row,
    double height,
  ) {
    var activeTotal = 0;
    var allTotal = 0;
    for (final u in row.usage) {
      activeTotal += u.activeProductCount;
      allTotal += u.totalProductCount;
    }
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.category.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (row.showStatus) ...[
                const SizedBox(width: 6),
                _CategoryStatusChip(isActive: row.category.isActive),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$activeTotal aktif · $allTotal total produk',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutletCell(
    List<ProductCategoryUsage> usage,
    String storeId,
  ) {
    final match = usage.where((u) => u.storeId == storeId).firstOrNull;
    final active = match?.activeProductCount ?? 0;
    final total = match?.totalProductCount ?? 0;
    return Text(
      '$active aktif · $total total',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        fontWeight: total > 0 ? FontWeight.w600 : FontWeight.w400,
        color: total > 0 ? AppColors.textPrimary : AppColors.textSecondary,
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
