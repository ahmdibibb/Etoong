import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../config/permissions.dart';
import '../../models/product.dart';
import '../../models/store_member.dart';
import '../../config/app_constants.dart';
import '../../features/business_onboarding/providers/business_types_provider.dart';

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

  return {
    for (final entry in candidate.entries)
      if (entry.key != 'created_by' &&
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

  /// Belum ada izin `products.delete`; cerminkan batas role O/M dari matriks.
  bool get _canDelete =>
      const {StoreRole.owner, StoreRole.manager}.contains(_access?.role);

  /// Saran kategori dari organization; fallback ke seed lama bila belum termuat.
  List<String> get _categoryNames {
    final categories = ref.watch(productCategoriesProvider).value;
    if (categories == null || categories.isEmpty) return AppCategories.all;
    return categories.map((category) => category.name).toList();
  }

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
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final userId = ref.read(currentUserProvider)?.id;
    var data = <String, dynamic>{
      'name': _nameController.text.trim(),
      'category': _categoryController.text.trim(),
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
      'is_active': _isActive,
    };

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

    setState(() => _isLoading = false);

    if (errorMessage == null && mounted) {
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
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan:\n$errorMessage'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  void _handleDelete() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text(
          'Hapus Produk',
          style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Apakah Anda yakin ingin menghapus produk ini?',
          style: TextStyle(fontFamily: 'Inter'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref
                  .read(productsProvider.notifier)
                  .deleteProduct(widget.productId!);
              if (mounted) {
                final messenger = ScaffoldMessenger.of(context);
                _leaveForm();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Produk berhasil dihapus'),
                    backgroundColor: AppColors.success,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.5,
        color: AppColors.textSecondary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storeInventoryEnabled = ref.watch(settingsProvider).inventoryEnabled;
    final setupDefaults = ref.watch(storeSetupDefaultsProvider).value;
    // Produk baru mengikuti kelompok tokonya; sentuhan pengguna tidak ditimpa.
    if (!isEditing && !_serviceTouched && setupDefaults != null) {
      _isService = setupDefaults.isServiceDefault;
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: AppColors.textPrimary,
            size: 24,
          ),
          onPressed: _leaveForm,
        ),
        title: Text(
          isEditing ? 'Edit Produk' : 'Tambah Produk',
          style: GoogleFonts.playfairDisplay(
            fontSize: 28,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Di tablet form tidak dibiarkan melar selebar layar: kolom dibatasi
          // 640dp lalu ditaruh di tengah, supaya label dan input tetap segaris.
          final sidePad = constraints.maxWidth > AppTheme.kMaxFormWidth
              ? (constraints.maxWidth - AppTheme.kMaxFormWidth) / 2
              : 24.0;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(sidePad, 24, sidePad, 40),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // NAMA PRODUK
                  _buildLabel('NAMA PRODUK'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _nameController,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      color: AppColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Colors.transparent,
                      hintText: 'Contoh: Kopi Susu Aren',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Nama produk wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 32),

                  // KATEGORI
                  _buildLabel('KATEGORI'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _categoryController,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ketik nama kategori',
                      hintStyle: const TextStyle(color: AppColors.textMuted),
                      suffixIcon: PopupMenuButton<String>(
                        tooltip: 'Pilih kategori yang ada',
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AppColors.goldBase,
                        ),
                        onSelected: (value) => _categoryController.text = value,
                        itemBuilder: (context) => _categoryNames
                            .map(
                              (name) => PopupMenuItem<String>(
                                value: name,
                                child: Text(name),
                              ),
                            )
                            .toList(),
                      ),
                      border: const UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Kategori wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 32),

                  // IDENTITAS PRODUK (Phase 2)
                  _buildLabel('SKU / KODE'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _skuController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Opsional, unik per toko',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildLabel('BARCODE'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _barcodeController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Opsional, untuk pemindaian di kasir',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('SATUAN'),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: _unitController,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'pcs',
                                hintStyle: TextStyle(
                                  color: AppColors.textMuted,
                                ),
                                border: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                enabledBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                focusedBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.goldBase,
                                  ),
                                ),
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel('HARGA BELI (RP)'),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: _purchasePriceController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Opsional',
                                hintStyle: TextStyle(
                                  color: AppColors.textMuted,
                                ),
                                border: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                enabledBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.border,
                                  ),
                                ),
                                focusedBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: AppColors.goldBase,
                                  ),
                                ),
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Produk jasa (tanpa stok)',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Switch(
                        value: _isService,
                        activeThumbColor: AppColors.goldBase,
                        onChanged: (value) => setState(() {
                          _serviceTouched = true;
                          _isService = value;
                          if (value) _trackStock = false;
                        }),
                      ),
                    ],
                  ),
                  if (isEditing)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Produk aktif (tampil di kasir)',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        Switch(
                          value: _isActive,
                          activeThumbColor: AppColors.goldBase,
                          onChanged: (value) =>
                              setState(() => _isActive = value),
                        ),
                      ],
                    ),
                  const SizedBox(height: 32),

                  // HARGA
                  _buildLabel('HARGA (RP)'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _priceController,
                    readOnly: !_canEditPrice,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      color: AppColors.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Colors.transparent,
                      hintText: '0',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      isDense: true,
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
                  if (isEditing && !_canEditPrice)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Perubahan harga jual memerlukan izin khusus. '
                        'Anda tetap dapat mengubah data produk lainnya.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  const SizedBox(height: 32),

                  // PENGELOLAAN STOK
                  _buildLabel('PENGELOLAAN STOK'),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lacak stok produk ini',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            color: storeInventoryEnabled
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                      Switch(
                        value: _trackStock && storeInventoryEnabled,
                        activeThumbColor: AppColors.goldBase,
                        onChanged: storeInventoryEnabled
                            ? (value) => setState(() => _trackStock = value)
                            : null,
                      ),
                    ],
                  ),
                  if (!storeInventoryEnabled)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Manajemen stok belum aktif untuk toko ini. '
                        'Aktifkan di Pengaturan → Informasi Outlet.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  if (storeInventoryEnabled && _trackStock) ...[
                    const SizedBox(height: 20),
                    _buildLabel('STOK MINIMUM (PERINGATAN)'),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _minStockController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        color: AppColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        hintText: '0',
                        hintStyle: TextStyle(color: AppColors.textMuted),
                        border: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppColors.goldBase),
                        ),
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (isEditing && !_isUntrackedLegacy) ...[
                      Text(
                        'Sisa stok saat ini: ${_existingProduct?.currentStock ?? 0}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Stok berubah otomatis dari transaksi, pembelian, dan opname.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                      if (canWidget(ref, Perm.inventoryAdjust)) ...[
                        const SizedBox(height: 16),
                        _buildLabel('KOREKSI STOK (OPSIONAL)'),
                        const SizedBox(height: 4),
                        TextFormField(
                          controller: _stockController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 18,
                            color: AppColors.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Isi hanya bila ingin mengoreksi',
                            hintStyle: TextStyle(color: AppColors.textMuted),
                            border: UnderlineInputBorder(
                              borderSide: BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: AppColors.border),
                            ),
                            focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: AppColors.goldBase),
                            ),
                            contentPadding: EdgeInsets.symmetric(vertical: 8),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Koreksi dicatat sebagai mutasi stok beserta alasannya.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ] else ...[
                      _buildLabel('STOK AWAL'),
                      const SizedBox(height: 4),
                      TextFormField(
                        controller: _stockController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          color: AppColors.textPrimary,
                        ),
                        decoration: const InputDecoration(
                          filled: true,
                          fillColor: Colors.transparent,
                          hintText: '0',
                          hintStyle: TextStyle(color: AppColors.textMuted),
                          border: UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.border),
                          ),
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.border),
                          ),
                          focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: AppColors.goldBase),
                          ),
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
                          isDense: true,
                        ),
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
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Produk ini sebelumnya tidak melacak stok '
                            '(tercatat: ${_existingProduct?.currentStock ?? 0}). '
                            'Nilai di atas menjadi stok awal dan menggantikan '
                            'angka tersebut.',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                    ],
                  ],
                  const SizedBox(height: 32),

                  // DESKRIPSI
                  _buildLabel('DESKRIPSI (OPSIONAL)'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 5,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Masukkan deskripsi produk',
                      hintStyle: const TextStyle(color: AppColors.textMuted),
                      filled: true,
                      fillColor: Colors.transparent,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.goldBase),
                      ),
                      contentPadding: const EdgeInsets.all(16),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: Container(
        color: AppColors.bg,
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isEditing && _canDelete) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _handleDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: Text(
                    'HAPUS PRODUK',
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_canManage)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldBase,
                    foregroundColor: AppColors.bgDark,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    elevation: 1,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: AppColors.bgDark,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          isEditing ? 'SIMPAN PERUBAHAN' : 'TAMBAH PRODUK',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                ),
              )
            else
              const Text(
                'Anda tidak memiliki izin mengubah produk.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}
