import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';

class VoidReasonDialog extends StatefulWidget {
  const VoidReasonDialog({super.key, required this.invoiceNumber});

  final String invoiceNumber;

  @override
  State<VoidReasonDialog> createState() => _VoidReasonDialogState();
}

class _VoidReasonDialogState extends State<VoidReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _controller.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Batalkan transaksi?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Transaksi ${widget.invoiceNumber} akan ditandai '
            'batal dan tidak dihitung di ringkasan maupun laporan. '
            'Stok yang terpakai dikembalikan bila inventaris aktif.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Alasan pembatalan (wajib diisi)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tidak'),
        ),
        TextButton(
          onPressed: canSubmit
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
          child: const Text(
            'Ya, batalkan',
            style: TextStyle(color: AppColors.error),
          ),
        ),
      ],
    );
  }
}
