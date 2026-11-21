import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../config/permissions.dart';
import '../../models/product.dart';
import '../../models/product_category.dart';
import '../../models/store_member.dart';
import '../../config/app_constants.dart';
import '../../features/business_onboarding/providers/business_types_provider.dart';
import '../../utils/app_error_message.dart';

/// Payload update produk dari field yang berubah saja.
///
/// `price` yang tidak berubah sengaja tidak dikirim supaya trigger server tidak
/// membaca update atribut biasa sebagai percobaan perubahan harga.
@visibleForTesting
Map<String, dynamic> buildProductUpdatePayload(
  Product existing,
  Map<String, dynamic> candidate,
) {
  final current = <String, dynamic>{
    'name': existing.name,
    'category': existing.category,
    'category_id': existing.categoryId,
    'price': existing.price,
    'description': existing.description,
    'track_stock': existing.trackStock,
    'sku': existing.sku,
    'barcode': existing.barcode,
    'unit': existing.unit,
    'purchase_price': existing.purchasePrice,
    'is_service': existing.isService,
    'min_stock': existing.minStock,
    'is_active': existing.isActive,
  };

  final sameCategorySelection =
      existing.categoryId != null &&
      candidate['category_id'] == existing.categoryId;
  return {
    for (final entry in candidate.entries)
      if (entry.key != 'created_by' &&
          !(entry.key == 'category' && sameCategorySelection) &&
          (!current.containsKey(entry.key) ||
              current[entry.key] != entry.value))
        entry.key: entry.value,
  };
}

class ProductFormScreen extends ConsumerStatefulWidget {
  final String? productId;

  const ProductFormScreen({super.key, this.productId});

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _stockController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _unitController = TextEditingController(text: 'pcs');
  final _purchasePriceController = TextEditingController();
  final _minStockController = TextEditingController(text: '0');
  final _categoryController = TextEditingController(
    text: AppCategories.makanan,
  );
  bool _isLoading = false;
  bool _trackStock = false;
  bool _isService = false;
  bool _serviceTouched = false;
  bool _isActive = true;
  Product? _existingProduct;
  String? _selectedCategoryId;

  bool get isEditing => widget.productId != null;

  /// `null` saat izin gagal dibaca: seluruh aksi kelola ikut terkunci.
  /// Saat refresh berjalan nilai terakhir tetap dipakai supaya formulir tidak
  /// berubah bentuk di tengah pengisian.
  StoreAccess? get _access {
    final access = ref.watch(storeAccessProvider);
    return access.hasError ? null : access.value;
  }

  bool get _canManage => _access?.can(Perm.productsManage) ?? false;

  /// Produk baru: harga boleh diisi O/M/G. Produk lama: hanya pemegang
  /// `products.price.edit`.
  bool get _canEditPrice =>
      !isEditing || (_access?.can(Perm.productsPriceEdit) ?? false);

  bool get _canDelete => _access?.can(Perm.productsDelete) ?? false;

  /// Produk lama yang sebelumnya TIDAK melacak stok. Saat stok baru
  /// diaktifkan, kasir harus bisa mengisi stok awal (bukan read-only).
  bool get _isUntrackedLegacy =>
      isEditing && !(_existingProduct?.trackStock ?? false);

