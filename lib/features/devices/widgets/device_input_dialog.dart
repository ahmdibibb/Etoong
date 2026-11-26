import 'package:flutter/material.dart';

Future<String?> askDeviceInput(
  BuildContext context, {
  required String title,
  required String action,
  String? description,
  bool password = false,
  bool allowEmpty = false,
}) {
  var input = '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description != null) ...[
              Text(description),
              const SizedBox(height: 12),
            ],
            TextField(
              autofocus: true,
              obscureText: password,
              autocorrect: !password,
              enableSuggestions: !password,
              maxLength: password ? null : 60,
              decoration: InputDecoration(
                labelText: password ? 'Kata sandi Pemilik' : 'Nama perangkat',
                hintText: password ? null : 'Kosongkan untuk nama otomatis',
              ),
              onChanged: (value) =>
                  setState(() => input = password ? value : value.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: input.isEmpty && !allowEmpty
                ? null
                : () => Navigator.of(dialogContext).pop(input),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}
