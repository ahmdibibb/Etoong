import 'package:flutter/material.dart';

import '../widgets/employee_pin_entry_panel.dart';

class DeviceLoginScreen extends StatelessWidget {
  const DeviceLoginScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Masuk')),
    body: const EmployeePinEntryPanel(),
  );
}
