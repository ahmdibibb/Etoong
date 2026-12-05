import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/receipt_service.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/outlet_change_notice.dart';

/// Sheet untuk mengubah tampilan struk: ukuran kertas, pesan footer, dan jenis
/// struk.
class ReceiptDisplayEditSheets {
  /// Simpan pengaturan struk, lalu tutup sheet hanya bila server menerima.
  ///
  /// Dipakai tiga sheet di berkas ini supaya ketiganya tidak lagi menampilkan
  /// konfirmasi hijau sebelum penyimpanan selesai.
  static Future<void> _saveAndClose({
    required BuildContext sheetContext,
    required WidgetRef ref,
    required String? paperSize,
    String? receiptFooter,
    String? receiptType,
    required String successMessage,
  }) async {
    final navigator = Navigator.of(sheetContext);
    final messenger = ScaffoldMessenger.of(sheetContext);

    bool saved;
    try {
      saved = await ref
          .read(settingsProvider.notifier)
          .updateReceiptSettings(
            paperSize: paperSize,
            receiptFooter: receiptFooter,
            receiptType: receiptType,
          );
    } catch (_) {
      saved = false;
    }

    if (saved) {
      if (sheetContext.mounted) {
        showOutletChangeNotice(
          sheetContext,
          ref,
          'format struk',
          fallbackMessage: successMessage,
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          messenger: messenger,
        );
      }
      navigator.pop();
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

  /// 1. Modal Struk Pembayaran
  static void showPembayaranSettings(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsProvider);
    final footerController = TextEditingController(
      text: settings.receiptFooter,
    );
    String selectedPaper = settings.paperSize;

    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.receipt_long,
                          color: Color(0xFF16A34A),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Struk Pembayaran',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            Text(
                              'Bukti lunas transaksi untuk diserahkan ke pelanggan',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  const Text(
                    'Lebar Kertas Printer',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: buildChoiceChip(
                          title: '58 mm',
                          subtitle: 'Standar Bluetooth POS',
                          isSelected: selectedPaper == '58mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '58mm'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildChoiceChip(
                          title: '80 mm',
                          subtitle: 'Lebar Desktop POS',
                          isSelected: selectedPaper == '80mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '80mm'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  const Text(
                    'Pesan Kaki Struk (Footer)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: footerController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText:
                          'Contoh: Terima kasih atas kunjungan Anda!\nBarang dibeli tidak dapat ditukar.',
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
                          color: Color(0xFF16A34A),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Pratinjau button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final current = settings.copyWith(
                          paperSize: selectedPaper,
                          receiptFooter: footerController.text.trim(),
                        );
                        ReceiptService.showSampleReceiptDialog(
                          context,
                          current,
                          receiptType: 'Pembayaran',
                        );
                      },
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text(
                        'Lihat Pratinjau Struk Pembayaran',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF16A34A),
                        side: const BorderSide(color: Color(0xFF16A34A)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Simpan button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _saveAndClose(
                        sheetContext: sheetContext,
                        ref: ref,
                        paperSize: selectedPaper,
                        receiptFooter: footerController.text.trim(),
                        receiptType: 'Pembayaran',
                        successMessage:
                            'Pengaturan struk pembayaran berhasil disimpan.',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1A2B48),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Simpan Pengaturan',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 2. Modal Struk Tagihan (Bill)
  static void showTagihanSettings(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsProvider);
    String selectedPaper = settings.paperSize;

    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF9C3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.request_quote_outlined,
                          color: Color(0xFFCA8A04),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Struk Tagihan (Bill)',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            Text(
                              'Struk untuk menagih pembayaran sebelum transaksi diselesaikan',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEFCE8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFEF08A)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Color(0xFFCA8A04),
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Struk tagihan menampilkan rincian pesanan dan total yang harus dibayar tanpa catatan pembayaran/kembalian.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF854D0E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  const Text(
                    'Lebar Kertas Printer',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: buildChoiceChip(
                          title: '58 mm',
                          subtitle: 'Standar Bluetooth POS',
                          isSelected: selectedPaper == '58mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '58mm'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildChoiceChip(
                          title: '80 mm',
                          subtitle: 'Lebar Desktop POS',
                          isSelected: selectedPaper == '80mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '80mm'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Pratinjau button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final current = settings.copyWith(
                          paperSize: selectedPaper,
                        );
                        ReceiptService.showSampleReceiptDialog(
                          context,
                          current,
                          receiptType: 'Tagihan',
                        );
                      },
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text(
                        'Lihat Pratinjau Struk Tagihan',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFCA8A04),
                        side: const BorderSide(color: Color(0xFFCA8A04)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Simpan button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _saveAndClose(
                        sheetContext: sheetContext,
                        ref: ref,
                        paperSize: selectedPaper,
                        receiptType: 'Tagihan',
                        successMessage:
                            'Pengaturan struk tagihan berhasil disimpan.',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1A2B48),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Simpan Pengaturan',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 3. Modal Struk Dapur
  static void showDapurSettings(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsProvider);
    String selectedPaper = settings.paperSize;

    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE9FE),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.soup_kitchen_outlined,
                          color: Color(0xFF7C3AED),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Struk Dapur (Kitchen Ticket)',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            Text(
                              'Struk pesanan untuk chef/barista menyiapkan makanan',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.restaurant,
                          color: Color(0xFF7C3AED),
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Struk dapur berfokus pada jumlah item (qty), nama menu, dan catatan rasa (notes) tanpa menampilkan total harga.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF5B21B6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  const Text(
                    'Lebar Kertas Printer',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: buildChoiceChip(
                          title: '58 mm',
                          subtitle: 'Standar Bluetooth POS',
                          isSelected: selectedPaper == '58mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '58mm'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildChoiceChip(
                          title: '80 mm',
                          subtitle: 'Lebar Desktop POS',
                          isSelected: selectedPaper == '80mm',
                          onTap: () =>
                              setSheetState(() => selectedPaper = '80mm'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Pratinjau button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final current = settings.copyWith(
                          paperSize: selectedPaper,
                        );
                        ReceiptService.showSampleReceiptDialog(
                          context,
                          current,
                          receiptType: 'Dapur',
                        );
                      },
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text(
                        'Lihat Pratinjau Struk Dapur',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF7C3AED),
                        side: const BorderSide(color: Color(0xFF7C3AED)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Simpan button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _saveAndClose(
                        sheetContext: sheetContext,
                        ref: ref,
                        paperSize: selectedPaper,
                        successMessage:
                            'Pengaturan struk dapur berhasil disimpan.',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1A2B48),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Simpan Pengaturan',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static Widget buildChoiceChip({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surfaceMuted : AppColors.bg,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
                const Spacer(),
                if (isSelected)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                color: isSelected
                    ? const Color(0xFF334155)
                    : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
