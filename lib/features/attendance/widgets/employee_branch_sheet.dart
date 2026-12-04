import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../../../providers/branch_provider.dart';
import '../models/employee.dart';
import '../models/employee_branch.dart';
import '../providers/attendance_providers.dart';

/// Kelola cabang tempat satu karyawan boleh absen.
///
/// Home branch selalu aktif dan ditandai; server menolak penonaktifannya.
class EmployeeBranchSheet extends ConsumerStatefulWidget {
  const EmployeeBranchSheet({
    super.key,
    required this.employee,
    this.onUpdated,
  });

  final Employee employee;
  final VoidCallback? onUpdated;

  @override
  ConsumerState<EmployeeBranchSheet> createState() =>
      _EmployeeBranchSheetState();
}

class _EmployeeBranchSheetState extends ConsumerState<EmployeeBranchSheet> {
  List<EmployeeBranch>? _assignments;
  String? _error;
  bool _isLoading = true;
  String? _pendingStoreId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repository = ref.read(attendanceRepositoryProvider);
      final assignments = await repository.getEmployeeBranches(
        widget.employee.id,
      );
      if (!mounted) return;
      setState(() {
        _assignments = assignments;
        _isLoading = false;
      });
    } catch (error, stackTrace) {
      AppLogger.error(
        'Error loading employee branches',
        tag: 'EmployeeBranchSheet',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _error = 'Daftar cabang belum dapat dimuat.';
        _isLoading = false;
      });
    }
  }

  Future<void> _toggle(String storeId, bool nextValue) async {
    setState(() => _pendingStoreId = storeId);
    try {
      final repository = ref.read(attendanceRepositoryProvider);
      await repository.setEmployeeBranch(
        employeeId: widget.employee.id,
        storeId: storeId,
        isActive: nextValue,
      );
      widget.onUpdated?.call();
      await _load();
      if (mounted) setState(() => _pendingStoreId = null);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Error toggling employee branch',
        tag: 'EmployeeBranchSheet',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() => _pendingStoreId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final branches = ref.watch(branchesProvider).value ?? const [];
    final assignments = _assignments ?? const <EmployeeBranch>[];
    final byStore = {for (final item in assignments) item.storeId: item};

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radius2xl),
        ),
      ),
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.of(context).padding.bottom + AppTheme.spacingMd,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Cabang ${widget.employee.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Karyawan hanya bisa absen di cabang yang aktif. '
                'Cabang utama tidak dapat dinonaktifkan.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                )
              else if (branches.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Belum ada cabang yang dapat dikelola.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: branches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final branch = branches[index];
                      final assignment = byStore[branch.id];
                      final isHome = branch.id == widget.employee.storeId;
                      final isActive = assignment?.isActive ?? false;
                      final isBusy = _pendingStoreId == branch.id;

                      return Container(
                        key: ValueKey('employee-branch-${branch.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusLg,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    branch.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    isHome
                                        ? 'Cabang utama'
                                        : (isActive ? 'Aktif' : 'Tidak aktif'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isActive
                                          ? AppColors.success
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isBusy)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              Switch(
                                value: isActive,
                                onChanged: isHome
                                    ? null
                                    : (value) => _toggle(branch.id, value),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
