import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../app/config/constants.dart';
import '../../app/router/routes.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../features/auth/application/providers/auth_providers.dart';
import '../../features/channels/application/providers/channels_providers.dart';
import '../../features/messages/application/providers/messages_providers.dart';
import '../../features/messages/application/whatsapp_gate.dart';
import '../../features/notifications/application/providers/notifications_providers.dart';
import '../../features/onboarding/presentation/tour_anchor.dart';
import '../../features/shell/application/providers/shell_providers.dart';

/// The brand header row shared by every list/home screen: tappable logo block
/// (opens the drawer), workspace name, messages icon (unread badge) and
/// notifications bell (unread dot).
///
/// The workspace label and both unread indicators come from live state — the
/// signed-in user's primary organization, the conversation list and the
/// notification list. Without a session (mock mode) the label falls back to the
/// seed workspace name so the prototype build is unchanged.
class AppHeaderBar extends ConsumerWidget {
  const AppHeaderBar({
    super.key,
    this.chatUnread,
    this.hasUnread,
  });

  /// Explicit overrides. Null at every call site today, which is what makes the
  /// badges read live state instead of a fixed value.
  final int? chatUnread;
  final bool? hasUnread;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(sessionControllerProvider).user?.primaryOrg;
    final workspace = (org != null && org.name.isNotEmpty)
        ? org.name
        : AppConstants.workspaceName;

