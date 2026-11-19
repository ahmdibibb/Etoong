import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../models/profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../features/employees/providers/team_providers.dart';
import '../../features/pin/widgets/pin_settings_sheets.dart';
import '../../utils/adaptive_modal.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/hamburger_button.dart';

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
              decoration: const BoxDecoration(
                color: Color(0xFFFEE2E2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFDC2626),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'Keluar Akun',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari sesi kasir perangkat ini?',
          style: TextStyle(
            fontSize: 13.5,
            color: Color(0xFF475569),
            height: 1.4,
          ),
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
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }

  void _showAccountDetailsSheet(BuildContext context, Profile? profile) {
    showAdaptiveSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Detail Akun',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildDetailRow('Nama Lengkap', profile?.fullName ?? '-'),
              const Divider(height: 16, color: Color(0xFFF1F5F9)),
              _buildDetailRow('Email', profile?.email ?? '-'),
              const Divider(height: 16, color: Color(0xFFF1F5F9)),
              _buildDetailRow(
                'ID Pengguna',
                profile?.id ?? '-',
                trailingAction: profile?.id != null
                    ? InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: profile!.id));
                          Navigator.of(sheetContext).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'ID Pengguna disalin ke papan klip',
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 16,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Widget? trailingAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ?trailingAction,
        ],
      ),
    );
  }

  String _getInitials(String name) {
    if (name.trim().isEmpty) return 'U';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final profileAsync = ref.watch(profileProvider);
    final isTablet = context.isTablet;
    final showEmailAccess = ref.watch(hasEmailMembersProvider);

    const bgColor = Color(0xFFF7F9FB);

    final orderMethods = [
      if (settings.dineInEnabled) 'Dine In',
      if (settings.takeAwayEnabled) 'Take Away',
      if (settings.deliveryEnabled) 'Delivery',
    ];
    final orderSubtitle = orderMethods.isNotEmpty
        ? '${orderMethods.join(", ")} aktif'
        : 'Atur metode pemesanan kasir';

    final paymentMethods = [
      if (settings.qrisEnabled) 'QRIS',
      if (settings.transferEnabled) 'Transfer',
    ];
    final paymentSubtitle = paymentMethods.isNotEmpty
        ? '${paymentMethods.join(", ")} aktif'
        : 'Atur opsi pembayaran non-tunai';

    final shippingMethods = [
      if (settings.selfPickupEnabled) 'Ambil Sendiri',
      if (settings.courierEnabled) 'Kurir',
    ];
    final shippingSubtitle = shippingMethods.isNotEmpty
        ? shippingMethods.join(", ")
        : 'Metode pengambilan & kurir';

    final outletSubtitle = settings.storeAddress.isNotEmpty
        ? settings.storeAddress
        : (settings.storePhone.isNotEmpty
              ? settings.storePhone
              : 'Atur info outlet dan kontak');

    final taxSubtitle = settings.taxEnabled
        ? '${settings.taxName} (${settings.taxInclusive ? "termasuk" : "tambahan"})'
        : 'Pajak penjualan nonaktif';

    final receiptSubtitle =
        'Kertas ${settings.paperSize}, ${settings.receiptType}';

    final printerSubtitle =
        settings.printerName != null && settings.printerName!.isNotEmpty
        ? settings.printerName!
        : 'Koneksi thermal Bluetooth';

    // ─── SECTION 1: Operasional Toko ───
    final canStoreSettings = canWidget(ref, Perm.storeSettings);
    final canStoreTax = canWidget(ref, Perm.storeTax);
    final canDeviceSettings = canWidget(ref, Perm.posSell);

    final operationalChildren = <Widget>[
      if (canStoreSettings) ...[
        SettingItemTile(
          icon: Icons.storefront_rounded,
          title: 'Profil Toko',
          subtitle: outletSubtitle,
          trailingBadge: settings.storeName.isNotEmpty
              ? _buildBadge(
                  text: settings.storeName,
                  textColor: const Color(0xFF0F172A),
                  bgColor: const Color(0xFFF1F5F9),
                )
              : null,
          onTap: () => OutletSettingsSheet.show(context),
        ),
        SettingItemTile(
          icon: Icons.restaurant_rounded,
          title: 'Metode Transaksi',
          subtitle: orderSubtitle,
          onTap: () => OrderMethodsSheet.show(context),
        ),
        SettingItemTile(
          icon: Icons.payments_rounded,
          title: 'Metode Pembayaran',
          subtitle: paymentSubtitle,
          onTap: () => PaymentMethodsSheet.show(context),
        ),
      ],
      if (canStoreTax)
        SettingItemTile(
          icon: Icons.receipt_long_rounded,
          title: 'Pajak & Biaya',
          subtitle: taxSubtitle,
          trailingBadge: _buildBadge(
            text: settings.taxEnabled
                ? '${settings.taxRate.toStringAsFixed(0)}%'
                : 'Nonaktif',
            textColor: settings.taxEnabled
                ? const Color(0xFF1D4ED8)
                : const Color(0xFF64748B),
            bgColor: settings.taxEnabled
                ? const Color(0xFFDBEAFE)
                : const Color(0xFFF1F5F9),
          ),
          onTap: () => context.push('/settings/tax'),
        ),
      if (canDeviceSettings)
        SettingItemTile(
          icon: Icons.description_outlined,
          title: 'Format Struk',
          subtitle: receiptSubtitle,
          onTap: () => context.push('/settings/receipt'),
        ),
      if (canStoreSettings)
        SettingItemTile(
          icon: Icons.local_shipping_outlined,
          title: 'Metode Pengiriman',
          subtitle: shippingSubtitle,
          showDivider: false,
          onTap: () => ShippingMethodsSheet.show(context),
        ),
    ];

    final sectionOperasionalToko = operationalChildren.isEmpty
        ? null
        : SettingGroupCard(
            title: 'OPERASIONAL TOKO',
            children: operationalChildren,
          );

    // ─── SECTION 2: Perangkat Kasir ───
    final canViewRegisters = canWidget(ref, Perm.shiftManage);
    final canManageRegisters = canStoreSettings;

    final deviceChildren = <Widget>[
      if (canViewRegisters)
        SettingItemTile(
          icon: Icons.point_of_sale_outlined,
          title: 'Register kasir',
          subtitle: canManageRegisters
              ? 'Tambah, ubah, aktifkan, atau nonaktifkan titik kasir cabang'
              : 'Pantau status register. Perubahan memerlukan izin pengaturan '
                    'toko',
          trailingBadge: _buildBadge(
            text: canManageRegisters ? 'Kelola' : 'Pantau',
            textColor: const Color(0xFF1D4ED8),
            bgColor: const Color(0xFFDBEAFE),
          ),
          onTap: () => context.push('/settings/registers'),
        ),
      if (canDeviceSettings)
        SettingItemTile(
          icon: Icons.print_outlined,
          title: 'Printer Thermal',
          subtitle: printerSubtitle,
          trailingBadge: _buildPrinterStatusBadge(settings.printerName),
          showDivider: false,
          onTap: () => PrinterSettingsSheet.show(context),
        ),
    ];

    final sectionPerangkat = deviceChildren.isEmpty
        ? null
        : SettingGroupCard(
            title: 'PERANGKAT & HARDWARE',
            children: deviceChildren,
          );

    // ─── SECTION 3: Tim & Karyawan ───
    final canManageTeam = canWidget(ref, Perm.staffManage);

    final sectionTim = !canManageTeam
        ? null
        : SettingGroupCard(
            title: 'TIM & HAK AKSES',
            children: [
              SettingItemTile(
                icon: Icons.people_outline_rounded,
                title: 'Karyawan',
                subtitle: 'Tambah karyawan tanpa email, atur peran dan cabang',
                trailingBadge: _buildBadge(
                  text: 'Baru',
                  textColor: const Color(0xFF047857),
                  bgColor: const Color(0xFFD1FAE5),
                ),
                onTap: () => context.push('/settings/karyawan'),
              ),
              if (showEmailAccess)
                SettingItemTile(
                  icon: Icons.mail_outline_rounded,
                  title: 'Akun Email',
                  subtitle: 'Tambah akun email yang sudah terdaftar (jalur lama)',
                  trailingBadge: _buildBadge(
                    text: 'Email',
                    textColor: const Color(0xFF1D4ED8),
                    bgColor: const Color(0xFFDBEAFE),
                  ),
                  onTap: () => context.push('/access'),
                ),
              if (canWidget(ref, Perm.storeSettings))
                SettingItemTile(
                  icon: Icons.devices_other_rounded,
                  title: 'Perangkat',
                  subtitle: 'Daftar perangkat kasir dan kunci otomatis',
                  onTap: () => context.push('/settings/perangkat'),
                ),
              SettingItemTile(
                icon: Icons.badge_outlined,
                title: 'Presensi Karyawan',
                subtitle: 'Pencatatan absensi & shift (Dalam Pemeliharaan)',
                trailingBadge: _buildBadge(
                  text: 'Terkunci',
                  textColor: const Color(0xFF64748B),
                  bgColor: const Color(0xFFF1F5F9),
                ),
                showDivider: false,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Modul Presensi Karyawan sedang dalam pemeliharaan '
                        'berkala.',
                      ),
                    ),
                  );
                },
              ),
            ],
          );

    // ─── SECTION 4: Akun & Sesi ───
    final sectionAkun = SettingGroupCard(
      title: 'AKUN & SESI KASIR',
      children: [
        profileAsync.when(
          data: (profile) => SettingItemTile(
            icon: Icons.person_outline_rounded,
            customLeading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                _getInitials(profile?.fullName ?? ''),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            title: profile?.fullName ?? 'Pengguna Kasir',
            subtitle: profile?.email ?? 'Akun kasir aktif',
            trailingBadge: _buildBadge(
              text: 'Aktif',
              textColor: const Color(0xFF15803D),
              bgColor: const Color(0xFFDCFCE7),
            ),
            onTap: () => _showAccountDetailsSheet(context, profile),
          ),
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (_, _) => SettingItemTile(
            icon: Icons.person_outline_rounded,
            title: 'Profil Pengguna',
            subtitle: 'Ketuk untuk melihat detail akun',
            onTap: () => _showAccountDetailsSheet(context, null),
          ),
        ),
        SettingItemTile(
          icon: Icons.lock_outline_rounded,
          title: 'Ganti PIN',
          subtitle: 'Ganti PIN 6 digit akun ini',
          onTap: () => showChangePinSheet(context),
        ),
        SettingItemTile(
          icon: Icons.help_outline_rounded,
          title: 'Lupa PIN',
          subtitle: 'Pulihkan PIN dengan kata sandi akun',
          onTap: () => showForgotPinSheet(context),
        ),
        SettingItemTile(
          icon: Icons.logout_rounded,
          iconColor: const Color(0xFFDC2626),
          iconBgColor: const Color(0xFFFEE2E2),
          title: 'Keluar Akun',
          subtitle: 'Akhiri sesi kasir pada perangkat ini',
          showDivider: false,
          onTap: _confirmLogout,
        ),
      ],
    );

    return Scaffold(
      backgroundColor: bgColor,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isTablet
                    ? AppTheme.kMaxSettingsWidth
                    : double.infinity,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isTablet ? 32 : 20,
                  vertical: isTablet ? 24 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top App Bar / Title
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const AppHamburgerButton(),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Pengaturan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: isTablet ? 26 : 24,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: isTablet ? 24 : 20),

                    // Content Layout: Adaptive 2-Columns on Wide Tablet, 1 Column on Mobile / Narrow Tablet
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final leftSections = [sectionOperasionalToko];
                        final rightSections = [
                          sectionPerangkat,
                          sectionTim,
                          sectionAkun,
                        ];
                        final canUseTwoColumns =
                            isTablet &&
                            constraints.maxWidth >= 720 &&
                            leftSections.any((section) => section != null);

                        if (canUseTwoColumns) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Left Column: Operasional Toko
                              Expanded(
                                flex: 11,
                                child: _stackSections(leftSections),
                              ),
                              const SizedBox(width: 24),
                              // Right Column: Hardware, Tim, Akun
                              Expanded(
                                flex: 10,
                                child: _stackSections(rightSections),
                              ),
                            ],
                          );
                        }

                        return _stackSections([
                          ...leftSections,
                          ...rightSections,
                        ]);
                      },
                    ),

                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stackSections(List<Widget?> sections) {
    final visible = sections.whereType<Widget>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          visible[i],
        ],
      ],
    );
  }

  Widget _buildBadge({
    required String text,
    required Color textColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
          letterSpacing: -0.1,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildPrinterStatusBadge(String? printerName) {
    final hasConfiguration = printerName != null && printerName.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: hasConfiguration
            ? const Color(0xFFDBEAFE)
            : const Color(0xFFF1F5F9),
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
              color: hasConfiguration
                  ? const Color(0xFF3B82F6)
                  : const Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(width: 5),
          // Flexible: label status tidak boleh melebarkan badge melewati
          // batas tile pada text scale 2.0.
          Flexible(
            child: Text(
              hasConfiguration ? 'Tersimpan' : 'Belum Diatur',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: hasConfiguration
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
