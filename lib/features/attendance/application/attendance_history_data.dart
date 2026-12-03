import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../domain/entities/field_tracking.dart';

/// Chip label and colours for a server day status (webapp Field Pulse
/// `status.ts`: present green, incomplete amber, no check-in red, off grey).
(String, Color, Color) dayStatusChip(DayStatus s, {bool today = false}) =>
    switch (s) {
      DayStatus.present => (
          today ? 'Present · Today' : 'Present',
          const Color(0xFF1B7A4A),
          const Color(0xFFE7F4EC)
        ),
      DayStatus.incomplete => (
          'Incomplete',
          const Color(0xFFB4690E),
          const Color(0xFFFCF0DC)
        ),
      DayStatus.noCheckIn => (
          'No check-in',
          AppColors.textLabel,
          AppColors.white
        ),
      DayStatus.nonWorking => (
          'Non-working day',
          AppColors.textLabel,
          AppColors.white
        ),
      DayStatus.notYet => (
          'Not checked in',
          AppColors.textLabel,
          AppColors.bgChipGrey
        ),
      DayStatus.beforeTracking => (
          'Not tracked yet',
          AppColors.textPlaceholder,
          AppColors.white
        ),
      DayStatus.future => (
          'Upcoming',
          AppColors.textPlaceholder,
          AppColors.white
        ),
    };

/// Whether the chip is drawn as an outline (grey statuses) rather than a fill.
bool dayStatusOutlined(DayStatus s) => switch (s) {
      DayStatus.noCheckIn ||
      DayStatus.nonWorking ||
      DayStatus.beforeTracking ||
      DayStatus.future =>
        true,
      _ => false,
    };

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
