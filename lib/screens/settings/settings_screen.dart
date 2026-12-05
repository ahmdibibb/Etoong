import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_access.dart';
import '../../config/app_theme.dart';
import '../../config/permissions.dart';
import '../../models/branch.dart';
import '../../models/profile.dart';
import '../../models/store_member.dart';
import '../../providers/auth_provider.dart';
import '../../providers/branch_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/workspace_provider.dart';
import '../../features/employees/providers/team_providers.dart';
import '../../features/employees/screens/team_screen.dart';
import '../../features/attendance/screens/attendance_screen.dart';
import '../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../features/devices/providers/device_providers.dart';
import '../../features/devices/widgets/device_input_dialog.dart';
import '../../features/devices/screens/device_settings_screen.dart';
import '../../features/devices/screens/this_device_settings_screen.dart';
import '../../features/pin/widgets/pin_settings_sheets.dart';
import '../../features/rbac/screens/manage_access_screen.dart';
import '../../features/registers/screens/register_management_screen.dart';
import '../../providers/connectivity_provider.dart';
import '../../utils/adaptive_modal.dart';
import '../../widgets/app_page.dart';

import 'widgets/setting_group_card.dart';
import 'widgets/setting_item_tile.dart';

import 'sheets/bank_account_sheet.dart';
import 'sheets/outlet_settings_sheet.dart';
import 'sheets/printer_settings_sheet.dart';
import 'receipt_display_settings_screen.dart';
import 'tax_settings_screen.dart';

const _organizationOffline = 'Sambungkan internet untuk mengubah nama usaha.';
const _organizationUnavailable = 'Profil usaha belum tersedia.';

enum _SettingsItem {
  businessName('nama-usaha', 'Ubah nama yang berlaku untuk semua outlet.'),
  pairing('perangkat', 'Kelola perangkat kasir dan kode pasang outlet.'),
  team('karyawan', 'Kelola peran dan cabang karyawan tanpa email.'),
  email('akun-email', 'Kelola akses bagi anggota dengan akun email.'),
  outlet(
    'profil-toko',
    'Atur nama, alamat, dan kontak yang tercetak di struk.',
  ),
  bank('rekening-transfer', 'Atur rekening tujuan pada struk pembayaran.'),
  tax('pajak', 'Atur pajak yang berlaku pada penjualan outlet.'),
  receipt('format-struk', 'Pilih ukuran kertas dan isi struk kasir.'),
  registers('register-kasir', 'Lihat status laci kasir di cabang aktif.'),
  thisDevice(
    'perangkat-ini',
    'Pilih laci perangkat ini dan waktu kunci otomatis.',
  ),
  printer('printer-thermal', 'Hubungkan printer struk melalui Bluetooth.'),
  attendance('presensi', 'Pantau kehadiran dan rekap absensi tim outlet.'),
  account('detail-akun', 'Lihat identitas akun yang sedang digunakan.'),
  changePin('ganti-pin', 'Ganti PIN enam digit untuk akun ini.'),
  forgotPin('lupa-pin', 'Pulihkan PIN dengan kata sandi akun.');

  const _SettingsItem(this.slug, this.description);

  final String slug;
  final String description;

  ValueKey<_SettingsItem> get key => ValueKey(this);
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.item});

  final String? item;

  @override
  ConsumerState<SettingsScreen> createState() => SettingsScreenState();
}

class SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _leaving = false;
  bool _dirty = false;
  bool _confirmingDiscard = false;
  GlobalKey _detailKey = GlobalKey();
  String? _localItem;
  String? _roleUserId;
  ({StoreAccess access, bool showEmailAccess})? _lastOwnerMenu;

  void _setDirty(bool dirty) {
    if (_dirty != dirty) setState(() => _dirty = dirty);
  }

  Future<bool> confirmDiscard() async {
    if (!_dirty) return true;
    if (_confirmingDiscard) return false;
    _confirmingDiscard = true;
    try {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Buang perubahan?'),
          content: const Text('Perubahan yang belum disimpan akan hilang.'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buang'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return false;
      setState(() {
        _dirty = false;
        _detailKey = GlobalKey();
      });
      FocusScope.of(context).unfocus();
      return true;
    } finally {
      _confirmingDiscard = false;
    }
  }

  Future<void> _selectItem(_SettingsItem item) async {
    if (!await confirmDiscard() || !mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      setState(() => _localItem = item.slug);
      return;
    }
    final uri = GoRouterState.of(context).uri;
    router.replace(
      uri
          .replace(queryParameters: {...uri.queryParameters, 'item': item.slug})
          .toString(),
    );
  }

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
              _accountDetails(
                profile,
                onCopy: () => Navigator.of(sheetContext).pop(),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountDetails(Profile? profile, {VoidCallback? onCopy}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDetailRow('Nama Lengkap', profile?.fullName ?? '-'),
        const Divider(height: 16, color: Color(0xFFF1F5F9)),
        _buildDetailRow('Email', profile?.email ?? '-'),
        const Divider(height: 16, color: Color(0xFFF1F5F9)),
        _buildDetailRow(
          'ID Pengguna',
          profile?.id ?? '-',
          trailingAction: profile == null
              ? null
              : IconButton(
                  tooltip: 'Salin ID Pengguna',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: Color(0xFF64748B),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: profile.id));
                    onCopy?.call();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ID Pengguna disalin ke papan klip'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
        ),
      ],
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
    final hasEmailMembers = ref.watch(hasEmailMembersProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (_roleUserId != userId) {
      _roleUserId = userId;
      _lastOwnerMenu = null;
      _localItem = null;
      _dirty = false;
      _detailKey = GlobalKey();
    }
    final currentRole = ref.watch(currentRoleProvider);
    final roleResolved = ref.watch(roleResolvedProvider);
    if (roleResolved) {
      final access = userId != null && isOwnerRole(currentRole)
          ? ref.watch(storeAccessProvider).value
          : null;
      _lastOwnerMenu = access == null
          ? null
          : (access: access, showEmailAccess: hasEmailMembers);
    }
    final retainedMenu = roleResolved ? null : _lastOwnerMenu;
    final showEmailAccess = retainedMenu?.showEmailAccess ?? hasEmailMembers;
    final role = retainedMenu?.access.role ?? currentRole;
    // Retain only the menu layout; live permissions still govern actions.
    bool canShow(String permission) =>
        retainedMenu?.access.can(permission) ?? canWidget(ref, permission);
    Widget keepLayout(Widget child, {bool allowActions = false}) {
      final locked = retainedMenu != null && !allowActions;
      return ExcludeFocus(
        excluding: locked,
        child: AbsorbPointer(absorbing: locked, child: child),
      );
    }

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
    final canStoreSettings = canShow(Perm.storeSettings);
    final canStoreTax = canShow(Perm.storeTax);
    final canDeviceSettings = canShow(Perm.posSell);

    final operationalChildren = <Widget>[
      if (!inPusat && canStoreSettings) ...[
        SettingItemTile(
          key: _SettingsItem.outlet.key,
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
          key: _SettingsItem.bank.key,
          icon: Icons.account_balance_rounded,
          title: 'Rekening Transfer',
          subtitle: bankSubtitle,
          onTap: () => BankAccountSheet.show(context),
        ),
      ],
      if (!inPusat && canStoreTax)
        SettingItemTile(
          key: _SettingsItem.tax.key,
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
          key: _SettingsItem.receipt.key,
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
        ? SettingGroupSection(
            title: 'PROFIL USAHA',
            subtitle: 'Atur identitas usaha yang berlaku untuk semua outlet.',
            children: [
              SettingItemTile(
                key: _SettingsItem.businessName.key,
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
                      const SnackBar(content: Text(_organizationOffline)),
                    );
                    return;
                  }
                  if (organizationId == null || organizationId.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text(_organizationUnavailable)),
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
        : SettingGroupSection(
            title: sectionTitle('OPERASIONAL TOKO'),
            subtitle:
                'Atur profil outlet, rekening transfer, pajak, dan format struk.',
            children: operationalChildren,
          );

    // ─── SECTION 2: Perangkat Kasir ───
    final canViewRegisters = canShow(Perm.shiftManage);
    final canManageRegisters = canStoreSettings;
    final canThisDevice = canDeviceSettings || canViewRegisters;

    final deviceChildren = <Widget>[
      if (!inPusat && canViewRegisters)
        SettingItemTile(
          key: _SettingsItem.registers.key,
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
          key: _SettingsItem.thisDevice.key,
          icon: Icons.tablet_android_outlined,
          title: 'Perangkat ini',
          subtitle: 'Pilih laci perangkat ini dan kunci otomatis',
          showDivider: canDeviceSettings,
          onTap: () => context.push('/settings/this-device'),
        ),
      if (!inPusat && canDeviceSettings)
        SettingItemTile(
          key: _SettingsItem.printer.key,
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
        : SettingGroupSection(
            title: sectionTitle('PERANGKAT KASIR'),
            subtitle:
                'Atur register kasir, laci perangkat ini, dan printer thermal.',
            children: deviceChildren,
          );

    // ─── SECTION 3: Tim & Karyawan ───
    final canManageTeam = canShow(Perm.staffManage);
    final timChildren = <Widget>[
      if (canManageTeam && (inPusat || !isOwner))
        SettingItemTile(
          key: _SettingsItem.team.key,
          icon: Icons.people_outline_rounded,
          title: 'Karyawan',
          subtitle: 'Tambah karyawan tanpa email, atur peran dan cabang',
          showDivider:
              (showEmailAccess && (inPusat || !isOwner)) ||
              (!inPusat && canManageTeam),
          onTap: () => context.push('/settings/karyawan'),
        ),
      if (canManageTeam && showEmailAccess && (inPusat || !isOwner))
        SettingItemTile(
          key: _SettingsItem.email.key,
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
          key: _SettingsItem.attendance.key,
          icon: Icons.badge_outlined,
          title: 'Presensi Karyawan',
          subtitle: 'Absensi harian dan rekap kehadiran',
          showDivider: false,
          onTap: () => context.push('/absensi'),
        ),
    ];

    final sectionTim = timChildren.isEmpty
        ? null
        : SettingGroupSection(
            title: inPusat ? 'TIM & HAK AKSES' : sectionTitle('TIM & PRESENSI'),
            subtitle: inPusat
                ? 'Kelola karyawan dan akses masuk tim Anda.'
                : 'Kelola tim outlet dan pantau presensi karyawan.',
            children: timChildren,
          );

    final sectionPerangkatPusat = (inPusat && canStoreSettings)
        ? SettingGroupSection(
            title: 'PERANGKAT',
            subtitle: 'Kelola perangkat kasir aktif dan kode pasang outlet.',
            children: [
              SettingItemTile(
                key: _SettingsItem.pairing.key,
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
    final sectionAkun = SettingGroupSection(
      title: 'AKUN & SESI',
      subtitle: 'Lihat profil akun serta ubah atau pulihkan PIN Anda.',
      children: [
        profileAsync.when(
          data: (profile) => SettingItemTile(
            key: _SettingsItem.account.key,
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
            key: _SettingsItem.account.key,
            icon: Icons.person_outline_rounded,
            title: 'Profil Pengguna',
            subtitle: 'Ketuk untuk melihat detail akun',
            onTap: () => _showAccountDetailsSheet(context, null),
          ),
        ),
        SettingItemTile(
          key: _SettingsItem.changePin.key,
          icon: Icons.lock_outline_rounded,
          title: 'Ganti PIN',
          subtitle: 'Ganti PIN 6 digit akun ini',
          onTap: () => showChangePinSheet(context),
        ),
        SettingItemTile(
          key: _SettingsItem.forgotPin.key,
          icon: Icons.help_outline_rounded,
          title: 'Lupa PIN',
          subtitle: 'Pulihkan PIN dengan kata sandi akun',
          showDivider: false,
          onTap: () => showForgotPinSheet(context),
        ),
      ],
    );

    final sections = <SettingGroupSection>[
      if (inPusat) ...[
        ?sectionProfilUsaha,
        ?sectionPerangkatPusat,
        ?sectionTim,
      ] else ...[
        ?sectionOperasionalToko,
        ?sectionPerangkat,
        ?sectionTim,
      ],
      sectionAkun,
    ];

    final canViewAttendance = canShow(Perm.attendanceView);
    final entries = sections
        .expand((section) => section.children.whereType<SettingItemTile>())
        .where(
          (tile) =>
              tile.key != _SettingsItem.attendance.key || canViewAttendance,
        );
    final selected = entries.firstWhere(
      (tile) =>
          (tile.key! as ValueKey<_SettingsItem>).value.slug ==
          (widget.item ?? _localItem),
      orElse: () => entries.first,
    );
    final selectedItem = (selected.key! as ValueKey<_SettingsItem>).value;
    final logout = isOwner
        ? ListTile(
            minTileHeight: 48,
            textColor: AppColors.onErrorSurface,
            iconColor: AppColors.onErrorSurface,
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Keluar'),
            onTap: !roleResolved || _leaving || token?.asData == null
                ? null
                : () async {
                    if (await confirmDiscard() && mounted) {
                      await _leaveBusiness();
                    }
                  },
          )
        : null;

    return AppPage(
      title: !inPusat && outletName.isNotEmpty
          ? 'Pengaturan · $outletName'
          : 'Pengaturan',
      subtitle: retainedMenu == null
          ? null
          : ref.watch(roleResolutionProvider) == RoleResolution.error
          ? 'Peran belum dapat dimuat'
          : 'Memuat peran...',
      backgroundColor: bgColor,
      scrollable: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const navigationWidth = 300.0;
          const dividerWidth = 1.0;
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final effectiveDetailWidth =
              (constraints.maxWidth - navigationWidth - dividerWidth) /
              scale.clamp(1, double.infinity);
          final twoPane =
              constraints.maxWidth >= 900 && effectiveDetailWidth >= 480;

          Widget detail() => KeyedSubtree(
            key: _detailKey,
            child: _buildDetail(
              selectedItem,
              selected,
              profile: profileAsync.asData?.value,
              organizationName: organizationName,
              organizationId: organizationId,
              offline: offline,
              roleResolved: roleResolved,
              printerName: settings.printerName,
            ),
          );

          Widget buildSurface(Widget child) => Material(
            key: const ValueKey('settings-surface'),
            color: AppColors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              side: const BorderSide(color: AppColors.border),
            ),
            child: child,
          );

          if (!twoPane) {
            final narrowChildren = <Widget>[
              for (var i = 0; i < sections.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.border,
                  ),
                SettingGroupSection(
                  title: sections[i].title,
                  subtitle: sections[i].subtitle,
                  children: [
                    for (final child in sections[i].children)
                      if (child is SettingItemTile)
                        !_dirty
                            ? child
                            : child.withAction(() async {
                                if (await confirmDiscard() && mounted) {
                                  child.onTap();
                                }
                              })
                      else
                        child,
                  ],
                ),
              ],
              if (logout != null) ...[
                const Divider(height: 1, thickness: 1, color: AppColors.border),
                logout,
              ],
            ];
            final list = SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: buildSurface(
                keepLayout(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: narrowChildren,
                  ),
                ),
              ),
            );
            if (!_dirty) return list;
            return Stack(
              fit: StackFit.expand,
              children: [
                list,
                ExcludeFocus(child: Offstage(child: detail())),
              ],
            );
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: buildSurface(
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: navigationWidth,
                    child: keepLayout(
                      Column(
                        key: const ValueKey('settings-navigation'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < sections.length; i++) ...[
                                    if (i > 0)
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: AppColors.border,
                                      ),
                                    SettingGroupSection(
                                      title: sections[i].title,
                                      subtitle: sections[i].subtitle,
                                      children: [
                                        for (final child
                                            in sections[i].children)
                                          if (child is SettingItemTile)
                                            child.withAction(() {
                                              if (child.key ==
                                                      _SettingsItem
                                                          .attendance
                                                          .key &&
                                                  !canViewAttendance) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Anda tidak memiliki izin melihat presensi.',
                                                    ),
                                                  ),
                                                );
                                                return;
                                              }
                                              if (child != selected) {
                                                _selectItem(
                                                  (child.key!
                                                          as ValueKey<
                                                            _SettingsItem
                                                          >)
                                                      .value,
                                                );
                                              }
                                            }, selection: child == selected)
                                          else
                                            child,
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (logout != null) ...[
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: AppColors.border,
                            ),
                            logout,
                          ],
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(
                    width: dividerWidth,
                    thickness: 1,
                    color: AppColors.border,
                  ),
                  Expanded(
                    child: keepLayout(
                      detail(),
                      allowActions: selectedItem == _SettingsItem.pairing,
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

  Widget _buildDetail(
    _SettingsItem item,
    SettingItemTile tile, {
    required Profile? profile,
    required String organizationName,
    required String? organizationId,
    required bool offline,
    required bool roleResolved,
    required String? printerName,
  }) {
    final String? organizationMessage = !roleResolved
        ? 'Tunggu sampai peran Pemilik tersedia kembali.'
        : offline
        ? _organizationOffline
        : (organizationId?.isNotEmpty ?? false)
        ? null
        : _organizationUnavailable;
    final content = switch (item) {
      _SettingsItem.businessName => _OrganizationProfileForm(
        initialName: organizationName,
        embedded: true,
        disabledMessage: organizationMessage,
        onDirtyChanged: _setDirty,
        onSaved: _showOrganizationSaved,
        onSave: (name) => _saveOrganizationName(organizationId!, name),
      ),
      _SettingsItem.pairing => const DeviceSettingsScreen(embedded: true),
      _SettingsItem.team => const TeamScreen(embedded: true),
      _SettingsItem.email => const ManageAccessScreen(embedded: true),
      _SettingsItem.outlet => OutletSettingsSheet(
        embedded: true,
        onDirtyChanged: _setDirty,
      ),
      _SettingsItem.bank => BankAccountSheet(
        embedded: true,
        onDirtyChanged: _setDirty,
      ),
      _SettingsItem.tax => const TaxSettingsScreen(embedded: true),
      _SettingsItem.receipt => const ReceiptDisplaySettingsScreen(
        embedded: true,
      ),
      _SettingsItem.registers => const RegisterManagementScreen(embedded: true),
      _SettingsItem.thisDevice => const ThisDeviceSettingsScreen(
        embedded: true,
      ),
      _SettingsItem.attendance => const AttendanceScreen(embedded: true),
      _SettingsItem.account => SingleChildScrollView(
        child: _accountDetails(profile),
      ),
      _SettingsItem.printer ||
      _SettingsItem.changePin ||
      _SettingsItem.forgotPin => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item == _SettingsItem.printer) ...[
              Text(
                printerName?.isNotEmpty == true
                    ? 'Printer tersimpan: $printerName'
                    : 'Belum ada printer tersimpan.',
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: tile.onTap,
              child: Text(
                item == _SettingsItem.printer ? 'Atur printer' : tile.title,
              ),
            ),
          ],
        ),
      ),
    };
    return Column(
      key: const ValueKey('settings-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  item == _SettingsItem.account ? 'Detail Akun' : tile.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.description,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: AppColors.border),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: KeyedSubtree(key: item.key, child: content),
          ),
        ),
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
    final userId = ref.read(currentUserIdProvider);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          if (ref.watch(currentUserIdProvider) != userId) {
            return AlertDialog(
              content: const Text('Sesi telah berubah.'),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ],
            );
          }
          return _OrganizationProfileForm(
            initialName: currentName,
            disabledMessage: isOwnerRole(ref.watch(currentRoleProvider))
                ? null
                : 'Tunggu sampai peran Pemilik tersedia kembali.',
            onSave: (name) => _saveOrganizationName(organizationId, name),
          );
        },
      ),
    );
    if (saved == true && context.mounted) _showOrganizationSaved();
  }

  Future<String?> _saveOrganizationName(String organizationId, String name) {
    if (!isOwnerRole(ref.read(currentRoleProvider))) {
      return Future.value('Tunggu sampai peran Pemilik tersedia kembali.');
    }
    return ref
        .read(branchesProvider.notifier)
        .updateOrganizationProfile(organizationId: organizationId, name: name);
  }

  void _showOrganizationSaved() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Nama usaha berhasil diperbarui.')),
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

class _OrganizationProfileForm extends StatefulWidget {
  const _OrganizationProfileForm({
    required this.initialName,
    required this.onSave,
    this.embedded = false,
    this.disabledMessage,
    this.onDirtyChanged,
    this.onSaved,
  });

  final String initialName;
  final Future<String?> Function(String name) onSave;
  final bool embedded;
  final String? disabledMessage;
  final ValueChanged<bool>? onDirtyChanged;
  final VoidCallback? onSaved;

  @override
  State<_OrganizationProfileForm> createState() =>
      _OrganizationProfileFormState();
}

class _OrganizationProfileFormState extends State<_OrganizationProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late String _savedName = widget.initialName;
  late final _nameController = TextEditingController(text: _savedName);
  bool _saving = false;
  String? _error;

  @override
  void didUpdateWidget(covariant _OrganizationProfileForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saving &&
        _nameController.text == _savedName &&
        oldWidget.initialName != widget.initialName) {
      _savedName = widget.initialName;
      _nameController.text = _savedName;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving ||
        widget.disabledMessage != null ||
        !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(_nameController.text.trim());
    if (!mounted) return;
    if (error == null) {
      if (widget.embedded) {
        _savedName = _nameController.text;
        widget.onDirtyChanged?.call(false);
        widget.onSaved?.call();
        setState(() => _saving = false);
      } else {
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final field = Form(
      key: _formKey,
      child: TextFormField(
        controller: _nameController,
        autofocus: !widget.embedded,
        readOnly: _saving || widget.disabledMessage != null,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: 'Nama usaha',
          errorText: _error,
          errorMaxLines: 4,
        ),
        onChanged: (value) {
          if (_error != null) setState(() => _error = null);
          widget.onDirtyChanged?.call(value != _savedName);
        },
        onFieldSubmitted: (_) => _submit(),
        validator: (value) =>
            (value?.trim().isEmpty ?? true) ? 'Nama usaha wajib diisi.' : null,
      ),
    );
    final save = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: _saving || widget.disabledMessage != null ? null : _submit,
      child: Text(_saving ? 'Menyimpan' : 'Simpan'),
    );
    if (widget.embedded) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.disabledMessage case final message?) ...[
              Text(message),
              const SizedBox(height: 12),
            ],
            field,
            const SizedBox(height: 16),
            save,
          ],
        ),
      );
    }
    return AlertDialog(
      scrollable: true,
      title: const Text('Ubah nama usaha'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.kMaxModalWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.disabledMessage case final message?) ...[
              Text(message),
              const SizedBox(height: 12),
            ],
            field,
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        save,
      ],
    );
  }
}