    // No inbox access, no Messages button — and the conversation list is not
    // even watched, so it is never fetched.
    final inbox = ref.watch(whatsappInboxAllowedProvider);
    final unreadChats = !inbox
        ? 0
        : chatUnread ??
            ref
                .watch(conversationsProvider)
                .conversations
                .fold<int>(0, (sum, c) => sum + c.unread);
    // The polled server count, as the webapp's bell; the loaded feed is the
    // fallback until the first answer lands.
    // Channels (team chat) — separate from the WhatsApp inbox, as on web.
    final channels = ref.watch(channelsEnabledProvider);
    final channelsUnread = channels
        ? ref.watch(channelsUnreadProvider.select((u) => u.unreadMessages))
        : 0;
    final polled = ref.watch(notificationsUnreadCountProvider).valueOrNull;
    final unreadNotifs = hasUnread ??
        ((polled ?? ref.watch(notificationsProvider).unreadCount) > 0);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => ref.read(drawerOpenProvider.notifier).state = true,
          child: Row(
            children: [
              // The drawer affordance. It reads as the tap target for the whole
              // block, so it stays even though the lockup beside it also
              // carries the brand mark.
              TourAnchor(
                id: TourAnchors.apps,
                child: Container(
                  width: 40.w,
                  height: 40.w,
                  decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(12.r)),
                  child: Icon(PhosphorIconsFill.squaresFour,
                      size: 20.sp, color: AppColors.white),
                ),
              ),
              SizedBox(width: 11.w),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The logo sits centred on a square transparent canvas, so
                  // Align + ClipRect trims it to the artwork (88% × 47% of
                  // the canvas) — the visible logo is 30.h tall.
                  ClipRect(
                    child: Align(
                      widthFactor: 0.88,
                      heightFactor: 0.47,
                      child: Image.asset(
                        'assets/Clozr-Regular-1080px.png',
                        height: 30.h / 0.47,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        // The logo replaced real text; without this the brand
                        // name would disappear from the accessibility tree.
                        semanticLabel: AppConstants.brandName,
                      ),
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(workspace, style: AppText.caption()),
                ],
              ),
            ],
          ),
        ),
        Row(
          children: [
            if (inbox) ...[
              TourAnchor(
                id: TourAnchors.messages,
                child: _iconButton(
                  icon: PhosphorIconsRegular.chatsCircle,
                  onTap: () async {
                    if (!await ensureWhatsappConnected(ref)) return;
                    if (context.mounted) context.push(Routes.messages);
                  },
                  badge: unreadChats > 0 ? '$unreadChats' : null,
                ),
              ),
              SizedBox(width: 10.w),
            ],
            if (channels) ...[
              _iconButton(
                icon: PhosphorIconsRegular.hash,
                onTap: () => context.push(Routes.channels),
                badge: channelsUnread > 0
                    ? (channelsUnread > 9 ? '9+' : '$channelsUnread')
                    : null,
              ),
              SizedBox(width: 10.w),
            ],
            TourAnchor(
              id: TourAnchors.notifications,
              child: _iconButton(
                icon: PhosphorIconsRegular.bell,
                onTap: () => context.push(Routes.notifications),
                dot: unreadNotifs,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _iconButton({
    required IconData icon,
    required VoidCallback onTap,
    String? badge,
    bool dot = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40.w,
        height: 40.w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11.r),
          border: Border.all(color: AppColors.borderChip),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 19.sp, color: AppColors.textSecondary),
            if (badge != null)
              Positioned(
                top: -5.h,
                right: -5.w,
                child: Container(
                  constraints: BoxConstraints(minWidth: 18.w),
                  height: 18.w,
                  padding: EdgeInsets.symmetric(horizontal: 4.w),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(9.r),
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                  child: Text(badge,
                      style: AppText.custom(
                          size: 10,
                          weight: FontWeight.w700,
                          color: AppColors.white)),
                ),
              ),
            if (dot)
              Positioned(
                top: 9.h,
                right: 10.w,
                child: Container(
                  width: 7.w,
                  height: 7.w,
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Title row with optional search + filter action buttons (used on list
/// screens). The filter button shows a count badge when [filterCount] > 0.
class ScreenTitleRow extends StatelessWidget {
  const ScreenTitleRow({
    super.key,
    required this.title,
    this.onSearch,
    this.onFilter,
    this.hasSearchQuery = false,
    this.filterCount = 0,
    this.trailing,
    this.tourArea,
  });

  /// Product tours: when set, the search and filter buttons become the
  /// targets `<tourArea>.search` and `<tourArea>.filters`.
  final String? tourArea;

  final String title;
  final VoidCallback? onSearch;
  final VoidCallback? onFilter;
  final bool hasSearchQuery;
  final int filterCount;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(title, style: AppText.screenTitle())),
        if (trailing != null) trailing!,
        if (onSearch != null)
          _anchored(
            'search',
            _action(
              icon: PhosphorIconsRegular.magnifyingGlass,
              onTap: onSearch!,
              dot: hasSearchQuery,
            ),
          ),
        if (onFilter != null)
          _anchored(
            'filters',
            _action(
              icon: PhosphorIconsRegular.slidersHorizontal,
              onTap: onFilter!,
              badge: filterCount > 0 ? '$filterCount' : null,
            ),
          ),
      ],
    );
  }

  Widget _anchored(String what, Widget child) => tourArea == null
      ? child
      : TourAnchor(id: '$tourArea.$what', child: child);

  Widget _action(
      {required IconData icon,
      required VoidCallback onTap,
      bool dot = false,
      String? badge}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 38.w,
        height: 38.w,
        margin: EdgeInsets.only(left: 2.w),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 20.sp, color: AppColors.textSecondary),
            if (dot)
              Positioned(
                top: 7.h,
                right: 7.w,
                child: Container(
                  width: 7.w,
                  height: 7.w,
                  decoration: BoxDecoration(
                    color: AppColors.blueBright,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                ),
              ),
            if (badge != null)
              Positioned(
                top: 2.h,
                right: 2.w,
                child: Container(
                  constraints: BoxConstraints(minWidth: 16.w),
                  height: 16.w,
                  padding: EdgeInsets.symmetric(horizontal: 4.w),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.blueBright,
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(badge,
                      style: AppText.custom(
                          size: 10,
                          weight: FontWeight.w700,
                          color: AppColors.white)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
