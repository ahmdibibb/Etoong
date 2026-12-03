import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../config/permissions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/rbac_provider.dart';
import '../../providers/settings_provider.dart';
import '../../utils/adaptive_modal.dart';
import '../../utils/outlet_change_notice.dart';

class TaxSettingsScreen extends ConsumerStatefulWidget {
  const TaxSettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<TaxSettingsScreen> createState() => _TaxSettingsScreenState();
}

class _TaxSettingsScreenState extends ConsumerState<TaxSettingsScreen> {
  /// Label peran untuk teks audit lokal.
  ///
  /// `StoreRole.labelOf` mengembalikan nilai masukan apa adanya bila peran
  /// tidak dikenal, dan `currentRoleProvider` mengembalikan `''` saat akses
  /// gagal. Karena itu fallback diputuskan di sini, bukan di model.
  String _auditRoleLabel(String role) {
    if (!StoreRole.all.contains(role)) return 'Pengguna';
    return StoreRole.labelOf(role);
  }

  String _getCurrentAuditUser() {
    final profile = ref.read(profileProvider).asData?.value;
    final name = profile?.fullName.trim() ?? '';
    final role = ref.read(currentRoleProvider);
    final displayName = name.isEmpty ? 'Pengguna' : name;
    return '$displayName - ${_auditRoleLabel(role)}';
  }

  String _getCurrentAuditTime() {
    return DateFormat(
      "dd MMM yyyy 'pukul' HH:mm",
      'id_ID',
    ).format(DateTime.now());
  }

  /// Simpan pengaturan pajak, lalu laporkan berhasil atau gagal.
  ///
  /// `true` hanya bila server menerima perubahan. Pemanggil memakai nilai ini
  /// untuk memutuskan menutup sheet dan menampilkan konfirmasi.
  Future<bool> _recordAuditAndSave(SettingsState newState) async {
    final updatedState = newState.copyWith(
      taxLastUpdated: _getCurrentAuditTime(),
      taxLastUpdatedBy: _getCurrentAuditUser(),
    );

    final messenger = ScaffoldMessenger.of(context);
    final saved = await ref
        .read(settingsProvider.notifier)
        .updateSettings(updatedState);

    // Push ke Supabase bisa gagal (offline / bukan owner toko). State lokal
    // sengaja tidak berubah, jadi beri tahu pengguna alih-alih diam.
    if (!saved && mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Gagal menyimpan pengaturan pajak ke server. '
              'Periksa koneksi lalu coba lagi.',
            ),
            backgroundColor: Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
    return saved;
  }

  void _showTaxConfigDialog() {
    final settings = ref.read(settingsProvider);
    final nameCtrl = TextEditingController(text: settings.taxName);
    final rateCtrl = TextEditingController(text: settings.taxRate.toString());

    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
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
                        Icons.settings,
                        color: Color(0xFF4F46E5),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Atur Pajak',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          Text(
                            'Tarif yang dipakai di kasir dan struk',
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

                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Nama Pajak',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: nameCtrl,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1E293B),
                            ),
                            decoration: InputDecoration(
                              hintText: 'PPN / PB1',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFF4F46E5),
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tarif (%)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: rateCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1E293B),
                            ),
                            decoration: InputDecoration(
                              hintText: '11',
                              suffixText: '%',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFF4F46E5),
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final rate = (double.tryParse(rateCtrl.text) ?? 11.0)
                          .clamp(0.0, 100.0);
                      final name = nameCtrl.text.trim().isEmpty
                          ? 'PPN'
                          : nameCtrl.text.trim();

                      final navigator = Navigator.of(sheetContext);
                      final messenger = ScaffoldMessenger.of(sheetContext);

                      final saved = await _recordAuditAndSave(
                        settings.copyWith(taxName: name, taxRate: rate),
                      );
                      if (!saved) return;

                      if (sheetContext.mounted) {
                        showOutletChangeNotice(
                          sheetContext,
                          ref,
                          'pajak',
                          fallbackMessage: 'Pengaturan pajak berhasil disimpan!',
                          backgroundColor: const Color(0xFF10B981),
                          behavior: SnackBarBehavior.floating,
                          messenger: messenger,
                        );
                      }
                      navigator.pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1A2B48),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Simpan Pengaturan Pajak',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    // Teks audit ini hanya petunjuk terakhir di perangkat, bukan jejak server.
    final hasAudit =
        settings.taxLastUpdatedBy.isNotEmpty ||
        settings.taxLastUpdated.isNotEmpty;
    final auditUser = settings.taxLastUpdatedBy.isNotEmpty
        ? settings.taxLastUpdatedBy
        : 'Pengguna';
    final auditTime = settings.taxLastUpdated.isNotEmpty
        ? settings.taxLastUpdated
        : 'Belum pernah diubah';

    final page = Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Pajak',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: widget.embedded
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTaxCard(
                title: settings.taxName.isNotEmpty ? settings.taxName : 'Pajak',
                subtitle: 'Berlaku atas harga produk.',
                isEnabled: settings.taxEnabled,
                onToggle: (val) async {
                  final saved = await _recordAuditAndSave(
                    settings.copyWith(taxEnabled: val),
                  );
                  if (saved && context.mounted) {
                    showOutletChangeNotice(context, ref, 'pajak');
                  }
                },
                onConfigure: _showTaxConfigDialog,
              ),

              if (widget.embedded) ...[
                const SizedBox(height: 20),
                const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
                const SizedBox(height: 20),
              ] else
                const SizedBox(height: 36),

              Center(
                child: Column(
                  children: [
                    const Text(
                      'Terakhir diubah di perangkat ini',
                      style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 3),
                    if (hasAudit) ...[
                      Text(
                        auditUser,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      auditTime,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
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
    return widget.embedded ? page.body! : page;
  }

  Widget _buildTaxCard({
    required String title,
    required String subtitle,
    required bool isEnabled,
    required ValueChanged<bool> onToggle,
    required VoidCallback onConfigure,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
            ),
            Switch(
              value: isEnabled,
              onChanged: onToggle,
              activeTrackColor: const Color(0xFF4F46E5).withValues(alpha: 0.4),
              activeThumbColor: const Color(0xFF4F46E5),
            ),
          ],
        ),
        const SizedBox(height: 4),

        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF64748B),
            height: 1.3,
          ),
        ),

        if (isEnabled) ...[
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onConfigure,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.settings, size: 15, color: Color(0xFF4F46E5)),
                      SizedBox(width: 6),
                      Text(
                        'Atur',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: content,
    );
  }
}
