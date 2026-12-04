import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../application/team_rules.dart';
import '../../domain/entities/field_tracking.dart';
import '../components/field_map.dart';

/// Badge foreground / background for a group's tone.
(Color, Color) toneColors(GroupTone t) => switch (t) {
      GroupTone.green => (const Color(0xFF1B7A4A), AppColors.tintGreen),
      GroupTone.amber => (const Color(0xFFB4690E), const Color(0xFFFCF0DC)),
      GroupTone.blue => (routeVisitBlue, AppColors.tintBlue),
      GroupTone.red => (AppColors.errorDeep, AppColors.tintRed),
      GroupTone.grey => (AppColors.textLabel, AppColors.bgChipGrey),
    };

/// The dot on a status chip / map pin.
Color toneDot(GroupTone t) => switch (t) {
      GroupTone.green => routeGreen,
      GroupTone.amber => routeGapAmber,
      GroupTone.blue => routeVisitBlue,
      GroupTone.red => AppColors.errorDeep,
      GroupTone.grey => const Color(0xFF9CA0A8),
    };

String initialsOf(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Rings a member from the phone's dialler.
Future<void> callMember(String phone) =>
    launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'\s'), '')));

class GroupBadge extends StatelessWidget {
  const GroupBadge({super.key, required this.group});
  final TeamGroup group;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = toneColors(groupTone(group));
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.h),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(groupLabel(group),
          style:
              AppText.custom(size: 11.5, weight: FontWeight.w700, color: fg)),
    );
  }
}

IconData flagIcon(String kind) => switch (kind) {
      'lowacc' => PhosphorIconsRegular.crosshair,
      'sim' => PhosphorIconsRegular.warningDiamond,
      'auto' => PhosphorIconsRegular.clockCounterClockwise,
      'admin' => PhosphorIconsRegular.userGear,
      _ => PhosphorIconsRegular.flag,
    };

Color flagColor(String kind) =>
    kind == 'lowacc' || kind == 'sim' ? routeGapAmber : AppColors.textLabel;

/// The day's flags as small icons; long-press shows what each means.
class FlagIcons extends StatelessWidget {
  const FlagIcons({super.key, required this.flags});
  final List<DayFlag> flags;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final f in flags)
            Tooltip(
              message: flagText(f),
              triggerMode: TooltipTriggerMode.tap,
              child: Padding(
                padding: EdgeInsets.only(left: 4.w),
                child: Icon(flagIcon(f.kind),
                    size: 16.r, color: flagColor(f.kind)),
              ),
            ),
        ],
      );
}

/// One member on the team list: who, their status, where / when, and a
/// call shortcut. Tapping opens their day.
class TeamMemberTile extends StatelessWidget {
  const TeamMemberTile(
      {super.key,
      required this.view,
      required this.isToday,
      required this.onOpen});

  final TeamRowView view;
  final bool isToday;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final v = view;
    final m = v.row.member;
    final muted = AppText.custom(
        size: 12.5, weight: FontWeight.w500, color: AppColors.textMuted);
    final sharingColor = switch (v.sharingTone) {
      SharingTone.on => routeGreen,
      SharingTone.warn => routeGapAmber,
      SharingTone.none => Colors.transparent,
    };

    Widget stat(String label, String value) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: AppText.custom(
                      size: 11,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
              SizedBox(height: 1.h),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
            ],
          ),
        );

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16.r),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16.r),
        child: Container(
          padding: EdgeInsets.fromLTRB(14.w, 12.h, 8.w, 12.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                InitialsAvatar(
                    initials: initialsOf(m.name),
                    size: 38,
                    background: AppColors.tintNavy,
                    foreground: AppColors.navy),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                      if (m.teamText.isNotEmpty)
                        Text(m.teamText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted),
                    ],
                  ),
                ),
                if (m.phone.isNotEmpty)
                  IconButton(
                    onPressed: () => callMember(m.phone),
                    tooltip: 'Call ${m.name}',
                    icon: Icon(PhosphorIconsRegular.phone,
                        size: 19.r, color: AppColors.navy),
                  ),
              ]),
              SizedBox(height: 10.h),
              Row(children: [
                GroupBadge(group: v.group),
                if (v.statusSub.isNotEmpty) ...[
                  SizedBox(width: 8.w),
                  Flexible(
                    child: Text(v.statusSub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted),
                  ),
                ],
                const Spacer(),
                if (v.row.flags.isNotEmpty) FlagIcons(flags: v.row.flags),
                SizedBox(width: 6.w),
              ]),
              if (isToday && v.sharingTone != SharingTone.none) ...[
                SizedBox(height: 8.h),
                Row(children: [
                  Container(
                      width: 8.r,
                      height: 8.r,
                      decoration: BoxDecoration(
                          color: sharingColor, shape: BoxShape.circle)),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(
                        'Location ${v.sharingLabel == 'On' ? 'on' : v.sharingLabel.toLowerCase()}'
                        '${v.sharingSub.isEmpty ? '' : ' · ${v.sharingSub}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted),
                  ),
                ]),
              ],
              if (v.seen != '—') ...[
                SizedBox(height: 6.h),
                Row(children: [
                  Icon(
                      isToday
                          ? PhosphorIconsRegular.mapPin
                          : PhosphorIconsRegular.signOut,
                      size: 14.r,
                      color: AppColors.textPlaceholder),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(
                        [v.seen, v.seenSub]
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted),
                  ),
                ]),
              ],
              if (v.visitNow.isNotEmpty) ...[
                SizedBox(height: 6.h),
                Row(children: [
                  Icon(PhosphorIconsRegular.flag,
                      size: 14.r, color: routeVisitBlue),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(v.visitNow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w600,
                            color: routeVisitBlue)),
                  ),
                ]),
              ],
              SizedBox(height: 10.h),
              Row(children: [
                stat('First check-in', v.firstCheckIn),
                stat('Hours', v.hours),
                stat('Visits', v.visits),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who the day / month belongs to (webapp W3), with a call shortcut.
class MemberHeaderCard extends StatelessWidget {
  const MemberHeaderCard({super.key, required this.member});
  final TeamMember member;

  @override
  Widget build(BuildContext context) {
    final muted = AppText.custom(
        size: 12.5, weight: FontWeight.w500, color: AppColors.textMuted);
    final lines = [
      if (member.designation.isNotEmpty) member.designation,
      if (member.teamText.isNotEmpty) member.teamText,
      if (member.reportsTo.isNotEmpty) 'Reports to ${member.reportsTo}',
    ];
    return Container(
      padding: EdgeInsets.fromLTRB(14.w, 14.h, 8.w, 14.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Row(children: [
        InitialsAvatar(
            initials: initialsOf(member.name),
            size: 46,
            background: AppColors.tintNavy,
            foreground: AppColors.navy),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(member.name,
                  style: AppText.custom(
                      size: 16.5,
                      weight: FontWeight.w800,
                      color: AppColors.textPrimary)),
              for (final l in lines)
                Text(l,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
            ],
          ),
        ),
        if (member.phone.isNotEmpty)
          IconButton(
            onPressed: () => callMember(member.phone),
            tooltip: 'Call ${member.name}',
            icon: Icon(PhosphorIconsRegular.phone,
                size: 21.r, color: AppColors.navy),
          ),
      ]),
    );
  }
}
