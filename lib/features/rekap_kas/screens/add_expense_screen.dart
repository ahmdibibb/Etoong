import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../providers/report_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../config/permissions.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_range.dart';
import '../../../utils/idempotency.dart';
import '../../cash_shift/providers/cash_shift_providers.dart';
import '../models/expense_category.dart';
import '../providers/rekap_kas_providers.dart';
import '../repositories/rekap_kas_repository.dart';

class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({super.key});

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _fundSourceNoteController = TextEditingController();
  final _amountFocusNode = FocusNode();

  ExpenseCategory? _selectedCategory;
  bool _isSubmitting = false;

  /// `drawer` = uang laci, `non_drawer` = di luar laci (transfer/tunai lain).
  String _fundSource = 'non_drawer';
  bool _fundSourceTouched = false;

  /// Dibuat sekali per isian form; diperbarui bila isian berubah supaya retry
  /// dengan nominal/kategori berbeda tidak ditolak server sebagai konflik.
  String _idempotencyKey = Idempotency.newKey('expense');

  @override
  void initState() {
    super.initState();
    // Auto-focus amount field after build
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _amountFocusNode.requestFocus();
      if (!mounted || _fundSourceTouched) return;
      // Tunggu data shift selesai dimuat; post-frame pertama masih loading.
      try {
        final shift = await ref.read(activeShiftProvider.future);
        if (!mounted || _fundSourceTouched) return;
        if (shift != null && shift.isOpen) {
          setState(() => _fundSource = 'drawer');
        }
      } catch (_) {
        // Tanpa data shift, default di luar laci tetap aman.
      }
    });
  }

  void _renewIdempotencyKey() {
    _idempotencyKey = Idempotency.newKey('expense');
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _fundSourceNoteController.dispose();
    _amountFocusNode.dispose();
    super.dispose();
  }

  int get _currentAmount {
    final text = _amountController.text.replaceAll('.', '').replaceAll(',', '');
    return int.tryParse(text) ?? 0;
  }

  bool get _canSubmit =>
      _selectedCategory != null && _currentAmount > 0 && !_isSubmitting;

  void _addPresetAmount(int preset) {
    final newAmount = _currentAmount + preset;
    final formatted = NumberFormat('#,###', 'id_ID').format(newAmount);
    _amountController.text = formatted;
    _amountController.selection = TextSelection.collapsed(offset: formatted.length);
    _renewIdempotencyKey();
    setState(() {});
  }

  void _resetAmount() {
    _amountController.clear();
    _renewIdempotencyKey();
    setState(() {});
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;

    setState(() => _isSubmitting = true);

    try {
      final normalizedToday = DateRange.startOfDay(DateRange.nowJakarta());

      final repository = ref.read(rekapKasRepositoryProvider);
      await repository.addExpense(
        categoryId: _selectedCategory!.id,
        amount: _currentAmount,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        fundSource: _fundSource,
        fundSourceNote: _fundSourceNoteController.text.trim().isNotEmpty
            ? _fundSourceNoteController.text.trim()
            : null,
        idempotencyKey: _idempotencyKey,
      );
      ref.invalidate(dailySummaryProvider(normalizedToday));
      ref.invalidate(reportDataProvider);
      ref.invalidate(activeShiftProvider);
      ref.invalidate(shiftSummaryProvider);
      ref.invalidate(shiftHistoryProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pengeluaran ${formatCurrency(_currentAmount)} berhasil dicatat',
                    style: GoogleFonts.inter(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() => _isSubmitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(RekapKasRepository.serverMessage(e)),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(expenseCategoriesProvider);
    final activeShiftAsync = ref.watch(activeShiftProvider);
    final currentUserId = ref.watch(currentUserIdProvider);
    final canManageShift = ref.watch(canProvider(Perm.shiftManage));
    final activeShift = activeShiftAsync.asData?.value;
    final hasOwnOpenShift =
        activeShift?.isOpen == true &&
        activeShift?.openedBy != null &&
        activeShift?.openedBy == currentUserId;
    final blocked =
        !activeShiftAsync.isLoading && !canManageShift && !hasOwnOpenShift;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            _buildTopBar(),

            // ─── Form Body ───
            Expanded(
              child: blocked
                  ? _buildShiftRequired()
                  : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Card 1: Input Nominal & Preset Chips ──
                    _buildAmountCard(),

                    const SizedBox(height: 18),

                    // ── Card 2: Sumber Dana ──
                    _buildFundSourceCard(),

                    const SizedBox(height: 18),

                    _buildFundSourceNoteCard(),

                    const SizedBox(height: 18),

                    // ── Card 3: Kategori Biaya ──
                    _buildCategorySection(categoriesAsync),

                    const SizedBox(height: 18),

                    // ── Card 4: Catatan / Keterangan ──
                    _buildDescriptionCard(),

                    const SizedBox(height: 24),

                    // ── Submit Button ──
                    _buildSubmitButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShiftRequired() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 480),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.point_of_sale_outlined,
                size: 36,
                color: Color(0xFF0F172A),
              ),
              const SizedBox(height: 12),
              Text(
                'Buka kasir dulu sebelum mencatat pengeluaran',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Setiap pengeluaran harus dicatat ke shift yang sedang terbuka.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.go('/cash-shift'),
                icon: const Icon(Icons.lock_open_rounded, size: 18),
                label: const Text('Buka Kasir'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Top Bar ───
  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            tooltip: 'Kembali',
            color: const Color(0xFF0F172A),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(8),
              minimumSize: const Size(38, 38),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Catat Pengeluaran',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Mengurangi saldo kas operasional toko',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => context.push('/rekap-kas/kategori'),
            icon: const Icon(Icons.tune_rounded, size: 20),
            tooltip: 'Kelola Kategori',
            color: const Color(0xFF334155),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(8),
              minimumSize: const Size(38, 38),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Amount Input Card with Presets ───
  Widget _buildAmountCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'NOMINAL PENGELUARAN *',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (_currentAmount > 0)
                InkWell(
                  onTap: _resetAmount,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      'Hapus',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFEF4444),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Rp',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _amountController,
                  focusNode: _amountFocusNode,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    _ThousandsSeparatorFormatter(),
                  ],
                  cursorColor: const Color(0xFF0F172A),
                  style: GoogleFonts.inter(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.5,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFFCBD5E1),
                    ),
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                  ),
                  onChanged: (_) {
                    _renewIdempotencyKey();
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          // Presets
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildPresetChip('+5 rb', 5000),
                const SizedBox(width: 6),
                _buildPresetChip('+10 rb', 10000),
                const SizedBox(width: 6),
                _buildPresetChip('+20 rb', 20000),
                const SizedBox(width: 6),
                _buildPresetChip('+50 rb', 50000),
                const SizedBox(width: 6),
                _buildPresetChip('+100 rb', 100000),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(String label, int amount) {
    return InkWell(
      onTap: () => _addPresetAmount(amount),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  // ─── Fund Source Section ───
  Widget _buildFundSourceCard() {
    final activeShiftAsync = ref.watch(activeShiftProvider);
    final hasOpenShift = activeShiftAsync.asData?.value?.isOpen ?? false;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SUMBER DANA *',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),
          _fundSourceOption(
            value: 'drawer',
            icon: Icons.point_of_sale_rounded,
            title: 'Uang laci',
            subtitle: hasOpenShift
                ? 'Mengurangi kas laci shift yang sedang terbuka'
                : 'Butuh shift terbuka; server menolak bila belum ada',
          ),
          const SizedBox(height: 8),
          _fundSourceOption(
            value: 'non_drawer',
            icon: Icons.account_balance_wallet_outlined,
            title: 'Di luar laci',
            subtitle: 'Transfer atau uang pemilik; kas laci tidak berubah',
          ),
        ],
      ),
    );
  }

  Widget _buildFundSourceNoteCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'KETERANGAN SUMBER DANA (OPSIONAL)',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _fundSourceNoteController,
            maxLength: 100,
            onChanged: (_) => _renewIdempotencyKey(),
            decoration: const InputDecoration(
              hintText: 'uang pemilik, transfer BCA',
              counterText: '',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fundSourceOption({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _fundSource == value;
    return InkWell(
      onTap: () => setState(() {
        _fundSource = value;
        _fundSourceTouched = true;
        _renewIdempotencyKey();
      }),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF1F5F9) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF334155)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: Color(0xFF0F172A),
              ),
          ],
        ),
      ),
    );
  }

  // ─── Category Selection Section ───
  Widget _buildCategorySection(AsyncValue<List<ExpenseCategory>> categoriesAsync) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'PILIH KATEGORI *',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF64748B),
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: InkWell(
                  onTap: () => context.push('/rekap-kas/kategori'),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      '+ Tambah Kategori',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        categoriesAsync.when(
          data: (categories) => _buildCategoryGrid(categories),
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: Color(0xFF0F172A)),
            ),
          ),
          error: (err, _) => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              userMessage(err),
              style: GoogleFonts.inter(color: const Color(0xFFEF4444), fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryGrid(List<ExpenseCategory> categories) {
    if (categories.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.category_outlined, size: 36, color: Color(0xFF94A3B8)),
            const SizedBox(height: 10),
            Text(
              'Belum Ada Kategori Biaya',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Buat kategori (misal: Bahan Baku, Operasional, Transport) untuk mulai mencatat.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () => context.push('/rekap-kas/kategori'),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(
                'Buat Kategori Pertama',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 12.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double itemWidth = (constraints.maxWidth - 10) / 2;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: categories.map((cat) {
            final isSelected = _selectedCategory?.id == cat.id;
            return InkWell(
              onTap: () {
                _renewIdempotencyKey();
                setState(() => _selectedCategory = cat);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: itemWidth,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFF1F5F9) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFE2E8F0),
                    width: isSelected ? 1.8 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        cat.icon ?? '📦',
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        cat.name,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isSelected)
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: Color(0xFF0F172A),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ─── Description / Notes Card ───
  Widget _buildDescriptionCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CATATAN / KETERANGAN (OPSIONAL)',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descriptionController,
            maxLines: 2,
            maxLength: 100,
            onChanged: (_) => _renewIdempotencyKey(),
            style: GoogleFonts.inter(
              fontSize: 13.5,
              color: const Color(0xFF0F172A),
            ),
            decoration: InputDecoration(
              hintText: 'misal: Beli es batu kristal, gas 3kg, atau plastik kresek',
              hintStyle: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF94A3B8),
              ),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFF0F172A), width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              counterText: '',
            ),
          ),
        ],
      ),
    );
  }

  // ─── Submit Action Button ───
  Widget _buildSubmitButton() {
    String buttonLabel = 'Simpan Pengeluaran';
    if (_selectedCategory == null) {
      buttonLabel = 'Pilih kategori biaya terlebih dahulu';
    } else if (_currentAmount <= 0) {
      buttonLabel = 'Masukkan nominal pengeluaran';
    }

    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: _canSubmit ? _submit : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFE2E8F0),
          disabledForegroundColor: const Color(0xFF94A3B8),
          elevation: _canSubmit ? 2 : 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: _isSubmitting
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_canSubmit) ...[
                      const Icon(Icons.check_rounded, size: 18),
                      const SizedBox(width: 8),
                    ],
                    Text(buttonLabel),
                  ],
                ),
              ),
      ),
    );
  }
}

// ─── Thousands Separator Formatter ───
class _ThousandsSeparatorFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final digits = newValue.text.replaceAll('.', '');
    final number = int.tryParse(digits);
    if (number == null) return oldValue;
    final formatted = NumberFormat('#,###', 'id_ID').format(number);
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
