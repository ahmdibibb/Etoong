import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/app_access.dart';
import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../models/branch.dart';
import '../../models/profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/branch_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/workspace_provider.dart';
import '../../features/employees/providers/team_providers.dart';
import '../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../features/devices/providers/device_providers.dart';
import '../../features/devices/widgets/device_input_dialog.dart';
import '../../features/pin/widgets/pin_settings_sheets.dart';
import '../../providers/connectivity_provider.dart';
import '../../utils/adaptive_modal.dart';
import '../../utils/responsive.dart';
import '../../widgets/hamburger_button.dart';

import 'widgets/setting_group_card.dart';
import 'widgets/setting_item_tile.dart';

import 'sheets/bank_account_sheet.dart';
import 'sheets/outlet_settings_sheet.dart';
import 'sheets/printer_settings_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _leaving = false;

  Future<void> _leaveBusiness() async {
    final tokenState = ref.read(deviceTokenProvider);
    if (_leaving ||
        !tokenState.hasValue ||
        tokenState.isLoading ||
        ref.read(currentRoleProvider) != StoreRole.owner) {
      return;
    }
    final token = tokenState.value;
    final user = ref.read(currentUserIdProvider);
    bool sameSession() =>
        mounted &&
        ref.read(currentUserIdProvider) == user &&
        ref.read(currentRoleProvider) == StoreRole.owner &&
        ref.read(deviceTokenProvider).asData?.value == token;
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.maybeOf(context);
    setState(() => _leaving = true);
    try {
      if (!await confirmCashierExit(
            context,
            ref,
            confirmWhenClosed: token == null,
          ) ||
          !mounted ||
          !sameSession()) {
        return;
      }
      if (token != null) {
        if (ref.read(isOfflineProvider)) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Sambungkan internet untuk melepaskan perangkat.'),
            ),
          );
          return;
        }
        final password = await askDeviceInput(
          context,
          title: 'Keluar dari akun usaha',
          description: 'Perangkat perlu dihubungkan ulang untuk dipakai lagi.',
          action: 'Keluar',
          password: true,
        );
        if (password == null || !sameSession()) return;
        final storage = ref.read(deviceStorageProvider);
        final service = ref.read(deviceServiceProvider);
        final id = await storage.readDeviceId();
        if (!mounted || !sameSession()) return;
        if (!await confirmCashierExit(context, ref, confirmWhenClosed: false) ||
            !sameSession()) {
          return;
        }
        final bool? sessionsDeleted;
        if (id == null) {
          await service.verifyCurrentPassword(password);
          sessionsDeleted = null;
        } else {
          sessionsDeleted = await service.revokeDevice(id, password: password);
        }
        await storage.clearToken();
        container.invalidate(deviceTokenProvider);
        if (sessionsDeleted != true && messenger.mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                sessionsDeleted == null
                    ? 'Perangkat dilepas di sini. Cabut juga perangkat ini dari daftar.'
                    : 'Perangkat dilepas. Sebagian sesi mungkin belum terhapus.',
              ),
            ),
          );
        }
      }
      await container.read(authNotifierProvider.notifier).signOut();
      if (router != null &&
          await container.read(appAccessProvider.future) ==
              AppAccessState.anonymous) {
        router.go('/onboarding');
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Tidak dapat keluar. Periksa kata sandi dan koneksi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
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

  /// Nomor rekening ditampilkan bertopeng supaya layar pengaturan tidak
  /// memajang nomor penuh.
  String _maskAccount(String account) {
    final digits = account.replaceAll(RegExp(r'\s+'), '');
    if (digits.isEmpty) return '';
    if (digits.length <= 4) return digits;
    return '••••${digits.substring(digits.length - 4)}';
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
    final branchesAsync = ref.watch(branchesProvider);
    final isTablet = context.isTablet;
    final showEmailAccess = ref.watch(hasEmailMembersProvider);
    final role = ref.watch(currentRoleProvider);
    final isOwner = role == StoreRole.owner;
    final token = isOwner ? ref.watch(deviceTokenProvider) : null;
    final cashierMode = ref.watch(cashierModeProvider);
    final workspace = resolveEffectiveWorkspace(
      role: role,
      cashierMode: cashierMode,
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    final inPusat = isOwner && workspace == OwnerWorkspace.pusat;
    final offline = ref.watch(isOfflineProvider);
    final branches = branchesAsync.asData?.value ?? const <Branch>[];
    final currentBranch =
        branches.where((b) => b.isCurrent).firstOrNull ?? branches.firstOrNull;
    final organizationId = currentBranch?.organizationId;
    final organizationName = currentBranch?.organizationName.trim() ?? '';
    final outletName = ref.watch(activeBranchNameProvider).trim();

    const bgColor = Color(0xFFF7F9FB);

    final outletSubtitle = settings.storeAddress.isNotEmpty
        ? settings.storeAddress
        : (settings.storePhone.isNotEmpty
              ? settings.storePhone
              : 'Atur info outlet dan kontak');

    final taxSubtitle = settings.taxEnabled
        ? '${settings.taxName} ${settings.taxRate.toStringAsFixed(0)}%'
        : 'Pajak penjualan nonaktif';

    final bankSubtitle =
        settings.bankName.isEmpty && settings.bankAccount.isEmpty
        ? 'Atur rekening yang tercetak di struk'
        : [
            settings.bankName,
            _maskAccount(settings.bankAccount),
          ].where((part) => part.isNotEmpty).join(' ');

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
      if (!inPusat && canStoreSettings) ...[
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
          icon: Icons.account_balance_rounded,
          title: 'Rekening Transfer',
          subtitle: bankSubtitle,
          onTap: () => BankAccountSheet.show(context),
        ),
      ],
      if (!inPusat && canStoreTax)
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
      if (!inPusat && canDeviceSettings)
        SettingItemTile(
          icon: Icons.description_outlined,
          title: 'Format Struk',
          subtitle: receiptSubtitle,
          showDivider: false,
          onTap: () => context.push('/settings/receipt'),
        ),
    ];

    String sectionTitle(String base) =>
        !inPusat && outletName.isNotEmpty ? '$base · $outletName' : base;

    final sectionProfilUsaha = inPusat
        ? SettingGroupCard(
            title: 'PROFIL USAHA',
            subtitle: 'Atur identitas usaha yang berlaku untuk semua outlet.',
            children: [
              SettingItemTile(
                icon: Icons.business_rounded,
                title: 'Nama usaha',
                subtitle: organizationName.isNotEmpty
                    ? organizationName
                    : (branchesAsync.isLoading
                          ? 'Memuat nama usaha...'
                          : 'Atur nama usaha Anda'),
                showDivider: false,
                onTap: () {
                  if (offline) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Sambungkan internet untuk mengubah nama usaha.',
                        ),
                      ),
                    );
                    return;
                  }
                  if (organizationId == null || organizationId.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Profil usaha belum tersedia.'),
                      ),
                    );
                    return;
                  }
                  _editOrganizationProfile(
                    context,
                    organizationId: organizationId,
                    currentName: organizationName,
                  );
                },
              ),
            ],
          )
        : null;

    final sectionOperasionalToko = operationalChildren.isEmpty
        ? null
        : SettingGroupCard(
            title: sectionTitle('OPERASIONAL TOKO'),
            subtitle:
                'Atur profil outlet, rekening transfer, pajak, dan format struk.',
            children: operationalChildren,
          );

    // ─── SECTION 2: Perangkat Kasir ───
    final canViewRegisters = canWidget(ref, Perm.shiftManage);
    final canManageRegisters = canStoreSettings;
    final canThisDevice = canDeviceSettings || canViewRegisters;

    final deviceChildren = <Widget>[
      if (!inPusat && canViewRegisters)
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
      if (!inPusat && canThisDevice)
        SettingItemTile(
          icon: Icons.tablet_android_outlined,
          title: 'Perangkat ini',
          subtitle: 'Pilih laci perangkat ini dan kunci otomatis',
          showDivider: canDeviceSettings,
          onTap: () => context.push('/settings/this-device'),
        ),
      if (!inPusat && canDeviceSettings)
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
            title: sectionTitle('PERANGKAT KASIR'),
            subtitle:
                'Atur register kasir, laci perangkat ini, dan printer thermal.',
            children: deviceChildren,
          );

    // ─── SECTION 3: Tim & Karyawan ───
    final canManageTeam = canWidget(ref, Perm.staffManage);
    final timChildren = <Widget>[
      if (canManageTeam && (inPusat || !isOwner))
        SettingItemTile(
          icon: Icons.people_outline_rounded,
          title: 'Karyawan',
          subtitle: 'Tambah karyawan tanpa email, atur peran dan cabang',
          showDivider: (showEmailAccess && (inPusat || !isOwner)) ||
              (!inPusat && canManageTeam),
          onTap: () => context.push('/settings/karyawan'),
        ),
      if (canManageTeam && showEmailAccess && (inPusat || !isOwner))
        SettingItemTile(
          icon: Icons.mail_outline_rounded,
          title: 'Akun Email',
          subtitle: 'Tambah akun email yang sudah terdaftar (jalur lama)',
          trailingBadge: _buildBadge(
            text: 'Email',
            textColor: const Color(0xFF1D4ED8),
            bgColor: const Color(0xFFDBEAFE),
          ),
          showDivider: !inPusat && canManageTeam,
          onTap: () => context.push('/access'),
        ),
      if (!inPusat && canManageTeam)
        SettingItemTile(
          icon: Icons.badge_outlined,
          title: 'Presensi Karyawan',
          subtitle: 'Absensi harian dan rekap kehadiran',
          showDivider: false,
          onTap: () => context.push('/absensi'),
        ),
    ];

    final sectionTim = timChildren.isEmpty
        ? null
        : SettingGroupCard(
            title: inPusat
                ? 'TIM & HAK AKSES'
                : sectionTitle('TIM & PRESENSI'),
            subtitle: inPusat
                ? 'Kelola karyawan dan akses masuk tim Anda.'
                : 'Kelola tim outlet dan pantau presensi karyawan.',
            children: timChildren,
          );

    final sectionPerangkatPusat = (inPusat && canStoreSettings)
        ? SettingGroupCard(
            title: 'PERANGKAT',
            subtitle: 'Kelola perangkat kasir aktif dan kode pasang outlet.',
            children: [
              SettingItemTile(
                icon: Icons.devices_other_rounded,
                title: 'Perangkat & kode pasang',
                subtitle: 'Daftar perangkat kasir dan kode pasang outlet',
                showDivider: false,
                onTap: () => context.push('/settings/perangkat'),
              ),
            ],
          )
        : null;

    // ─── SECTION 4: Akun & Sesi ───
    final sectionAkun = SettingGroupCard(
      title: 'AKUN & SESI',
      subtitle: 'Lihat profil akun serta ubah atau pulihkan PIN Anda.',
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
          showDivider: false,
          onTap: () => showForgotPinSheet(context),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: bgColor,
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
                        if (!context.isTablet) ...[
                          const AppHamburgerButton(),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Text(
                            !inPusat && outletName.isNotEmpty
                                ? 'Pengaturan · $outletName'
                                : 'Pengaturan',
                            maxLines: 2,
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
                        final leftSections = inPusat
                            ? [sectionProfilUsaha, sectionTim]
                            : [sectionOperasionalToko];
                        final rightSections = inPusat
                            ? [sectionPerangkatPusat, sectionAkun]
                            : [sectionPerangkat, sectionTim, sectionAkun];
                        final canUseTwoColumns =
                            isTablet &&
                            constraints.maxWidth >= 720 &&
                            leftSections.any((section) => section != null);

                        if (canUseTwoColumns) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: _stackSections(leftSections),
                              ),
                              const SizedBox(width: 24),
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

                    if (isOwner) ...[
                      const SizedBox(height: 16),
                      ListTile(
                        minTileHeight: 48,
                        textColor: AppColors.errorText,
                        iconColor: AppColors.errorText,
                        leading: const Icon(Icons.logout_rounded),
                        title: const Text('Keluar'),
                        onTap: _leaving || token?.asData == null
                            ? null
                            : _leaveBusiness,
                      ),
                    ],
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

  Future<void> _editOrganizationProfile(
    BuildContext context, {
    required String organizationId,
    required String currentName,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _OrganizationProfileDialog(
        initialName: currentName,
        onSave: (name) => ref
            .read(branchesProvider.notifier)
            .updateOrganizationProfile(
              organizationId: organizationId,
              name: name,
            ),
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama usaha berhasil diperbarui.')),
      );
    }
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

class _OrganizationProfileDialog extends StatefulWidget {
  const _OrganizationProfileDialog({
    required this.initialName,
    required this.onSave,
  });

  final String initialName;
  final Future<String?> Function(String name) onSave;

  @override
  State<_OrganizationProfileDialog> createState() =>
      _OrganizationProfileDialogState();
}

class _OrganizationProfileDialogState
    extends State<_OrganizationProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialName,
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(_nameController.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Ubah nama usaha'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.kMaxModalWidth),
        child: Form(
          key: _formKey,
          child: TextFormField(
            controller: _nameController,
            autofocus: true,
            readOnly: _saving,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Nama usaha',
              errorText: _error,
              errorMaxLines: 4,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onFieldSubmitted: (_) => _submit(),
            validator: (value) => (value?.trim().isEmpty ?? true)
                ? 'Nama usaha wajib diisi.'
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Menyimpan' : 'Simpan'),
        ),
      ],
    );
  }
}
