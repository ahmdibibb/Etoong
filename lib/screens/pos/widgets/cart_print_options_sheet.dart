import 'package:flutter/material.dart';
import 'cart_colors.dart';

class CartPrintOptionsSheet extends StatelessWidget {
  const CartPrintOptionsSheet({super.key, required this.onPrintBill});

  final ValueChanged<String> onPrintBill;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Text(
            'Pilih Jenis Struk Dicetak',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: CartColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Cetak tagihan sementara untuk pelanggan atau tiket ke dapur',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12.5,
              color: CartColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: CartColors.border),
            ),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF9C3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.request_quote_rounded,
                color: Color(0xFFCA8A04),
                size: 22,
              ),
            ),
            title: const Text(
              'Struk Tagihan (Bill)',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: CartColors.textPrimary,
              ),
            ),
            subtitle: const Text(
              'Rincian belanja dan total tagihan untuk pelanggan di meja',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: CartColors.textSecondary,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
            ),
            onTap: () => onPrintBill('Tagihan'),
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: CartColors.border),
            ),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE9FE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.soup_kitchen_rounded,
                color: Color(0xFF7C3AED),
                size: 22,
              ),
            ),
            title: const Text(
              'Tiket Pesanan Dapur',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: CartColors.textPrimary,
              ),
            ),
            subtitle: const Text(
              'Hanya nama menu dan catatan tanpa harga untuk koki atau barista',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                color: CartColors.textSecondary,
              ),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
            ),
            onTap: () => onPrintBill('Dapur'),
          ),
        ],
      ),
    );
  }
}
