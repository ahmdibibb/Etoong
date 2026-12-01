import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../models/device_models.dart';

String pairingCodeTime(DateTime value) =>
    '${AppDateFormat.dateTimeShortId.format(DateRange.toJakarta(value))} WIB';

const _pairingSteps = [
  'Di perangkat baru, buka aplikasi Etoong.',
  'Di layar awal atau layar Masuk, ketuk "Punya kode pasang?".',
  'Masukkan kode ini sebelum batas berlaku.',
];
const _detachNote =
    'Perangkat yang sudah masuk ke usaha harus dilepas dulu lewat Pengaturan › Keluar.';

class DevicePairingCodeResultDialog extends StatefulWidget {
  const DevicePairingCodeResultDialog({super.key, required this.pairing});

  final CreatedPairingCode pairing;

  @override
  State<DevicePairingCodeResultDialog> createState() =>
      _DevicePairingCodeResultDialogState();
}

class _DevicePairingCodeResultDialogState
    extends State<DevicePairingCodeResultDialog> {
  String? _feedback;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.pairing.code));
      if (mounted) setState(() => _feedback = 'Kode disalin.');
    } catch (_) {
      if (mounted) setState(() => _feedback = 'Kode tidak dapat disalin.');
    }
  }

  Future<void> _share(BuildContext buttonContext, String expiry) async {
    final box = buttonContext.findRenderObject()! as RenderBox;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text:
              'Kode pasang Etoong: ${widget.pairing.code}\n'
              '$expiry\n\n'
              '${_pairingSteps.indexed.map((step) => '${step.$1 + 1}. ${step.$2}').join('\n')}'
              '\n\n$_detachNote',
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _feedback = 'Kode tidak dapat dibagikan.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expiry =
        'Berlaku sampai ${pairingCodeTime(widget.pairing.expiresAt)}';
    return AlertDialog(
      scrollable: true,
      contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      title: const Text('Kode pasang siap'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.pairing.code,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 24),
            ),
          ),
          const SizedBox(height: 12),
          Text(expiry),
          const SizedBox(height: 8),
          const Text('Kode ini hanya ditampilkan sekali.'),
          const SizedBox(height: 12),
          for (final (index, step) in _pairingSteps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('${index + 1}. $step'),
            ),
          const Text(_detachNote),
          if (_feedback case final feedback?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(liveRegion: true, child: Text(feedback)),
            ),
        ],
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _copy,
          child: const Text('Salin'),
        ),
        Builder(
          builder: (buttonContext) => TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _share(buttonContext, expiry),
            child: const Text('Bagikan'),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}
