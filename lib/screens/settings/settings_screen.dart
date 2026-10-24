import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../widgets/hamburger_button.dart';
import '../../widgets/app_drawer.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';

import 'widgets/setting_group_card.dart';
import 'widgets/setting_item_tile.dart';

import 'sheets/outlet_settings_sheet.dart';
import 'sheets/order_methods_sheet.dart';
import 'sheets/payment_methods_sheet.dart';
import 'sheets/shipping_methods_sheet.dart';
import 'sheets/printer_settings_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFEF4444),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Keluar Akun',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari akun Kopras?',
          style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(
              'Batal',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ref.read(authNotifierProvider.notifier).signOut();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final profileAsync = ref.watch(profileProvider);

    // Clean background color matching tablet screenshot
    const bgColor = Color(0xFFF6F8FB);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top App Bar / Title
              Row(
                children: [
                  const AppHamburgerButton(),
                  const SizedBox(width: 12),
                  Text(
                    'Settings',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ─── SECTION 1: Pengaturan Usaha ───
              SettingGroupCard(
                title: 'Pengaturan Usaha',
                children: [
                  // 1. Outlet
                  SettingItemTile(
                    icon: Icons.storefront_rounded,
                    iconColor: const Color(0xFFD97706),
                    iconBgColor: const Color(0xFFFEF3C7),
                    title: 'Outlet',
                    subtitle: 'Atur informasi outlet usahamu.',
                    trailingBadge: settings.storeName.isNotEmpty
                        ? _buildBadge(
                            text: settings.storeName,
                            textColor: const Color(0xFFB45309),
                            bgColor: const Color(0xFFFEF3C7),
                          )
                        : null,
                    onTap: () => OutletSettingsSheet.show(context),
                  ),

                  // 2. Pegawai
                  SettingItemTile(
                    icon: Icons.group_outlined,
                    iconColor: const Color(0xFF2563EB),
                    iconBgColor: const Color(0xFFDBEAFE),
                    title: 'Pegawai',
                    subtitle: 'Pengaturan seputar pegawaimu.',
                    trailingBadge: _buildBadge(
                      text: 'Kelola',
                      textColor: const Color(0xFF1D4ED8),
                      bgColor: const Color(0xFFDBEAFE),
                    ),
                    onTap: () => context.push('/absensi/karyawan'),
                  ),

                  // 3. Metode Pemesanan
                  SettingItemTile(
                    icon: Icons.shopping_cart_outlined,
                    iconColor: const Color(0xFFEA580C),
                    iconBgColor: const Color(0xFFFFEDD5),
                    title: 'Metode Pemesanan',
                    subtitle: 'Atur metode dan jam pemesanan.',
                    onTap: () => OrderMethodsSheet.show(context),
                  ),

                  // 4. Metode Pembayaran
                  SettingItemTile(
                    icon: Icons.credit_card_rounded,
                    iconColor: const Color(0xFFCA8A04),
                    iconBgColor: const Color(0xFFFEF9C3),
                    title: 'Metode Pembayaran',
                    subtitle: 'Bisa atur cara pencairan QRIS juga.',
                    onTap: () => PaymentMethodsSheet.show(context),
                  ),

                  // 5. Biaya Tambahan
                  SettingItemTile(
                    icon: Icons.sell_outlined,
                    iconColor: const Color(0xFFE11D48),
                    iconBgColor: const Color(0xFFFEE2E2),
                    title: 'Biaya Tambahan',
                    subtitle: 'Atur pajak dan biaya lainnya.',
                    trailingBadge: _buildBadge(
                      text: settings.taxEnabled
                          ? '${settings.taxName} ${settings.taxRate.toStringAsFixed(0)}%'
                          : 'Nonaktif',
                      textColor: settings.taxEnabled
                          ? const Color(0xFFBE123C)
                          : const Color(0xFF64748B),
                      bgColor: settings.taxEnabled
                          ? const Color(0xFFFEE2E2)
                          : const Color(0xFFF1F5F9),
                    ),
                    onTap: () => context.push('/settings/tax'),
                  ),

                  // 6. Tampilan Struk
                  SettingItemTile(
                    icon: Icons.receipt_long_rounded,
                    iconColor: const Color(0xFF7C3AED),
                    iconBgColor: const Color(0xFFEDE9FE),
                    title: 'Tampilan Struk',
                    subtitle: 'Atur tampilan struk usahamu.',
                    trailingBadge: _buildBadge(
                      text: settings.paperSize,
                      textColor: const Color(0xFF6D28D9),
                      bgColor: const Color(0xFFEDE9FE),
                    ),
                    onTap: () => context.push('/settings/receipt'),
                  ),

                  // 7. Metode Pengiriman
                  SettingItemTile(
                    icon: Icons.local_shipping_outlined,
                    iconColor: const Color(0xFF0284C7),
                    iconBgColor: const Color(0xFFE0F2FE),
                    title: 'Metode Pengiriman',
                    subtitle: 'Atur metode pengiriman usahamu.',
                    showDivider: false,
                    onTap: () => ShippingMethodsSheet.show(context),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ─── SECTION 2: Perangkat ───
              SettingGroupCard(
                title: 'Perangkat',
                children: [
                  SettingItemTile(
                    icon: Icons.print_outlined,
                    iconColor: const Color(0xFF9333EA),
                    iconBgColor: const Color(0xFFF3E8FF),
                    title: 'Printer',
                    subtitle: settings.printerName != null
                        ? 'Terhubung: ${settings.printerName}'
                        : 'Atur koneksi printer thermal Bluetooth.',
                    trailingBadge: _buildPrinterStatusBadge(settings.printerName),
                    showDivider: false,
                    onTap: () => PrinterSettingsSheet.show(context),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // ─── SECTION 3: Akun & Keamanan ───
              SettingGroupCard(
                title: 'Akun & Sesi',
                children: [
                  // Profile info tile
                  profileAsync.when(
                    data: (profile) => SettingItemTile(
                      icon: Icons.person_outline_rounded,
                      iconColor: const Color(0xFF0284C7),
                      iconBgColor: const Color(0xFFE0F2FE),
                      title: profile?.fullName ?? 'Pengguna',
                      subtitle: profile?.email ?? 'Akun Kasir',
                      trailingBadge: _buildBadge(
                        text: 'PENGGUNA',
                        textColor: const Color(0xFF0369A1),
                        bgColor: const Color(0xFFE0F2FE),
                      ),
                      onTap: () {
                        // Info feedback
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Login sebagai ${profile?.fullName ?? "Pengguna"}',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    error: (_, _) => SettingItemTile(
                      icon: Icons.person_outline_rounded,
                      iconColor: const Color(0xFF0284C7),
                      iconBgColor: const Color(0xFFE0F2FE),
                      title: 'Profil Pengguna',
                      subtitle: 'Ketuk untuk melihat detail',
                      onTap: () {},
                    ),
                  ),

                  // Logout tile
                  SettingItemTile(
                    icon: Icons.logout_rounded,
                    iconColor: const Color(0xFFEF4444),
                    iconBgColor: const Color(0xFFFEF2F2),
                    title: 'Keluar dari Akun',
                    subtitle: 'Keluar dari sesi kasir pada perangkat ini',
                    showDivider: false,
                    onTap: _confirmLogout,
                  ),
                ],
              ),

              const SizedBox(height: 36),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBadge({
    required String text,
    required Color textColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: textColor,
          letterSpacing: -0.2,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildPrinterStatusBadge(String? printerName) {
    final isConnected = printerName != null && printerName.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isConnected ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isConnected ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            isConnected ? 'Tersimpan' : 'Belum Ada',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isConnected ? const Color(0xFF15803D) : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}
