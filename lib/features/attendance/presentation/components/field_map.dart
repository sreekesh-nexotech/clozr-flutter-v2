import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../domain/entities/field_tracking.dart';

/// Whether a Google Maps key was built into this install (`clozr/maps`
/// channel). False in tests and on any error: the maps then show a
/// placeholder with an "Open in Google Maps" link instead of a blank map —
/// and on iOS the SDK must never be touched without a key.
final mapsAvailableProvider = FutureProvider<bool>((ref) async {
  if (kIsWeb) return false;
  try {
    return await const MethodChannel('clozr/maps')
            .invokeMethod<bool>('hasKey') ??
        false;
  } catch (_) {
    return false;
  }
});

/// Opens a point in Google Maps (app if installed, else the browser).
Future<void> openInMaps(double lat, double lng) async {
  final uri =
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Turn-by-turn directions to a point, handed to Google Maps.
Future<void> openDirections(double lat, double lng) async {
  final nav = Uri.parse(defaultTargetPlatform == TargetPlatform.iOS
      ? 'comgooglemaps://?daddr=$lat,$lng&directionsmode=driving'
      : 'google.navigation:q=$lat,$lng');
  try {
    if (await canLaunchUrl(nav) &&
        await launchUrl(nav, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {}
  await launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
      mode: LaunchMode.externalApplication);
}

const routeGreen = Color(0xFF1B9C5D);
const routeVisitBlue = Color(0xFF1250D7);
const routeGapAmber = Color(0xFFE8920C);

LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

/// The day's route as the manager sees it: one solid polyline per run (never
/// joined), dashed amber "no location" connectors, a green check-in, navy
/// check-outs (hollow where a break followed), and blue visit pins.
class FieldRouteMap extends ConsumerWidget {
  const FieldRouteMap({super.key, required this.day, this.height, this.live});

  final DayDetail day;
  final double? height;

  /// Where the phone is now (today only).
  final GeoPoint? live;

  List<GeoPoint> get _allPoints => [
        for (final run in day.route) ...run,
        for (final g in day.gaps) ...[g.from, g.to],
        for (final e in day.timeline)
          if (e.lat != null && e.lng != null) (lat: e.lat!, lng: e.lng!),
        if (live != null) live!,
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = height ?? 170.h;
    final points = _allPoints;
    if (points.isEmpty) {
      return _MapPanel(
          height: h,
          icon: PhosphorIconsRegular.mapTrifold,
          text: 'Your route appears here after you check in.');
    }
    final available = ref.watch(mapsAvailableProvider).valueOrNull ?? false;
    if (!available) {
      final last = points.last;
      return _MapPanel(
        height: h,
        icon: PhosphorIconsRegular.mapTrifold,
        text: 'Map unavailable on this build.',
        action: 'Open in Google Maps',
        onAction: () => openInMaps(last.lat, last.lng),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14.r),
      child: SizedBox(
        height: h,
        child: _RouteGoogleMap(day: day, live: live, points: points),
      ),
    );
  }
}

class _RouteGoogleMap extends StatefulWidget {
  const _RouteGoogleMap(
      {required this.day, required this.live, required this.points});
  final DayDetail day;
  final GeoPoint? live;
  final List<GeoPoint> points;

  @override
  State<_RouteGoogleMap> createState() => _RouteGoogleMapState();
}

class _RouteGoogleMapState extends State<_RouteGoogleMap> {
  GoogleMapController? _map;

  @override
  void didUpdateWidget(covariant _RouteGoogleMap old) {
    super.didUpdateWidget(old);
    if (old.points.length != widget.points.length) _fit();
  }

  @override
  void dispose() {
    _map?.dispose();
    super.dispose();
  }

  void _fit() {
    final map = _map;
    if (map == null) return;
    final b = boundsOf(widget.points);
    map.moveCamera(b == null
        ? CameraUpdate.newLatLngZoom(_ll(widget.points.first), 15)
        : CameraUpdate.newLatLngBounds(b, 36));
  }

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final polylines = <Polyline>{
      for (var i = 0; i < day.route.length; i++)
        Polyline(
          polylineId: PolylineId('run$i'),
          points: [for (final p in day.route[i]) _ll(p)],
          color: AppColors.navy.withOpacity(0.88),
          width: 4,
        ),
      for (var i = 0; i < day.gaps.length; i++)
        Polyline(
          polylineId: PolylineId('gap$i'),
          points: [_ll(day.gaps[i].from), _ll(day.gaps[i].to)],
          color: routeGapAmber,
          width: 3,
          patterns: [PatternItem.dash(12), PatternItem.gap(8)],
        ),
    };
    var n = 0;
    final markers = <Marker>{
      for (final e in day.timeline)
        if ((e.type == 'check_in' || e.type == 'check_out') &&
            e.lat != null &&
            e.lng != null)
          Marker(
            markerId: MarkerId('${e.type}${n++}'),
            position: LatLng(e.lat!, e.lng!),
            icon: BitmapDescriptor.defaultMarkerWithHue(e.type == 'check_in'
                ? BitmapDescriptor.hueGreen
                : BitmapDescriptor.hueViolet),
            infoWindow: InfoWindow(
                title: e.type == 'check_in' ? 'Checked in' : 'Checked out',
                snippet: e.place.isEmpty ? null : e.place),
          ),
      for (final v in day.visits)
        if (v.targetLat != null && v.targetLng != null)
          Marker(
            markerId: MarkerId('visit${v.visitId}'),
            position: LatLng(v.targetLat!, v.targetLng!),
            icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueAzure),
            infoWindow: InfoWindow(title: v.targetName),
          ),
      if (widget.live != null)
        Marker(
          markerId: const MarkerId('live'),
          position: _ll(widget.live!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: 'Now'),
        ),
    };
    return GoogleMap(
      initialCameraPosition:
          CameraPosition(target: _ll(widget.points.first), zoom: 13),
      polylines: polylines,
      markers: markers,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      compassEnabled: false,
      // Inside a scrolling page: the map takes pan/zoom gestures itself.
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      onMapCreated: (c) {
        _map = c;
        // Bounds need a laid-out map.
        WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      },
    );
  }
}

/// A box around [points], or null when they are all one spot.
LatLngBounds? boundsOf(List<GeoPoint> points) {
  if (points.isEmpty) return null;
  var s = points.first.lat, n = s, w = points.first.lng, e = w;
  for (final p in points) {
    if (p.lat < s) s = p.lat;
    if (p.lat > n) n = p.lat;
    if (p.lng < w) w = p.lng;
    if (p.lng > e) e = p.lng;
  }
  if (n - s < 1e-5 && e - w < 1e-5) return null;
  return LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e));
}

