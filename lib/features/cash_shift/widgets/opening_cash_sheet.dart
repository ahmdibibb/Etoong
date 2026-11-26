import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class OpeningCashSheet extends StatefulWidget {
  const OpeningCashSheet({super.key});

  @override
  State<OpeningCashSheet> createState() => _OpeningCashSheetState();
}

class _OpeningCashSheetState extends State<OpeningCashSheet> {
  final _form = GlobalKey<FormState>();
  final _cash = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _cash.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Isi modal awal',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cash,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Modal awal (Rp)',
                hintText: '0',
              ),
              validator: (text) {
                if (text == null || text.isEmpty) return null;
                final amount = int.tryParse(text);
                return amount == null || amount > 2147483647
                    ? 'Nominal terlalu besar.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                final notes = _notes.text.trim();
                Navigator.of(context).pop((
                  int.tryParse(_cash.text) ?? 0,
                  notes.isEmpty ? null : notes,
                ));
              },
              child: const Text('Buka Kasir'),
            ),
          ],
        ),
      ),
    );
  }
}
