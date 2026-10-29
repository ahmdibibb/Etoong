import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/product.dart';
import '../../config/app_constants.dart';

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
  String _selectedCategory = AppCategories.makanan;
  bool _isLoading = false;
  bool _trackStock = false;
  Product? _existingProduct;

  final _categories = AppCategories.all;

  bool get isEditing => widget.productId != null;

  /// Produk lama yang sebelumnya TIDAK melacak stok. Saat stok baru
  /// diaktifkan, kasir harus bisa mengisi stok awal (bukan read-only).
  bool get _isUntrackedLegacy =>
      isEditing && !(_existingProduct?.trackStock ?? false);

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
      _selectedCategory = _existingProduct!.category;
      _trackStock = _existingProduct!.trackStock;
      // Produk lama yang belum melacak stok: biarkan kosong agar kasir
      // mengisi stok awal secara sadar (bukan mewarisi 0 diam-diam).
      _stockController.text = _existingProduct!.trackStock
          ? _existingProduct!.currentStock.toString()
          : '';
    } catch (_) {
      // Produk tidak ditemukan di cache lokal, kembali ke halaman sebelumnya
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.pop();
          ScaffoldMessenger.of(context).showSnackBar(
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
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final userId = ref.read(currentUserProvider)?.id;
    final data = <String, dynamic>{
      'name': _nameController.text.trim(),
      'category': _selectedCategory,
      'price': int.parse(_priceController.text.trim()),
      'description': _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      'created_by': userId,
      'track_stock': _trackStock,
    };

    // Stok awal diisi saat produk baru ATAU saat produk lama yang sebelumnya
    // tidak dilacak baru diaktifkan stoknya. Saat edit produk yang sudah
    // melacak stok, stok hanya berubah lewat transaksi/void di server.
    if ((!isEditing || _isUntrackedLegacy) && _trackStock) {
      data['current_stock'] = int.tryParse(_stockController.text.trim()) ?? 0;
    }

    String? errorMessage;
    if (isEditing) {
      errorMessage = await ref
          .read(productsProvider.notifier)
          .updateProduct(widget.productId!, data);
    } else {
      errorMessage = await ref
          .read(productsProvider.notifier)
          .createProduct(data);
    }

    setState(() => _isLoading = false);

    if (errorMessage == null && mounted) {
      context.pop();
      ScaffoldMessenger.of(context).showSnackBar(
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
                context.pop();
                ScaffoldMessenger.of(context).showSnackBar(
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
          onPressed: () => context.pop(),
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
                  LayoutBuilder(
                    builder: (context, constraints) {
                      return DropdownMenu<String>(
                        initialSelection: _selectedCategory,
                        width: constraints.maxWidth,
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          color: AppColors.textPrimary,
                        ),
                        inputDecorationTheme: const InputDecorationTheme(
                          filled: true,
                          fillColor: Colors.transparent,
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
                        trailingIcon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AppColors.goldBase,
                        ),
                        selectedTrailingIcon: const Icon(
                          Icons.keyboard_arrow_up,
                          color: AppColors.goldBase,
                        ),
                        menuStyle: const MenuStyle(
                          backgroundColor: WidgetStatePropertyAll(
                            AppColors.surface,
                          ),
                          elevation: WidgetStatePropertyAll(4),
                        ),
                        dropdownMenuEntries: _categories
                            .map(
                              (c) => DropdownMenuEntry(
                                value: c,
                                label: c,
                                style: const ButtonStyle(
                                  textStyle: WidgetStatePropertyAll(
                                    TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                    ),
                                  ),
                                  foregroundColor: WidgetStatePropertyAll(
                                    AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onSelected: (value) {
                          if (value != null) {
                            setState(() => _selectedCategory = value);
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 32),

                  // HARGA
                  _buildLabel('HARGA (RP)'),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _priceController,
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
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Manajemen stok belum aktif untuk toko ini. '
                        'Aktifkan di Pengaturan → Informasi Outlet.',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  if (storeInventoryEnabled && _trackStock) ...[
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
                        'Stok berubah otomatis dari transaksi dan pembatalan.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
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
            if (isEditing) ...[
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
            ),
          ],
        ),
      ),
    );
  }
}