/// The grey panel shown instead of a map.
class _MapPanel extends StatelessWidget {
  const _MapPanel(
      {required this.height,
      required this.icon,
      required this.text,
      this.action,
      this.onAction});
  final double height;
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.bgScreen,
          borderRadius: BorderRadius.circular(14.r),
        ),
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24.r, color: AppColors.textPlaceholder),
            SizedBox(height: 8.h),
            Text(text,
                textAlign: TextAlign.center,
                style: AppText.custom(
                    size: 13,
                    weight: FontWeight.w500,
                    color: AppColors.textPlaceholder)),
            if (action != null) ...[
              SizedBox(height: 6.h),
              TextButton(
                onPressed: onAction,
                child: Text(action!,
                    style: AppText.custom(
                        size: 13.5,
                        weight: FontWeight.w700,
                        color: routeVisitBlue)),
              ),
            ],
          ],
        ),
      );
}

/// A single place with its check-in circle (the nearby map / a lead pin).
class PlacesMap extends ConsumerWidget {
  const PlacesMap({
    super.key,
    required this.sites,
    required this.leads,
    this.origin,
    this.height,
    this.onSite,
    this.onLead,
    this.leadRadiusM = 200,
  });

  final List<FieldSite> sites;
  final List<NearbyLead> leads;
  final GeoPoint? origin;
  final double? height;
  final ValueChanged<FieldSite>? onSite;
  final ValueChanged<NearbyLead>? onLead;
  final int leadRadiusM;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = height ?? 320.h;
    final available = ref.watch(mapsAvailableProvider).valueOrNull ?? false;
    final points = <GeoPoint>[
      if (origin != null) origin!,
      for (final s in sites) (lat: s.lat, lng: s.lng),
      for (final l in leads) (lat: l.lat, lng: l.lng),
    ];
    if (!available || points.isEmpty) {
      return _MapPanel(
        height: h,
        icon: PhosphorIconsRegular.mapTrifold,
        text: points.isEmpty
            ? 'No places near you.'
            : 'Map unavailable on this build. Use the list instead.',
      );
    }
    final markers = <Marker>{
      for (final s in sites)
        Marker(
          markerId: MarkerId('s${s.siteId}'),
          position: LatLng(s.lat, s.lng),
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
          infoWindow: InfoWindow(
              title: s.name,
              snippet: 'Site · tap to check in',
              onTap: onSite == null ? null : () => onSite!(s)),
        ),
      for (final l in leads)
        Marker(
          markerId: MarkerId('l${l.leadId}'),
          position: LatLng(l.lat, l.lng),
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(
              title: l.name,
              snippet: 'Lead · tap to check in',
              onTap: onLead == null ? null : () => onLead!(l)),
        ),
    };
    final circles = <Circle>{
      for (final s in sites)
        Circle(
          circleId: CircleId('s${s.siteId}'),
          center: LatLng(s.lat, s.lng),
          radius: s.radiusM.toDouble(),
          strokeColor: const Color(0xFF1F6FEB).withOpacity(0.8),
          strokeWidth: 1,
          fillColor: const Color(0xFF1F6FEB).withOpacity(0.12),
        ),
      for (final l in leads)
        Circle(
          circleId: CircleId('l${l.leadId}'),
          center: LatLng(l.lat, l.lng),
          radius: leadRadiusM.toDouble(),
          strokeColor: const Color(0xFF1F6FEB).withOpacity(0.6),
          strokeWidth: 1,
          fillColor: const Color(0xFF1F6FEB).withOpacity(0.08),
        ),
    };
    final bounds = boundsOf(points);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14.r),
      child: SizedBox(
        height: h,
        child: GoogleMap(
          initialCameraPosition:
              CameraPosition(target: _ll(points.first), zoom: 14),
          markers: markers,
          circles: circles,
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          mapToolbarEnabled: false,
          zoomControlsEnabled: false,
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          onMapCreated: (c) {
            if (bounds == null) return;
            WidgetsBinding.instance.addPostFrameCallback(
                (_) => c.moveCamera(CameraUpdate.newLatLngBounds(bounds, 40)));
          },
        ),
      ),
    );
  }
}
