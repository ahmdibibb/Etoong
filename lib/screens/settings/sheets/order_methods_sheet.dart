import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/adaptive_modal.dart';

class OrderMethodsSheet extends ConsumerStatefulWidget {
  const OrderMethodsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const OrderMethodsSheet(),
    );
  }

  @override
  ConsumerState<OrderMethodsSheet> createState() => _OrderMethodsSheetState();
}

class _OrderMethodsSheetState extends ConsumerState<OrderMethodsSheet> {
  late bool _dineIn;
  late bool _takeAway;
  late bool _delivery;
  late final TextEditingController _hoursController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _dineIn = settings.dineInEnabled;
    _takeAway = settings.takeAwayEnabled;
    _delivery = settings.deliveryEnabled;
    _hoursController = TextEditingController(text: settings.openingHours);
  }

  @override
  void dispose() {
    _hoursController.dispose();
    super.dispose();
  }

  void _save() {
    ref
        .read(settingsProvider.notifier)
        .updateOrderMethods(
          dineIn: _dineIn,
          takeAway: _takeAway,
          delivery: _delivery,
          openingHours: _hoursController.text.trim(),
        );

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Metode pemesanan berhasil diperbarui!'),
        backgroundColor: Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    color: const Color(0xFFFFEDD5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.shopping_cart_outlined,
                    color: Color(0xFFEA580C),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Metode Pemesanan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Atur opsi layanan kasir dan jam operasional outlet',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Toggles container
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildToggleTile(
                    title: 'Makan di Tempat (Dine In)',
                    subtitle: 'Pesanan dinikmati langsung di meja outlet',
                    value: _dineIn,
                    onChanged: (val) => setState(() => _dineIn = val),
                    icon: Icons.table_restaurant_outlined,
                  ),
                  const Divider(
                    height: 1,
                    indent: 56,
                    color: Color(0xFFE2E8F0),
                  ),
                  _buildToggleTile(
                    title: 'Bawa Pulang (Take Away)',
                    subtitle: 'Pesanan dikemas untuk dibawa pulang pelanggan',
                    value: _takeAway,
                    onChanged: (val) => setState(() => _takeAway = val),
                    icon: Icons.shopping_bag_outlined,
                  ),
                  const Divider(
                    height: 1,
                    indent: 56,
                    color: Color(0xFFE2E8F0),
                  ),
                  _buildToggleTile(
                    title: 'Pesan Antar (Delivery)',
                    subtitle: 'Pesanan dikirim langsung ke alamat pembeli',
                    value: _delivery,
                    onChanged: (val) => setState(() => _delivery = val),
                    icon: Icons.delivery_dining_outlined,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Operational hours
            const Text(
              'Jam Operasional / Pemesanan',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _hoursController,
              style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
              decoration: InputDecoration(
                hintText: 'Contoh: 08:00 - 22:00 WIB',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                ),
                prefixIcon: const Icon(
                  Icons.access_time_rounded,
                  size: 20,
                  color: Color(0xFF64748B),
                ),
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
            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_circle_outline, size: 20),
                label: const Text(
                  'Simpan Metode Pemesanan',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A2B48),
                  foregroundColor: Colors.white,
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
      ),
    );
  }

  Widget _buildToggleTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF64748B), size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: const Color(0xFFEA580C).withValues(alpha: 0.4),
            activeThumbColor: const Color(0xFFEA580C),
          ),
        ],
      ),
    );
  }
}
