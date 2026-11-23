import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';
import '../../pin/widgets/pin_pad.dart';
import '../../../utils/date_format.dart';

// ══════════════════════════════════════════════════════
// BOTTOM SHEET WIDGET: PIN AUTH & CLOCK IN/OUT
// ══════════════════════════════════════════════════════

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

  Color get _actionColor =>
      _isClockedIn ? const Color(0xFF0284C7) : const Color(0xFF16A34A);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
              // Handle pill
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              const SizedBox(height: 18),

              // Employee Identity & Action Header
              _buildHeader(),

              const SizedBox(height: 20),

              // PIN Keypad or Completed Summary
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
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: avatarColor,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.employee.name,
                style: GoogleFonts.inter(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isCompleted
                    ? 'Absensi hari ini sudah selesai'
                    : (_isClockedIn
                          ? 'Ketik PIN untuk konfirmasi jam pulang'
                          : 'Ketik PIN untuk konfirmasi jam masuk'),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        if (!_isCompleted)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _actionColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _actionColor.withValues(alpha: 0.25)),
            ),
            child: Text(
              _actionLabel.toUpperCase(),
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _actionColor,
                letterSpacing: 0.4,
              ),
            ),
          ),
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

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF16A34A),
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            'Absensi Hari Ini Lengkap',
            style: GoogleFonts.inter(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.login_rounded,
                  label: 'Jam Masuk',
                  value: '$jamMasuk WIB',
                  color: const Color(0xFF16A34A),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.logout_rounded,
                  label: 'Jam Pulang',
                  value: '$jamPulang WIB',
                  color: const Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.timer_outlined,
                  label: 'Total Kerja',
                  value: '${hours}j ${minutes}m',
                  color: const Color(0xFF0F172A),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  // ── Action Handler ──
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
                const Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(successMsg)),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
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
      Color(0xFF0284C7),
      Color(0xFF16A34A),
      Color(0xFFD97706),
      Color(0xFF7C3AED),
      Color(0xFF0F766E),
      Color(0xFFEA580C),
      Color(0xFF4338CA),
      Color(0xFF0891B2),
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
