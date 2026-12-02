import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import 'attendance_day_controller.dart';

/// How a day ended up.
enum DayStatus { present, noCheckIn, nonWorking, incomplete, upcoming }

/// One day of attendance, as shown in history and its detail screen.
class DayRecord {
  const DayRecord(this.date, this.status, [this.sessions = const []]);
  final DateTime date;
  final DayStatus status;
  final List<AttendanceSession> sessions;

  DateTime? get start => sessions.isEmpty ? null : sessions.first.start;

  /// Null while the last session is still open.
  DateTime? get end => sessions.isEmpty ? null : sessions.last.end;
  bool get hasTime => sessions.isNotEmpty;

  Duration total(DateTime now) =>
      sessions.fold(Duration.zero, (t, s) => t + s.length(now));
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The record for [date]. Today comes from the in-memory [today] swipes.
///
/// UI only: there is no attendance API yet, so every past day is SAMPLE
/// data from [_sampleDay]. Replace this with the server's history when
/// attendance is integrated.
DayRecord attendanceRecordFor(DateTime date, AttendanceDay today) {
  final d = DateTime(date.year, date.month, date.day);
  if (sameDay(d, DateTime.now())) {
    return today.sessions.isEmpty
        ? DayRecord(d, DayStatus.upcoming)
        : DayRecord(d, DayStatus.present, today.sessions);
  }
  return _sampleDay(d);
}

/// SAMPLE ONLY — a stable made-up day so the layout can be reviewed. Sunday
/// is the non-working day (working hours are Mon–Sat).
DayRecord _sampleDay(DateTime d) {
  if (d.weekday == DateTime.sunday) return DayRecord(d, DayStatus.nonWorking);
  final seed = d.year * 400 + d.month * 31 + d.day;
  if (seed % 9 == 0) return DayRecord(d, DayStatus.noCheckIn);
  final start = DateTime(d.year, d.month, d.day, 9, 10 + seed % 26);
  final end = DateTime(d.year, d.month, d.day, 18, 20 + (seed * 7) % 36);
  return DayRecord(d, DayStatus.present, [AttendanceSession(start, end)]);
}

/// Chip label and colours for a [DayStatus].
(String, Color, Color) dayStatusChip(DayStatus s) => switch (s) {
      DayStatus.present => (
          'Present',
          const Color(0xFF3E8E4A),
          const Color(0xFFE8F3EA)
        ),
      DayStatus.noCheckIn => (
          'No check-in',
          AppColors.textLabel,
          AppColors.bgChipGrey
        ),
      DayStatus.nonWorking => (
          'Non-working day',
          AppColors.textPlaceholder,
          AppColors.bgPage
        ),
      DayStatus.incomplete => (
          'Incomplete',
          const Color(0xFFB4690E),
          const Color(0xFFFDF2E6)
        ),
      DayStatus.upcoming => (
          'Not yet',
          AppColors.textLabel,
          AppColors.bgChipGrey
        ),
    };

/// "9:22 AM" — the attendance designs use 12-hour time.
String attendanceClock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "0h 05m".
String attendanceHm(Duration d) =>
    '${d.inHours}h ${(d.inMinutes % 60).toString().padLeft(2, '0')}m';
