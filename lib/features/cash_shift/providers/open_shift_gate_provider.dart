import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../screens/pos/widgets/open_shift_gate.dart';
import '../../devices/providers/device_providers.dart';
import 'cash_shift_providers.dart';

final openShiftGateProvider = Provider<OpenShiftGateState>((ref) {
  final canOpen = ref.watch(canProvider(Perm.shiftOpen));
  final canManage = ref.watch(canProvider(Perm.shiftManage));
  final register = ref.watch(selectedRegisterProvider);
  final active = ref.watch(activeShiftProvider);
  final userId = ref.watch(currentUserIdProvider);
  final shift = active.value;
  String? name;
  if (shift?.openedBy != null &&
      shift!.openedBy != userId &&
      ref.watch(deviceTokenProvider).value != null) {
    for (final person in ref.watch(deviceEmployeesProvider).value ?? []) {
      if (person.employeeId == shift.openedBy &&
          person.name.trim().isNotEmpty) {
        name = person.name;
        break;
      }
    }
  }
  return evaluateOpenShiftGate(
    canOpenShift: canOpen,
    canManageShift: canManage,
    register: register.value,
    shift: shift,
    userId: userId,
    registerLoaded: register.hasValue,
    shiftLoaded: active.hasValue,
    error: register.error ?? active.error,
    otherCashierName: name ?? 'kasir lain',
  );
});
