import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../features/business_onboarding/models/business_type.dart';
import '../../../features/business_onboarding/providers/business_types_provider.dart';

class OutletSettingsSheet extends ConsumerStatefulWidget {
  const OutletSettingsSheet({
    super.key,
    this.embedded = false,
    this.onDirtyChanged,
  });

  final bool embedded;
  final ValueChanged<bool>? onDirtyChanged;

  static Future<void> show(BuildContext context) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OutletSettingsSheet(),
    );
  }

  @override
  ConsumerState<OutletSettingsSheet> createState() =>
      _OutletSettingsSheetState();
}

class _OutletSettingsSheetState extends ConsumerState<OutletSettingsSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _phoneController;
  late (String, String, String) _savedValues;
  bool _isSaving = false;
  bool _applyingTemplate = false;
  (String, String, String) get _values =>
      (_nameController.text, _addressController.text, _phoneController.text);

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _nameController = TextEditingController(text: settings.storeName);
    _addressController = TextEditingController(text: settings.storeAddress);
    _phoneController = TextEditingController(text: settings.storePhone);
    _savedValues = _values;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    bool saved;
    try {
      saved = await ref
          .read(settingsProvider.notifier)
          .updateStoreProfile(
            name: _nameController.text.trim(),
            address: _addressController.text.trim(),
            phone: _phoneController.text.trim(),
          );
    } catch (_) {
      saved = false;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (saved) {
      showOutletChangeNotice(
        context,
        ref,
        'profil toko',
        fallbackMessage: 'Informasi outlet berhasil disimpan!',
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        messenger: messenger,
      );
      if (widget.embedded) {
        _savedValues = _values;
        widget.onDirtyChanged?.call(false);
      } else {
        navigator.pop();
      }
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Gagal menyimpan ke server. Periksa koneksi lalu coba lagi.',
          ),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Toggle inventaris langsung ke Supabase. Bila gagal, switch kembali ke
  /// nilai lama (state tidak diubah) dan pengguna diberi tahu.
  Future<void> _toggleInventory(bool value) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final messenger = ScaffoldMessenger.of(context);

    bool saved;
    try {
      saved = await ref
          .read(settingsProvider.notifier)
          .updateInventoryEnabled(value);
    } catch (_) {
      saved = false;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (!saved) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Gagal ${value ? 'mengaktifkan' : 'menonaktifkan'} manajemen stok. '
            'Periksa koneksi lalu coba lagi.',
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      showOutletChangeNotice(context, ref, 'profil toko', messenger: messenger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embedded) ...[
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: Color(0xFFD97706),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Informasi Outlet',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Nama, alamat, dan kontak yang tertera pada struk',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          // Fields
          _buildField(
            label: 'Nama Outlet / Usaha',
            hint: 'Contoh: Etoong Coffee & Roastery',
            controller: _nameController,
            icon: Icons.store,
          ),
          const SizedBox(height: 16),

          _buildField(
            label: 'Alamat Outlet',
            hint: 'Jl. Merdeka No. 123, Jakarta Selatan',
            controller: _addressController,
            icon: Icons.location_on_outlined,
            maxLines: 2,
          ),
          const SizedBox(height: 16),

          _buildField(
            label: 'Nomor Telepon / WhatsApp',
            hint: '081234567890',
            controller: _phoneController,
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 24),

          // ── Fitur Inventaris (stores.inventory_enabled) ──
          if (widget.embedded) ...[
            const Divider(height: 1),
            const SizedBox(height: 16),
          ],
          _wrapSubSection(
            child: Row(
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manajemen Stok / Inventaris',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Jika nonaktif, penjualan tidak memotong stok '
                        '(cocok untuk F&B / jasa).',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: ref.watch(settingsProvider).inventoryEnabled,
                  activeThumbColor: const Color(0xFF1A2B48),
                  onChanged: _isSaving ? null : _toggleInventory,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (widget.embedded) ...[
            const Divider(height: 1),
            const SizedBox(height: 16),
          ],

          // Terapkan template kategori kelompok usaha (tanpa backfill otomatis).
          _buildTemplateTile(),
          const SizedBox(height: 24),

          // Save button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline, size: 20),
              label: Text(
                _isSaving ? 'Menyimpan...' : 'Simpan Informasi Outlet',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: const Color(0xFF1A2B48),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF94A3B8),
                disabledForegroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (widget.embedded) return form;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: form,
    );
  }

  Widget _wrapSubSection({required Widget child}) {
    if (widget.embedded) return child;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: child,
    );
  }

  Widget _buildTemplateTile() {
    final defaults = ref.watch(storeSetupDefaultsProvider).value;
    final catalog = ref.watch(businessTypesProvider).value;
    final groupCode = defaults?.businessGroup;
    final template = catalog?.templateForGroup(groupCode);
    final groupLabel = catalog?.groupLabel(groupCode) ?? 'usaha ini';
    final subtitle = template == null
        ? 'Daftar kategori kelompok belum termuat. Tutup lalu buka lagi '
              'pengaturan untuk mencoba ulang.'
        : 'Tambahkan ${template.productCategories.length} kategori produk dan '
              '${template.expenseCategories.length} kategori pengeluaran untuk '
              'kelompok $groupLabel. Kategori yang sudah ada tidak diubah.';
    return _wrapSubSection(
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_outlined,
            size: 20,
            color: Color(0xFF64748B),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Terapkan template kategori',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 48,
            child: TextButton(
              onPressed: template == null || _applyingTemplate
                  ? null
                  : () => _applyTemplate(template, groupLabel),
              child: _applyingTemplate
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Terapkan'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyTemplate(
    BusinessTemplate template,
    String groupLabel,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Terapkan template kategori'),
        content: Text(
          'Tambahkan hingga ${template.productCategories.length} kategori produk '
          'dan ${template.expenseCategories.length} kategori pengeluaran untuk '
          'kelompok $groupLabel. Kategori yang sudah ada tidak diubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _applyingTemplate = true);
    try {
      final result = await ref
          .read(businessTypesRepositoryProvider)
          .applyTemplate();
      if (!mounted) return;
      final addedProduct =
          (result['product_categories_added'] as num?)?.toInt() ?? 0;
      final addedExpense =
          (result['expense_categories_added'] as num?)?.toInt() ?? 0;
      final added = addedProduct + addedExpense;
      ref.invalidate(productCategoriesProvider);
      ref.invalidate(productCategoryUsageProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? 'Semua kategori template sudah ada.'
                : '$added kategori ditambahkan ke outlet ini',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Template belum dapat diterapkan. Periksa koneksi lalu coba lagi.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _applyingTemplate = false);
    }
  }

  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: _isSaving,
          onChanged: (_) =>
              widget.onDirtyChanged?.call(_values != _savedValues),
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            prefixIcon: Icon(icon, size: 20, color: const Color(0xFF64748B)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF1A2B48),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
