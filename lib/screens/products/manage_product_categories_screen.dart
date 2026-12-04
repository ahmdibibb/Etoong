import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_theme.dart';
import '../../features/devices/providers/device_providers.dart';
import '../../models/product_category.dart';
import '../../providers/branch_provider.dart';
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
      if (mounted) showOutletChangeNotice(context, ref, 'kategori produk');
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
    final role = ref.watch(currentRoleProvider);
    final inPusat =
        isOwnerRole(role) &&
        resolveEffectiveWorkspace(
              role: role,
              cashierMode: ref.watch(cashierModeProvider),
              readWorkspace: () => ref.watch(workspaceProvider),
            ) ==
            OwnerWorkspace.pusat;
    if (inPusat) {
      return AppPage(
        title: 'Kategori Produk',
        scrollable: false,
        child: ref
            .watch(productCategoryUsageProvider)
            .when(
              loading: () => const Center(child: _CategoryLoading()),
              error: (error, _) => _ErrorRetry(
                message: userMessage(error),
                onRetry: () => ref.invalidate(productCategoryUsageProvider),
              ),
              data: (rows) => _buildOutletGroups(context, rows),
            ),
      );
    }

    final outlet = ref.watch(activeBranchNameProvider);
    final categories = ref.watch(productCategoriesProvider);
    return AppPage(
      title: outlet.isEmpty ? 'Kategori Produk' : 'Kategori Produk · $outlet',
      scrollable: false,
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed:
              _changingStatus || categories.isLoading || !categories.hasValue
              ? null
              : () => _edit(),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Tambah kategori'),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          categories.when(
            skipLoadingOnRefresh: false,
            loading: () => const Align(child: _CategoryLoading()),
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
        ],
      ),
    );
  }

  Widget _buildOutletGroups(
    BuildContext context,
    List<ProductCategoryUsage> rows,
  ) {
    final byOutlet = <String, List<ProductCategoryUsage>>{};
    for (final row in rows) {
      (byOutlet[row.storeId] ??= []).add(row);
    }
    final outlets = [
      for (final entry in byOutlet.entries)
        ReportFilterOption(id: entry.key, label: entry.value.first.storeName),
    ]..sort((a, b) => a.label.compareTo(b.label));
    final selected = byOutlet.containsKey(_selectedStoreId)
        ? _selectedStoreId
        : null;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const Text('Untuk mengubah kategori, masuk ke outlet.'),
        const SizedBox(height: 12),
        if (outlets.isNotEmpty)
          ReportOutletField(
            key: const ValueKey('category-outlet-filter'),
            storeId: selected,
            activeName: 'Semua outlet',
            outlets: outlets,
            onChanged: (value) => setState(() => _selectedStoreId = value),
          ),
        if (outlets.isEmpty) const Text('Belum ada kategori produk.'),
        for (final outlet in outlets)
          if (selected == null || outlet.id == selected)
            _CategoryOutletGroup(
              key: ValueKey('category-outlet-${outlet.id}'),
              name: outlet.label,
              rows: byOutlet[outlet.id]!,
            ),
      ],
    );
  }
}

class _CategoryLoading extends StatelessWidget {
  const _CategoryLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 24),
    child: CircularProgressIndicator(semanticsLabel: 'Memuat kategori'),
  );
}

class _CategoryOutletGroup extends StatelessWidget {
  const _CategoryOutletGroup({
    super.key,
    required this.name,
    required this.rows,
  });

  final String name;
  final List<ProductCategoryUsage> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final visible = rows.where(
      (r) => r.categoryId != null || r.totalProductCount > 0,
    );
    final active = rows.fold(0, (sum, row) => sum + row.activeProductCount);
    final total = rows.fold(0, (sum, row) => sum + row.totalProductCount);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(name, style: text.titleMedium)),
          Text('$active aktif · $total total produk', style: text.bodyMedium),
          const Divider(),
          if (visible.isEmpty) const Text('Belum ada kategori produk.'),
          for (final row in visible)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        row.categoryName ?? 'Tanpa kategori',
                        style: text.titleSmall,
                      ),
                      if (row.categoryIsActive == false)
                        const _CategoryStatusChip(isActive: false),
                    ],
                  ),
                  Text(
                    '${row.activeProductCount} aktif · ${row.totalProductCount} total',
                  ),
                ],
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
  Widget build(BuildContext context) => Wrap(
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
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(category.name, style: theme.textTheme.titleMedium),
              _CategoryStatusChip(isActive: category.isActive),
            ],
          ),
          const SizedBox(height: 6),
          Text('${category.productCount} produk di outlet ini'),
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: isActive ? AppColors.successSurface : AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
    ),
    child: Text(
      isActive ? 'Aktif' : 'Nonaktif',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: isActive ? const Color(0xFF15803D) : AppColors.textPrimary,
      ),
    ),
  );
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
