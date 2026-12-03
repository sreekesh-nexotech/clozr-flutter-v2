import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/segmented_control.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import '../domain/entities/field_tracking.dart';
import 'attendance_actions.dart';
import 'components/field_map.dart';

/// Nearby places: the field sites admins set up on the web and the leads that
/// have their own location pin, nearest first (`me/nearby/`). The member
/// checks in at one when standing inside its circle — the server measures the
/// distance from a fresh GPS fix and says how far off they are when outside.
///
/// Only while checked in for the day.
class NearbyPlacesScreen extends ConsumerStatefulWidget {
  const NearbyPlacesScreen({super.key});

  @override
  ConsumerState<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

const _blue = Color(0xFF1250D7);
const _blueTint = Color(0xFFE9F0FF);
const _green = Color(0xFF1B7A4A);
const _greenTint = Color(0xFFE7F4EC);

enum _Kind { all, sites, leads }

class _NearbyPlacesScreenState extends ConsumerState<NearbyPlacesScreen> {
  _Kind _kind = _Kind.all;
  bool _map = false;

  /// The place being checked in at / left (shows a spinner on its row).
  String? _busy;

  Future<void> _checkIn(
      {String? siteId, String? leadId, required String name}) async {
    setState(() => _busy = siteId ?? leadId);
    try {
      final ok = await performVisitCheckIn(context, ref,
          siteId: siteId, leadId: leadId, name: name);
      if (ok) ref.invalidate(nearbyPlacesProvider);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _leave(String id) async {
    setState(() => _busy = id);
    try {
      await performVisitCheckOut(ref);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(trackingControllerProvider).valueOrNull;
    final checkedIn = status?.checkedIn ?? false;
    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, checkedIn),
            Expanded(
              child: !checkedIn
                  ? _notCheckedIn(context)
                  : ref.watch(nearbyPlacesProvider).when(
                        skipLoadingOnRefresh: true,
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) => ErrorState.forError(
                            e is AppError
                                ? e
                                : const AppError(
                                    type: AppErrorType.unknown,
                                    message:
                                        'Something went wrong. Please try again.'),
                            onRetry: () =>
                                ref.invalidate(nearbyPlacesProvider)),
                        data: (places) => _body(places, status!),
                      ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool checkedIn) => Container(
        color: AppColors.white,
        padding: EdgeInsets.fromLTRB(6.w, 8.h, 16.w, 10.h),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => context.canPop() ? context.pop() : null,
                  icon: Icon(PhosphorIconsRegular.caretLeft,
                      size: 24.r, color: AppColors.textPrimary),
                  tooltip: 'Back',
                ),
                SizedBox(width: 4.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Nearby places',
                          style: AppText.custom(
                              size: 19,
                              weight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.2)),
                      Text('Check in where you are',
                          style: AppText.custom(
                              size: 12.5,
                              weight: FontWeight.w500,
                              color: AppColors.textMuted)),
                    ],
                  ),
                ),
                if (checkedIn)
                  IconButton(
                    tooltip: _map ? 'Show list' : 'Show map',
                    onPressed: () => setState(() => _map = !_map),
                    icon: Icon(
                        _map
                            ? PhosphorIconsRegular.listBullets
                            : PhosphorIconsRegular.mapTrifold,
                        size: 22.r,
                        color: AppColors.textPrimary),
                  ),
              ],
            ),
            if (checkedIn) ...[
              SizedBox(height: 8.h),
              Padding(
                padding: EdgeInsets.only(left: 10.w),
                child: SegmentedControl(
                  options: const ['All', 'Sites', 'Leads'],
                  selectedIndex: _kind.index,
                  onChanged: (i) => setState(() => _kind = _Kind.values[i]),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _notCheckedIn(BuildContext context) => ListView(
        padding: EdgeInsets.all(24.r),
        children: [
          SizedBox(height: 40.h),
          Icon(PhosphorIconsRegular.mapPinLine,
              size: 36.r, color: AppColors.textPlaceholder),
          SizedBox(height: 12.h),
          Text('Check in for the day first',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 17,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          SizedBox(height: 6.h),
          Text('Places near you show here once you are checked in.',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 13.5,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted)),
          SizedBox(height: 16.h),
          Center(
            child: FilledButton(
              onPressed: () => context.pushReplacement(Routes.myAttendance),
              style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
              child: const Text('Go to My Attendance'),
            ),
          ),
        ],
      );

  Widget _body(NearbyPlaces places, TrackingStatus status) {
    final sites = _kind == _Kind.leads ? const <FieldSite>[] : places.sites;
    final leads = _kind == _Kind.sites ? const <NearbyLead>[] : places.leads;
    final visit = status.openVisit;

    if (_map) {
      return Padding(
        padding: EdgeInsets.all(12.r),
        child: PlacesMap(
          sites: sites,
          leads: leads,
          origin: places.origin,
          height: double.infinity,
          leadRadiusM: status.config.leadVisitRadiusM,
          onSite: (s) => _checkIn(siteId: s.siteId, name: s.name),
          onLead: (l) => _checkIn(leadId: l.leadId, name: l.name),
        ),
      );
    }

    // Sites and leads in one list, nearest first.
    final rows = <({int distance, Widget row})>[
      for (final s in sites)
        (
          distance: s.distanceM ?? 0,
          row: _PlaceRow(
            icon: PhosphorIconsRegular.buildings,
            name: s.name,
            subtitle: ['Site', if (s.address.isNotEmpty) s.address].join(' · '),
            distanceM: s.distanceM ?? 0,
            visitedToday: s.visitedToday,
            here: visit?.siteId == s.siteId,
            busy: _busy == s.siteId,
            onCheckIn: () => _checkIn(siteId: s.siteId, name: s.name),
            onLeave: () => _leave(s.siteId),
            onDirections: () => openDirections(s.lat, s.lng),
          ),
        ),
      for (final l in leads)
        (
          distance: l.distanceM,
          row: _PlaceRow(
            icon: PhosphorIconsRegular.user,
            name: l.name,
            subtitle: [
              'Lead',
              if (l.statusName.isNotEmpty) l.statusName,
              if (l.address.isNotEmpty)
                l.address
              else if (l.organizationName.isNotEmpty)
                l.organizationName,
            ].join(' · '),
            distanceM: l.distanceM,
            visitedToday: l.visitedToday,
            here: visit?.leadId == l.leadId,
            busy: _busy == l.leadId,
            onCheckIn: () => _checkIn(leadId: l.leadId, name: l.name),
            onLeave: () => _leave(l.leadId),
            onDirections: () => openDirections(l.lat, l.lng),
            onOpen: () => context.push('${Routes.leadDetail}?id=${l.leadId}'),
          ),
        ),
    ]..sort((a, b) => a.distance.compareTo(b.distance));

    return RefreshIndicator(
      onRefresh: () => ref.refresh(nearbyPlacesProvider.future),
      child: ListView(
        padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 24.h),
        children: [
          if (visit != null) ...[
            _hereBanner(visit),
            SizedBox(height: 10.h),
          ],
          if (rows.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 48.h, horizontal: 16.w),
              child: Text(
                  'No places within ${formatDistance(places.radiusM)}. '
                  'Sites are added by your admin on the web; leads show '
                  'here once they have a location pin.',
                  textAlign: TextAlign.center,
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: AppColors.borderCardSoft),
              ),
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i].row,
                  if (i < rows.length - 1)
                    const Divider(height: 1, color: AppColors.borderLight),
                ],
              ]),
            ),
          SizedBox(height: 12.h),
          Text(
              'Check in when you are at the place. Your position is checked '
              'against its pin.',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 12,
                  weight: FontWeight.w500,
                  color: AppColors.textPlaceholder)),
        ],
      ),
    );
  }

  Widget _hereBanner(Visit v) => Container(
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: _blueTint,
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Row(children: [
          Icon(PhosphorIconsFill.flag, size: 18.r, color: _blue),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
                'At ${v.targetName} since ${clockText(v.checkedInAt.toLocal())}',
                style: AppText.custom(
                    size: 13.5, weight: FontWeight.w600, color: _blue)),
          ),
        ]),
      );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.icon,
    required this.name,
    required this.subtitle,
    required this.distanceM,
    required this.visitedToday,
    required this.here,
    required this.busy,
    required this.onCheckIn,
    required this.onLeave,
    required this.onDirections,
    this.onOpen,
  });

  final IconData icon;
  final String name;
  final String subtitle;
  final int distanceM;
  final bool visitedToday;
  final bool here;
  final bool busy;
  final VoidCallback onCheckIn;
  final VoidCallback onLeave;
  final VoidCallback onDirections;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 12.w, 12.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36.r,
                  height: 36.r,
                  decoration: BoxDecoration(
                      color: _blueTint,
                      borderRadius: BorderRadius.circular(10.r)),
                  child: Icon(icon, size: 18.r, color: _blue),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                      SizedBox(height: 2.h),
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.custom(
                              size: 12.5,
                              weight: FontWeight.w500,
                              color: AppColors.textMuted)),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatDistance(distanceM),
                        style: AppText.custom(
                            size: 14,
                            weight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                    if (visitedToday && !here)
                      Padding(
                        padding: EdgeInsets.only(top: 4.h),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: 7.w, vertical: 2.h),
                          decoration: BoxDecoration(
                              color: _greenTint,
                              borderRadius: BorderRadius.circular(999)),
                          child: Text('Visited today',
                              style: AppText.custom(
                                  size: 11,
                                  weight: FontWeight.w700,
                                  color: _green)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 10.h),
            Row(
              children: [
                SizedBox(width: 46.w),
                Expanded(
                  child: SizedBox(
                    height: 38.h,
                    child: here
                        ? OutlinedButton(
                            onPressed: busy ? null : onLeave,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(
                                  color: AppColors.borderInput),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10.r)),
                            ),
                            child: busy
                                ? busySpinner(color: AppColors.navy)
                                : Text("You're here · Leave",
                                    style: AppText.custom(
                                        size: 13.5,
                                        weight: FontWeight.w700,
                                        color: AppColors.textPrimary)),
                          )
                        : FilledButton(
                            onPressed: busy ? null : onCheckIn,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.navy,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10.r)),
                            ),
                            child: busy
                                ? busySpinner()
                                : Text('Check in here',
                                    style: AppText.custom(
                                        size: 13.5,
                                        weight: FontWeight.w700,
                                        color: AppColors.white)),
                          ),
                  ),
                ),
                SizedBox(width: 8.w),
                SizedBox(
                  height: 38.h,
                  child: OutlinedButton.icon(
                    onPressed: onDirections,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.borderInput),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10.r)),
                    ),
                    icon: Icon(PhosphorIconsRegular.navigationArrow,
                        size: 16.r, color: AppColors.textPrimary),
                    label: Text('Directions',
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
