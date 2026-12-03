import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/settings_provider.dart';
import '../../services/receipt_service.dart';
import '../../utils/outlet_change_notice.dart';
import 'sheets/receipt_display_edit_sheets.dart';

class ReceiptDisplaySettingsScreen extends ConsumerWidget {
  const ReceiptDisplaySettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  static const Color _bg = Color(0xFFF8FAFC);
  static const Color _surface = Colors.white;
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _navy = Color(0xFF0F172A);
  static const Color _textMuted = Color(0xFF64748B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    final page = Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: _navy,
          ),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Kembali',
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Tampilan Struk',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
            ),
            Text(
              'Kelola format dan pratinjau cetak struk kasir',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: _textMuted,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(color: _border, height: 1),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: embedded
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ─── 1. Paper Size Selector ───
              const Text(
                'Format Lebar Kertas Printer',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Sesuaikan ukuran kertas dengan printer thermal yang digunakan di kasir.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: _textMuted,
                ),
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: _buildPaperSizeOption(
                      title: '58 mm (Kompak)',
                      subtitle: 'Printer Bluetooth Portabel / Mobile POS',
                      isSelected: settings.paperSize == '58mm',
                      onTap: () async {
                        final saved = await ref
                            .read(settingsProvider.notifier)
                            .updateSettings(
                              settings.copyWith(paperSize: '58mm'),
                            );
                        if (saved && context.mounted) {
                          showOutletChangeNotice(context, ref, 'format struk');
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPaperSizeOption(
                      title: '80 mm (Lebar)',
                      subtitle: 'Printer Desktop Kasir / USB / LAN',
                      isSelected: settings.paperSize == '80mm',
                      onTap: () async {
                        final saved = await ref
                            .read(settingsProvider.notifier)
                            .updateSettings(
                              settings.copyWith(paperSize: '80mm'),
                            );
                        if (saved && context.mounted) {
                          showOutletChangeNotice(context, ref, 'format struk');
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ─── 2. Receipt Templates ───
              const Text(
                'Template Struk Kasir',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tersedia 3 jenis template untuk operasional transaksi, penagihan meja, dan dapur.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: _textMuted,
                ),
              ),
              const SizedBox(height: 12),

              // Template 1: Pembayaran (Lunas)
              _buildTemplateCard(
                icon: Icons.check_circle_outline_rounded,
                badgeLabel: 'Transaksi Selesai',
                badgeBg: const Color(0xFFF0FDF4),
                badgeBorder: const Color(0xFFBBF7D0),
                badgeText: const Color(0xFF16A34A),
                title: 'Struk Pembayaran (Lunas)',
                description:
                    'Bukti transaksi resmi yang diberikan ke pelanggan setelah pembayaran diselesaikan.',
                chips: const [
                  'Rincian Belanja',
                  'Diskon & Pajak',
                  'Metode Bayar',
                  'QR Loyalty',
                ],
                onPreview: () {
                  ReceiptService.showSampleReceiptDialog(
                    context,
                    settings,
                    receiptType: 'Pembayaran',
                  );
                },
                onEdit: () {
                  ReceiptDisplayEditSheets.showPembayaranSettings(context, ref);
                },
              ),
              const SizedBox(height: 12),

              // Template 2: Tagihan (Bill)
              _buildTemplateCard(
                icon: Icons.request_quote_outlined,
                badgeLabel: 'Meja / Pesanan',
                badgeBg: const Color(0xFFFFFBEB),
                badgeBorder: const Color(0xFFFDE68A),
                badgeText: const Color(0xFFD97706),
                title: 'Struk Tagihan (Bill)',
                description:
                    'Tagihan sementara untuk diserahkan ke pelanggan sebelum melakukan pembayaran di kasir.',
                chips: const [
                  'Nomor Meja',
                  'Daftar Pesanan',
                  'Total Tagihan',
                  'Info Transfer Bank',
                ],
                onPreview: () {
                  ReceiptService.showSampleReceiptDialog(
                    context,
                    settings,
                    receiptType: 'Tagihan',
                  );
                },
                onEdit: () {
                  ReceiptDisplayEditSheets.showTagihanSettings(context, ref);
                },
              ),
              const SizedBox(height: 12),

              // Template 3: Dapur (KOT)
              _buildTemplateCard(
                icon: Icons.soup_kitchen_outlined,
                badgeLabel: 'Dapur & Barista',
                badgeBg: const Color(0xFFF8FAFC),
                badgeBorder: const Color(0xFFCBD5E1),
                badgeText: _navy,
                title: 'Tiket Pesanan Dapur (KOT)',
                description:
                    'Tiket antrean produksi makanan & minuman untuk koki dan barista tanpa mencantumkan harga.',
                chips: const [
                  'Nomor Meja',
                  'Jumlah Porsi',
                  'Catatan Varian',
                  'Checklist Saji',
                ],
                onPreview: () {
                  ReceiptService.showSampleReceiptDialog(
                    context,
                    settings,
                    receiptType: 'Dapur',
                  );
                },
                onEdit: () {
                  ReceiptDisplayEditSheets.showDapurSettings(context, ref);
                },
              ),
              const SizedBox(height: 24),

              // ─── 3. Store Header Live Preview ───
              const Text(
                'Informasi Toko Pada Header Struk',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Data berikut dicetak otomatis pada bagian atas setiap lembar struk.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: _textMuted,
                ),
              ),
              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  children: [
                    _buildInfoRow(
                      label: 'Nama Toko',
                      value: settings.storeName.isNotEmpty
                          ? settings.storeName
                          : 'Etoong Coffee & Eatery',
                    ),
                    const Divider(color: _border, height: 16),
                    _buildInfoRow(
                      label: 'Alamat',
                      value: settings.storeAddress.isNotEmpty
                          ? settings.storeAddress
                          : 'Jl. Sudirman No. 42, Senayan, Jakarta Selatan',
                    ),
                    const Divider(color: _border, height: 16),
                    _buildInfoRow(
                      label: 'Telepon / Kontak',
                      value: settings.storePhone.isNotEmpty
                          ? settings.storePhone
                          : '(Belum diatur)',
                    ),
                    const Divider(color: _border, height: 16),
                    _buildInfoRow(
                      label: 'Pesan Footer Default',
                      value: settings.receiptFooter.isNotEmpty
                          ? settings.receiptFooter
                          : 'Terima kasih atas kunjungan Anda!',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: _textMuted,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Untuk mengubah nama, alamat, atau telepon toko, silakan buka menu Profil Toko di Pengaturan.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11.5,
                          color: _textMuted,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
    return embedded ? page.body! : page;
  }

  Widget _buildPaperSizeOption({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF8FAFC) : _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _navy : _border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 20,
                  color: isSelected ? _navy : _textMuted,
                ),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? _navy : const Color(0xFFCBD5E1),
                      width: isSelected ? 4.5 : 1.5,
                    ),
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: _navy,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: _textMuted,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTemplateCard({
    required IconData icon,
    required String badgeLabel,
    required Color badgeBg,
    required Color badgeBorder,
    required Color badgeText,
    required String title,
    required String description,
    required List<String> chips,
    required VoidCallback onPreview,
    required VoidCallback onEdit,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: _navy, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _navy,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: badgeBorder),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: badgeText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              color: _textMuted,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),

          // Feature chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chips.map((c) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _border),
                ),
                child: Text(
                  c,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: _textMuted,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),

          // Action buttons row
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: onPreview,
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text(
                    'Pratinjau Struk',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navy,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16, color: _navy),
                label: const Text(
                  'Atur Format',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _navy,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFF8FAFC),
                  side: const BorderSide(color: _border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({required String label, required String value}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _textMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _navy,
            ),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
