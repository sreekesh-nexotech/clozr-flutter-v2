import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../application/team_rules.dart';
import '../components/field_map.dart';
import 'team_parts.dart';

double _hue(GroupTone t) => switch (t) {
      GroupTone.green => BitmapDescriptor.hueGreen,
      GroupTone.amber => BitmapDescriptor.hueOrange,
      GroupTone.blue => BitmapDescriptor.hueAzure,
      GroupTone.red => BitmapDescriptor.hueRed,
      GroupTone.grey => BitmapDescriptor.hueViolet,
    };

/// Today's team map (webapp W2): a pin at each member's last known position,
/// coloured by status; tapping the pin's card opens their day. Members with
/// no position today are listed under the map.
class TeamMapView extends ConsumerWidget {
  const TeamMapView({super.key, required this.rows, required this.onOpen});

  final List<TeamRowView> rows;
  final ValueChanged<TeamRowView> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onMap = rows.where((r) => r.position != null).toList();
    final off = rows.where((r) => r.position == null).toList();
    final available = ref.watch(mapsAvailableProvider).valueOrNull ?? false;
    final h = 360.h;

    final Widget map;
    if (!available || onMap.isEmpty) {
      map = Container(
        height: onMap.isEmpty ? 140.h : h,
        alignment: Alignment.center,
        padding: EdgeInsets.all(20.r),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: AppColors.borderCardSoft),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(PhosphorIconsRegular.mapTrifold,
              size: 30.r, color: AppColors.textPlaceholder),
          SizedBox(height: 8.h),
          Text(
              onMap.isEmpty
                  ? 'No one has a location yet today.'
                  : 'Map unavailable on this build. Use the list instead.',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 13.5,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted)),
        ]),
      );
    } else {
      final points = [for (final r in onMap) r.position!];
      final bounds = boundsOf(points);
      map = ClipRRect(
        borderRadius: BorderRadius.circular(16.r),
        child: SizedBox(
          height: h,
          child: GoogleMap(
            initialCameraPosition: CameraPosition(
                target: LatLng(points.first.lat, points.first.lng), zoom: 12),
            markers: {
              for (final r in onMap)
                Marker(
                  markerId: MarkerId(r.id),
                  position: LatLng(r.position!.lat, r.position!.lng),
                  icon: BitmapDescriptor.defaultMarkerWithHue(_hue(r.tone)),
                  infoWindow: InfoWindow(
                    title: r.name,
                    snippet: [r.statusLabel, r.ago, r.visitNow]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    onTap: () => onOpen(r),
                  ),
                ),
            },
            mapToolbarEnabled: false,
            zoomControlsEnabled: false,
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
            },
            onMapCreated: (c) {
              if (bounds == null || points.length < 2) return;
              WidgetsBinding.instance.addPostFrameCallback((_) =>
                  c.moveCamera(CameraUpdate.newLatLngBounds(bounds, 48)));
            },
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        map,
        if (onMap.isNotEmpty && available) ...[
          SizedBox(height: 6.h),
          Text('Tap a pin, then its card, to open the day.',
              style: AppText.custom(
                  size: 12,
                  weight: FontWeight.w500,
                  color: AppColors.textPlaceholder)),
        ],
        if (off.isNotEmpty) ...[
          SizedBox(height: 14.h),
          Text('Not on the map (${off.length})',
              style: AppText.custom(
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          SizedBox(height: 8.h),
          Container(
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: AppColors.borderCardSoft),
            ),
            child: Column(children: [
              for (var i = 0; i < off.length; i++)
                InkWell(
                  onTap: () => onOpen(off[i]),
                  child: Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
                    decoration: BoxDecoration(
                      border: i == off.length - 1
                          ? null
                          : const Border(
                              bottom: BorderSide(color: AppColors.borderLight)),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Text(off[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.custom(
                                size: 14,
                                weight: FontWeight.w600,
                                color: AppColors.textPrimary)),
                      ),
                      GroupBadge(group: off[i].group),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
      ],
    );
  }
}
