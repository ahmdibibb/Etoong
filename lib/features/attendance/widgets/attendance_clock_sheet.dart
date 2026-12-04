import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_badge.dart';
import '../../pin/widgets/pin_pad.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';

// Bottom sheet PIN auth & absen masuk/pulang.
class AttendanceClockSheet extends ConsumerStatefulWidget {
  final Employee employee;
  final AttendanceRecord? todayRecord;
  final ValueChanged<AttendanceRecord> onSuccess;

  const AttendanceClockSheet({
    super.key,
    required this.employee,
    this.todayRecord,
    required this.onSuccess,
  });

  @override
  ConsumerState<AttendanceClockSheet> createState() =>
      _AttendanceClockSheetState();
}

class _AttendanceClockSheetState extends ConsumerState<AttendanceClockSheet> {
  bool _isLoading = false;
  String? _errorMessage;
  String? _statusMessage;

  bool get _isCompleted =>
      widget.todayRecord != null && widget.todayRecord!.isCheckedOut;

  bool get _isClockedIn =>
      widget.todayRecord != null && !widget.todayRecord!.isCheckedOut;

  String get _actionLabel => _isClockedIn ? 'Absen Pulang' : 'Absen Masuk';

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radius2xl),
        ),
      ),
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                ),
              ),
              const SizedBox(height: 18),
              _buildHeader(),
              const SizedBox(height: 20),
              if (_isCompleted) _buildCompletedInfo() else _buildPinSection(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final avatarColor = _getAvatarColor(widget.employee.name);
    final initials = _getInitials(widget.employee.name);
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: avatarColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: avatarColor.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: (textTheme.titleMedium ?? const TextStyle(fontSize: 16))
                .copyWith(fontWeight: FontWeight.w700, color: avatarColor),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.employee.name, style: textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                _isCompleted
                    ? 'Absensi hari ini sudah selesai'
                    : (_isClockedIn
                          ? 'Ketik PIN untuk konfirmasi jam pulang'
                          : 'Ketik PIN untuk konfirmasi jam masuk'),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (!_isCompleted) ...[
          const SizedBox(width: 8),
          AppBadge(
            label: _actionLabel.toUpperCase(),
            tone: _isClockedIn ? AppBadgeTone.info : AppBadgeTone.success,
          ),
        ],
      ],
    );
  }

  Widget _buildPinSection() {
    return PinPad(
      onPinSubmitted: _handlePinSubmit,
      isLoading: _isLoading,
      statusMessage: _statusMessage ?? _errorMessage,
      onStatusShown: () {
        if (mounted) {
          setState(() => _statusMessage = null);
        }
      },
    );
  }

  Widget _buildCompletedInfo() {
    final record = widget.todayRecord!;
    final jamMasuk = AppDateFormat.timeHm.format(record.clockIn);
    final jamPulang = AppDateFormat.timeHm.format(record.clockOut!);
    final duration = record.workDuration!;
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 42,
          ),
          const SizedBox(height: 10),
          Text('Absensi Hari Ini Lengkap', style: textTheme.titleMedium),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.login_rounded,
                  label: 'Jam Masuk',
                  value: '$jamMasuk WIB',
                  color: AppColors.onSuccessSurface,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.logout_rounded,
                  label: 'Jam Pulang',
                  value: '$jamPulang WIB',
                  color: AppColors.onInfoSurface,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.timer_outlined,
                  label: 'Total Kerja',
                  value: '${hours}j ${minutes}m',
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: (textTheme.bodySmall ?? const TextStyle(fontSize: 13))
                .copyWith(fontWeight: FontWeight.w700, color: color)
                .tnum,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePinSubmit(String pin) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final repository = ref.read(attendanceRepositoryProvider);
      final isClockingOut = _isClockedIn;
      final result = isClockingOut
          ? await repository.clockOut(widget.employee.id, pin)
          : await repository.clockIn(widget.employee.id, pin);

      if (!result.ok) {
        setState(() {
          _isLoading = false;
          _statusMessage = result.message;
        });
        return;
      }

      final record = result.record!;
      final action = isClockingOut ? 'pulang' : 'masuk';
      final successMsg = result.mustChangePin
          ? '${widget.employee.name} berhasil absen $action. '
                'Ganti PIN awal setelah ini.'
          : '${widget.employee.name} berhasil absen $action';

      AppLogger.info(successMsg, tag: 'AttendanceScreen');

      if (mounted) {
        widget.onSuccess(record);
        Navigator.of(context).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppColors.success,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(successMsg)),
              ],
            ),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error processing attendance',
        tag: 'AttendanceScreen',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = userMessage(e);
        });
      }
    }
  }

  Color _getAvatarColor(String name) {
    const colors = [
      AppColors.info,
      AppColors.success,
      AppColors.warning,
      AppColors.accent,
      AppColors.primarySoft,
      AppColors.primary,
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }
}
