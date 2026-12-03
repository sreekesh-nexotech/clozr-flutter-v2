import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/network/network_providers.dart';
import '../../shell/application/providers/shell_providers.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import '../domain/entities/field_tracking.dart';
import '../infrastructure/location/location_service.dart';

/// The user-facing check-in / check-out / visit flows, shared by CRM Home,
/// My Attendance, Nearby places, lead detail and the reminder notification.
/// Each takes a fresh GPS fix, calls the server and explains any refusal in a
/// toast. Returns whether it went through.

void _toastError(WidgetRef ref, String text) =>
    ref.read(toastProvider.notifier).showError(text);

/// Shows the server refusal in our own words and keeps the shell's generic
/// toast from repeating it.
void _handled(WidgetRef ref, AppError e) =>
    ref.read(apiServiceProvider).handled(e);

Future<LocationFix?> _fix(BuildContext context, WidgetRef ref) async {
  try {
    return await ref.read(locationServiceProvider).currentFix();
  } on LocationUnavailable catch (e) {
    if (!context.mounted) return null;
    if (e.access == LocationAccess.deniedForever ||
        e.access == LocationAccess.serviceOff) {
      await _offerSettings(context, ref, e);
    } else {
      _toastError(ref, e.message);
    }
    return null;
  }
}

Future<void> _offerSettings(
    BuildContext context, WidgetRef ref, LocationUnavailable e) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(
          e.access == LocationAccess.serviceOff
              ? 'Location is off'
              : 'Location is blocked',
          style: AppText.custom(
              size: 18, weight: FontWeight.w700, color: AppColors.textPrimary)),
      content: Text(e.message,
          style: AppText.custom(
              size: 14, weight: FontWeight.w500, color: AppColors.textMuted)),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Not now')),
        TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Open settings')),
      ],
    ),
  );
  if (open != true) return;
  final loc = ref.read(locationServiceProvider);
  if (e.access == LocationAccess.serviceOff) {
    await loc.openLocationSettings();
  } else {
    await loc.openAppSettings();
  }
}

Future<bool> performCheckIn(BuildContext context, WidgetRef ref) async {
  final fix = await _fix(context, ref);
  if (fix == null) return false;
  try {
    await ref.read(trackingControllerProvider.notifier).checkIn(fix);
    return true;
  } on AppError catch (e) {
    _handled(ref, e);
    if (checkInRefusal(e) == CheckInRefusal.alreadyCheckedIn) {
      // Opened on another phone or a stale screen: just catch up.
      await ref.read(trackingControllerProvider.notifier).refresh();
      return true;
    }
    _toastError(ref, checkInErrorText(e));
    return false;
  }
}

/// Check-out works without a location (a phone with GPS off can still check
/// out); a fix is sent when one is at hand.
Future<bool> performCheckOut(WidgetRef ref) async {
  final fix = await ref.read(locationServiceProvider).fixIfAvailable();
  try {
    await ref.read(trackingControllerProvider.notifier).checkOut(fix);
    ref
        .read(toastProvider.notifier)
        .show('Checked out. Location sharing is off.');
    return true;
  } on AppError catch (e) {
    _handled(ref, e);
    if (e.statusCode == 409) {
      await ref.read(trackingControllerProvider.notifier).refresh();
      return true;
    }
    _toastError(ref, e.bareMessage);
    return false;
  }
}

/// Exactly one of [siteId] / [leadId]. The server checks the distance.
Future<bool> performVisitCheckIn(BuildContext context, WidgetRef ref,
    {String? siteId, String? leadId, required String name}) async {
  final fix = await _fix(context, ref);
  if (fix == null) return false;
  try {
    await ref
        .read(trackingControllerProvider.notifier)
        .visitCheckIn(fix, siteId: siteId, leadId: leadId);
    ref.read(toastProvider.notifier).show('Checked in at $name');
    return true;
  } on AppError catch (e) {
    _handled(ref, e);
    _toastError(ref, visitErrorText(e));
    return false;
  }
}

Future<bool> performVisitCheckOut(WidgetRef ref) async {
  final fix = await ref.read(locationServiceProvider).fixIfAvailable();
  try {
    final v =
        await ref.read(trackingControllerProvider.notifier).visitCheckOut(fix);
    ref.read(toastProvider.notifier).show('Left ${v.targetName}');
    return true;
  } on AppError catch (e) {
    _handled(ref, e);
    if (e.statusCode == 409) {
      await ref.read(trackingControllerProvider.notifier).refresh();
      return true;
    }
    _toastError(ref, e.bareMessage);
    return false;
  }
}

/// A small spinner for buttons that are waiting on GPS + the server.
Widget busySpinner({Color color = AppColors.white}) => SizedBox(
      width: 16.r,
      height: 16.r,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
