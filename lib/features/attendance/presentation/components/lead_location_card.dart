import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/field_tracking_rules.dart';
import '../../application/providers/field_tracking_providers.dart';
import '../../application/tracking_controller.dart';
import '../../domain/entities/field_tracking.dart';
import '../../infrastructure/location/location_service.dart';
import '../attendance_actions.dart';
import 'field_map.dart';

/// A lead's location pin and field visit (rulebook §5.1.11).
///
/// * The pin (`latitude` / `longitude`) shows only when the org's View
///   Settings make the field visible — the API leaves hidden fields out, as
///   the webapp does ("Pinned · Open in Google Maps" / "Not pinned").
/// * "Pin to my location" sets it from the phone's GPS, only with a fix
///   accurate to 50 m and after the member confirms.
/// * "Check in here" is offered while the member is checked in for the day;
///   the server checks the lead has a pin and that they are within 200 m.
///
/// Hidden when neither applies (pin field hidden and role not tracked).
class LeadLocationCard extends ConsumerStatefulWidget {
  const LeadLocationCard({
    super.key,
    required this.leadId,
    required this.leadName,
    required this.row,
    required this.canEdit,
    required this.onSavePin,
  });

  final String leadId;
  final String leadName;

  /// The lead's raw API row.
  final Map<String, dynamic>? row;
  final bool canEdit;

  /// PATCHes `{latitude, longitude}` the record's usual way; true on success.
  final Future<bool> Function(double lat, double lng) onSavePin;

  @override
  ConsumerState<LeadLocationCard> createState() => _LeadLocationCardState();
}

class _LeadLocationCardState extends ConsumerState<LeadLocationCard> {
  bool _busy = false;

  static double? _num(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pinHere() => _run(() async {
        final LocationFix fix;
        try {
          fix = await ref
              .read(locationServiceProvider)
              .currentFix(window: const Duration(seconds: 8), goodEnoughM: 10);
        } on LocationUnavailable catch (e) {
          ref.read(toastProvider.notifier).showError(e.message);
          return;
        }
        if (!goodEnoughToPin(fix)) {
          ref
              .read(toastProvider.notifier)
              .showError('Your location is only accurate to '
                  '±${fix.accuracyM?.round() ?? '?'} m. Move to an open area '
                  'and try again.');
          return;
        }
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Pin this lead here?',
                style: AppText.custom(
                    size: 18,
                    weight: FontWeight.w700,
                    color: AppColors.textPrimary)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    "${widget.leadName}'s location will be set to where you "
                    'are now (±${fix.accuracyM!.round()} m). It is used for '
                    'field visits and nearby leads.',
                    style: AppText.custom(
                        size: 14,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
                SizedBox(height: 12.h),
                SizedBox(
                  width: double.maxFinite,
                  child: PlacesMap(
                    sites: const [],
                    leads: [
                      NearbyLead(
                          leadId: widget.leadId,
                          name: widget.leadName,
                          lat: fix.lat,
                          lng: fix.lng),
                    ],
                    leadRadiusM: fix.accuracyM!.round(),
                    height: 160.h,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(c).pop(false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.of(c).pop(true),
                  style:
                      FilledButton.styleFrom(backgroundColor: AppColors.navy),
                  child: const Text('Save pin')),
            ],
          ),
        );
        if (ok != true) return;
        await widget.onSavePin(fix.lat, fix.lng);
      });

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(trackingControllerProvider).valueOrNull;
    final tracked = status?.trackingEnabled ?? false;
    final row = widget.row;
    final hasField = row != null && row.containsKey('latitude');
    if (!tracked && !hasField) return const SizedBox.shrink();

    final lat = _num(row?['latitude']);
    final lng = _num(row?['longitude']);
    final pinned = lat != null && lng != null;
    final checkedIn = status?.checkedIn ?? false;
    final here = status?.openVisit?.leadId == widget.leadId;

    return Container(
      margin: EdgeInsets.only(top: 14.h),
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(PhosphorIconsRegular.mapPin,
                size: 18.r, color: AppColors.textLabel),
            SizedBox(width: 8.w),
            Expanded(
              child: Text('Location',
                  style: AppText.custom(
                      size: 15.5,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
            ),
            if (_busy) busySpinner(color: AppColors.navy),
          ]),
          if (hasField) ...[
            SizedBox(height: 10.h),
            Row(children: [
              Text('Location pin',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
              const Spacer(),
              if (pinned)
                InkWell(
                  onTap: () => openInMaps(lat, lng),
                  child: Text('Pinned · Open in Google Maps',
                      style: AppText.custom(
                          size: 13.5,
                          weight: FontWeight.w600,
                          color: routeVisitBlue)),
                )
              else
                Text('Not pinned',
                    style: AppText.custom(
                        size: 13.5,
                        weight: FontWeight.w600,
                        color: AppColors.textPlaceholder)),
            ]),
          ],
          SizedBox(height: 12.h),
          Wrap(spacing: 8.w, runSpacing: 8.h, children: [
            if (checkedIn && here)
              _button(
                  'Leave',
                  PhosphorIconsRegular.signOut,
                  () => _run(() async {
                        await performVisitCheckOut(ref);
                      })),
            if (checkedIn && !here && (pinned || !hasField))
              _button(
                  'Check in here',
                  PhosphorIconsRegular.flag,
                  () => _run(() async {
                        await performVisitCheckIn(context, ref,
                            leadId: widget.leadId, name: widget.leadName);
                      }),
                  primary: true),
            if (pinned)
              _button('Directions', PhosphorIconsRegular.navigationArrow,
                  () => openDirections(lat, lng)),
            if (hasField && widget.canEdit)
              _button(pinned ? 'Move pin to my location' : 'Pin to my location',
                  PhosphorIconsRegular.crosshair, _pinHere),
          ]),
          if (here) ...[
            SizedBox(height: 8.h),
            Text(
                "You're checked in here since "
                '${clockText(status!.openVisit!.checkedInAt.toLocal())}.',
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ],
        ],
      ),
    );
  }

  Widget _button(String label, IconData icon, VoidCallback onTap,
          {bool primary = false}) =>
      SizedBox(
        height: 38.h,
        child: primary
            ? FilledButton.icon(
                onPressed: _busy ? null : onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.r)),
                ),
                icon: Icon(icon, size: 16.r, color: AppColors.white),
                label: Text(label,
                    style: AppText.custom(
                        size: 13,
                        weight: FontWeight.w700,
                        color: AppColors.white)),
              )
            : OutlinedButton.icon(
                onPressed: _busy ? null : onTap,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.borderInput),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.r)),
                ),
                icon: Icon(icon, size: 16.r, color: AppColors.textPrimary),
                label: Text(label,
                    style: AppText.custom(
                        size: 13,
                        weight: FontWeight.w600,
                        color: AppColors.textPrimary)),
              ),
      );
}
