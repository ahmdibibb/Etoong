import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/product_category.dart';
import '../../providers/product_provider.dart';
import '../../utils/app_error_message.dart';
import '../../utils/outlet_change_notice.dart';
import '../../widgets/app_bar_navigation_lead.dart';

class ManageProductCategoriesScreen extends ConsumerStatefulWidget {
  const ManageProductCategoriesScreen({super.key});

  @override
  ConsumerState<ManageProductCategoriesScreen> createState() =>
      _ManageProductCategoriesScreenState();
}

class _ManageProductCategoriesScreenState
    extends ConsumerState<ManageProductCategoriesScreen> {
  bool _changingStatus = false;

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
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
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
    final theme = Theme.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 24;
    return Scaffold(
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
                  8,
                  constraints.maxWidth < 450 ? 16 : 24,
                  24,
                ),
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 12,
                    spacing: 16,
                    children: [
                      const Text('Berlaku untuk semua cabang'),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _changingStatus || !categories.hasValue
                            ? null
                            : () => _edit(),
                        child: const Text('Tambah kategori'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  categories.when(
                    loading: () => const Align(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Memuat kategori',
                      ),
                    ),
                    error: (error, _) => Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(userMessage(error)),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () =>
                              ref.invalidate(productCategoriesProvider),
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                    data: (rows) => rows.isEmpty
                        ? const Text('Belum ada kategori produk.')
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final category in rows) ...[
                                const Divider(),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        category.name,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 4,
                                        children: [
                                          Text(
                                            category.isActive
                                                ? 'Aktif'
                                                : 'Nonaktif',
                                          ),
                                          Text(
                                            '${category.productCount} produk di cabang ini',
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        children: [
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: _changingStatus
                                                ? null
                                                : () => _edit(category),
                                            child: const Text('Ubah nama'),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              minimumSize: const Size(48, 48),
                                            ),
                                            onPressed: _changingStatus
                                                ? null
                                                : () => _toggle(category),
                                            child: Text(
                                              category.isActive
                                                  ? 'Nonaktifkan'
                                                  : 'Aktifkan kembali',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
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
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: Text(_saving ? 'Menyimpan' : 'Simpan'),
      ),
    ],
  );
}