  void _leaveForm() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/products');
    }
  }

  @override
  void initState() {
    super.initState();
    if (isEditing) {
      _loadProduct();
    }
  }

  void _loadProduct() {
    final products = ref.read(productsProvider).value ?? [];
    try {
      _existingProduct = products.firstWhere((p) => p.id == widget.productId);
      _nameController.text = _existingProduct!.name;
      _priceController.text = _existingProduct!.price.toString();
      _descriptionController.text = _existingProduct!.description ?? '';
      _categoryController.text = _existingProduct!.category;
      _trackStock = _existingProduct!.trackStock;
      _skuController.text = _existingProduct!.sku ?? '';
      _barcodeController.text = _existingProduct!.barcode ?? '';
      _unitController.text = _existingProduct!.unit;
      _purchasePriceController.text =
          _existingProduct!.purchasePrice?.toString() ?? '';
      _minStockController.text = _existingProduct!.minStock.toString();
      _isService = _existingProduct!.isService;
      _isActive = _existingProduct!.isActive;
      // Produk lama yang belum melacak stok: biarkan kosong agar kasir
      // mengisi stok awal secara sadar (bukan mewarisi 0 diam-diam).
      _stockController.text = _existingProduct!.trackStock
          ? _existingProduct!.currentStock.toString()
          : '';
    } catch (_) {
      // Produk tidak ditemukan di cache lokal, kembali ke halaman sebelumnya
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          _leaveForm();
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Produk tidak ditemukan'),
              backgroundColor: Colors.red,
            ),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _stockController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _unitController.dispose();
    _purchasePriceController.dispose();
    _minStockController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final userId = ref.read(currentUserProvider)?.id;
    var data = <String, dynamic>{
      'name': _nameController.text.trim(),
      'price': int.parse(_priceController.text.trim()),
      'description': _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      'created_by': userId,
      'track_stock': _trackStock,
      'sku': _skuController.text.trim().isEmpty
          ? null
          : _skuController.text.trim(),
      'barcode': _barcodeController.text.trim().isEmpty
          ? null
          : _barcodeController.text.trim(),
      'unit': _unitController.text.trim().isEmpty
          ? 'pcs'
          : _unitController.text.trim(),
      'purchase_price': int.tryParse(_purchasePriceController.text.trim()),
      'min_stock': int.tryParse(_minStockController.text.trim()) ?? 0,
      'is_service': _isService,
    };
    final category = _categoryController.text.trim();
    if (!isEditing ||
        category != _existingProduct!.category ||
        _selectedCategoryId != null) {
      data['category'] = category;
      data['category_id'] = _selectedCategoryId;
    }

    // Stok awal saat MEMBUAT produk ikut pada insert (server mencatatnya
    // sebagai mutasi `opening_balance`). Saat EDIT, `current_stock` tidak
    // boleh ditulis langsung — perubahan stok lewat RPC ledger.
    final openingStock = int.tryParse(_stockController.text.trim());
    if (!isEditing && _trackStock && !_isService) {
      data['current_stock'] = openingStock ?? 0;
    }

    String? errorMessage;
    if (isEditing) {
      data = buildProductUpdatePayload(_existingProduct!, data);
      if (data.isNotEmpty) {
        errorMessage = await ref
            .read(productsProvider.notifier)
            .updateProduct(widget.productId!, data);
      }
    } else {
      errorMessage = await ref
          .read(productsProvider.notifier)
          .createProduct(data);
    }

    // Edit: koreksi stok awal dilakukan lewat ledger agar terekam & berizin.
    if (errorMessage == null &&
        isEditing &&
        _trackStock &&
        !_isService &&
        openingStock != null &&
        openingStock != (_existingProduct?.currentStock ?? 0)) {
      final adjustError = await ref
          .read(stockAdjustmentProvider.notifier)
          .setOpeningStock(
            productId: widget.productId!,
            quantity: openingStock,
            reason: 'Penyesuaian stok dari form produk',
          );
      if (adjustError != null) errorMessage = adjustError;
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage == null) {
      final messenger = ScaffoldMessenger.of(context);
      _leaveForm();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isEditing
                ? 'Produk berhasil diperbarui'
                : 'Produk berhasil ditambahkan',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  Future<void> _changeStatus(bool active) async {
    if (_isLoading || !isEditing || !_canDelete) return;
    setState(() => _isLoading = true);
    final error = await ref.read(productsProvider.notifier).updateProduct(
      widget.productId!,
      {'is_active': active},
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (error == null) _isActive = active;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              (active ? 'Produk diaktifkan kembali.' : 'Produk dinonaktifkan.'),
        ),
      ),
    );
  }

  Future<void> _handleDelete() async {
    if (_isLoading || !_canDelete) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${_existingProduct!.name}?'),
        scrollable: true,
        content: const Text(
          'Produk akan dihapus dan tidak bisa dikembalikan. '
          'Produk yang sudah dipakai hanya bisa dinonaktifkan.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus permanen'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !_canDelete) return;
    setState(() => _isLoading = true);
    try {
      await ref
          .read(productsProvider.notifier)
          .deleteProduct(widget.productId!);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      _leaveForm();
      messenger.showSnackBar(const SnackBar(content: Text('Produk dihapus.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (error is PostgrestException &&
          error.code == '23514' &&
          error.details == 'PK08_PRODUCT_IN_USE') {
        final deactivate = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Produk tidak bisa dihapus'),
            content: Text(
              _isActive
                  ? userMessage(error)
                  : 'Produk ini sudah pernah dipakai dan sudah nonaktif.',
            ),
            scrollable: true,
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Kembali'),
              ),
              if (_isActive)
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Nonaktifkan'),
                ),
            ],
          ),
        );
        if (mounted && deactivate == true) await _changeStatus(false);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
    }
  }

  InputDecoration _decoration(
    String label, {
    String? hint,
    String? helper,
    String? prefix,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: 3,
      prefixText: prefix,
      suffixIcon: suffix,
      floatingLabelBehavior: FloatingLabelBehavior.always,
    );
  }

  Widget _section(String title, {bool first = false}) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 28, bottom: 12),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storeInventoryEnabled = ref.watch(settingsProvider).inventoryEnabled;
    final categories =
        ref.watch(productCategoriesProvider).value ?? const <ProductCategory>[];
    final categoryIsInactive = categories.any(
      (category) =>
          !category.isActive &&
          (_existingProduct?.categoryId == category.id ||
              (_existingProduct?.categoryId == null &&
                  _existingProduct?.category == category.name)) &&
          _categoryController.text == _existingProduct?.category,
    );
    final setupDefaults = ref.watch(storeSetupDefaultsProvider).value;
    // Produk baru mengikuti kelompok tokonya; sentuhan pengguna tidak ditimpa.
    if (!isEditing && !_serviceTouched && setupDefaults != null) {
      _isService = setupDefaults.isServiceDefault;
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back),
          onPressed: _leaveForm,
        ),
        title: Text(isEditing ? 'Edit Produk' : 'Tambah Produk'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Di tablet form tidak dibiarkan melar selebar layar: kolom dibatasi
          // 640dp lalu ditaruh di tengah, supaya label dan input tetap segaris.
          final sidePad = constraints.maxWidth > AppTheme.kMaxFormWidth
              ? (constraints.maxWidth - AppTheme.kMaxFormWidth) / 2
              : 24.0;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(sidePad, 16, sidePad, 32),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _section('Informasi produk', first: true),
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration(
                      'Nama produk',
                      hint: 'Contoh: Kopi Susu Aren',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Nama produk wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _categoryController,
                    onChanged: (_) =>
                        setState(() => _selectedCategoryId = null),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration(
                      'Kategori',
                      hint: 'Ketik atau pilih kategori',
                      helper: categoryIsInactive ? 'Kategori nonaktif' : null,
                      suffix: PopupMenuButton<ProductCategory>(
                        enabled: categories.any(
                          (category) => category.isActive,
                        ),
                        tooltip: 'Pilih kategori yang ada',
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AppColors.goldBase,
                        ),
                        onSelected: (category) => setState(() {
                          _selectedCategoryId = category.id;
                          _categoryController.text = category.name;
                        }),
                        itemBuilder: (_) => [
                          for (final category in categories)
                            if (category.isActive)
                              PopupMenuItem(
                                value: category,
                                child: Text(category.name),
                              ),
                        ],
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Kategori wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _skuController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration(
                      'SKU / kode',
                      hint: 'Opsional, unik per toko',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _barcodeController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration(
                      'Barcode',
                      hint: 'Opsional, untuk pemindaian di kasir',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _unitController,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration('Satuan', hint: 'pcs'),
                  ),

                  _section('Harga'),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _priceController,
                          readOnly: !_canEditPrice,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          decoration: _decoration(
                            'Harga jual',
                            hint: '0',
                            prefix: 'Rp ',
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Harga wajib diisi';
                            }
                            if (int.tryParse(value) == null) {
                              return 'Masukkan angka';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _purchasePriceController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          decoration: _decoration(
                            'Harga beli',
                            hint: 'Opsional',
                            prefix: 'Rp ',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isEditing && !_canEditPrice)
                    _note(
                      'Perubahan harga jual memerlukan izin khusus. '
                      'Anda tetap dapat mengubah data produk lainnya.',
                    ),

                  _section('Jenis dan status'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Produk jasa (tanpa stok)'),
                    subtitle: const Text(
                      'Jasa tidak mengurangi stok saat dijual.',
                    ),
                    value: _isService,
                    activeThumbColor: AppColors.goldBase,
                    onChanged: (value) => setState(() {
                      _serviceTouched = true;
                      _isService = value;
                      if (value) _trackStock = false;
                    }),
                  ),
                  if (isEditing && _canDelete)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        _isActive
                            ? 'Produk aktif (tampil di kasir)'
                            : 'Produk nonaktif',
                      ),
                      subtitle: Text(
                        _isActive ? 'Nonaktifkan' : 'Aktifkan kembali',
                      ),
                      value: _isActive,
                      activeThumbColor: AppColors.goldBase,
                      onChanged: _isLoading ? null : _changeStatus,
                    ),
                  if (isEditing && !_canDelete && !_isActive)
                    const Text('Produk nonaktif'),

                  if (!_isService) ...[
                    _section('Stok'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Lacak stok produk ini'),
                      subtitle: storeInventoryEnabled
                          ? null
                          : const Text(
                              'Manajemen stok belum aktif untuk toko ini. '
                              'Aktifkan di Pengaturan → Informasi Outlet.',
                            ),
                      value: _trackStock && storeInventoryEnabled,
                      activeThumbColor: AppColors.goldBase,
                      onChanged: storeInventoryEnabled
                          ? (value) => setState(() => _trackStock = value)
                          : null,
                    ),
                    if (storeInventoryEnabled && _trackStock) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _minStockController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        decoration: _decoration(
                          'Stok minimum (peringatan)',
                          hint: '0',
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (isEditing && !_isUntrackedLegacy) ...[
                        Text(
                          'Sisa stok saat ini: ${_existingProduct?.currentStock ?? 0}',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        _note(
                          'Stok berubah otomatis dari transaksi, pembelian, '
                          'dan opname.',
                        ),
                        if (canWidget(ref, Perm.inventoryAdjust)) ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _stockController,
                            keyboardType: TextInputType.number,
                            decoration: _decoration(
                              'Koreksi stok (opsional)',
                              hint: 'Isi hanya bila ingin mengoreksi',
                              helper:
                                  'Koreksi dicatat sebagai mutasi stok '
                                  'beserta alasannya.',
                            ),
                          ),
                        ],
                      ] else ...[
                        TextFormField(
                          controller: _stockController,
                          keyboardType: TextInputType.number,
                          decoration: _decoration('Stok awal', hint: '0'),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Stok awal wajib diisi';
                            }
                            if (int.tryParse(value.trim()) == null) {
                              return 'Masukkan angka';
                            }
                            return null;
                          },
                        ),
                        if (_isUntrackedLegacy)
                          _note(
                            'Produk ini sebelumnya tidak melacak stok '
                            '(tercatat: ${_existingProduct?.currentStock ?? 0}). '
                            'Nilai di atas menjadi stok awal dan menggantikan '
                            'angka tersebut.',
                          ),
                      ],
                    ],
                  ],

                  _section('Deskripsi'),
                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 4,
                    decoration: _decoration(
                      'Deskripsi (opsional)',
                      hint: 'Masukkan deskripsi produk',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Center(
            // heightFactor 1: tanpa ini Center melebar setinggi layar dan
            // menelan seluruh isi form.
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.kMaxFormWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isEditing && _canDelete) ...[
                    OutlinedButton(
                      onPressed: _isLoading ? null : _handleDelete,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB91C1C),
                        side: const BorderSide(color: Color(0xFFB91C1C)),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('Hapus permanen'),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_canManage)
                    ElevatedButton(
                      onPressed: _isLoading ? null : _handleSave,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              isEditing ? 'Simpan perubahan' : 'Simpan produk',
                            ),
                    )
                  else
                    Text(
                      'Anda tidak memiliki izin mengubah produk.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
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
