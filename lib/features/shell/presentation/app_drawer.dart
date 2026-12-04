import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shimmer/shimmer.dart';
import '../../../app/config/constants.dart';
import '../../../app/router/routes.dart';
import '../../../core/config/api_config.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/widgets/list_skeleton.dart';
import '../../../data/api/user_directory.dart';
import '../../accounting/application/providers/accounting_providers.dart';
import '../../approvals/application/providers/approvals_providers.dart';
import '../../approvals/presentation/components/approval_parts.dart';
import '../../attendance/application/providers/field_tracking_providers.dart';
import '../../auth/application/providers/auth_providers.dart';
import '../../channels/application/providers/channels_providers.dart';
import '../../onboarding/application/tour_controller.dart';
import '../application/providers/shell_providers.dart';
import '../domain/nav_catalog.dart';

/// Shown until `/me` resolves and in mock mode, where there is no session —
/// keeps the prototype build reading exactly as it did.
const _seedName = 'Manoj Varma';
const _seedInitials = 'MV';
const _seedRole = 'System Admin';
const _seedWorkspaceSub = 'Clozr workspace';

/// Left module drawer (312px). Mirrors the prototype's sidebar structure.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key, required this.location});

  final String location;

  void _close(WidgetRef ref) =>
      ref.read(drawerOpenProvider.notifier).state = false;

  void _navigate(BuildContext context, WidgetRef ref, String path) {
    _close(ref);
    context.go(path);
  }

  bool _childActive(String path) => location.split('?').first == path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expanded = ref.watch(drawerExpandedProvider);
    final accessAsync = ref.watch(moduleAccessProvider);
    // The *first* fetch — no cached value to fall back on yet — is the one
    // case worth waiting on: rendering every entry now only to snatch most of
    // them away a moment later is a worse first impression than a brief
    // skeleton. A settled fetch (data or error) always renders for real, even
    // an error one — see the fail-open reasoning below.
    final stillLoading = accessAsync.isLoading && !accessAsync.hasValue;
    // Resolves to null on mock mode, an unauthenticated gap, or a genuinely
    // failed fetch, which `canAny` then treats as "not gated" — the menu
    // never collapses over a network blip the backend will enforce anyway.
    final access = accessAsync.valueOrNull;
    bool visible(List<String> modules) =>
        access == null || access.canAny(modules);
    // Null (unknown / mock / failed fetch) never hides anything — the same
    // fail-open rule as [access].
    final features = ref.watch(planFeaturesProvider).valueOrNull;
    bool inPlan(NavEntry e) =>
        e.planFeature == null ||
        features == null ||
        features.contains(e.planFeature);

    return Stack(
      children: [
        // Scrim
        Positioned.fill(
          child: GestureDetector(
            onTap: () => _close(ref),
            child: Container(color: AppColors.scrim),
          ),
        ),
        // Panel
        Positioned(
          top: 0,
          left: 0,
          bottom: 0,
          width: 312.w,
          child: Material(
            color: AppColors.white,
            child: Column(
              children: [
                _header(ref),
                Expanded(
                  child: ListView(
                    padding:
                        EdgeInsets.symmetric(horizontal: 14.w, vertical: 16.h),
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(4.w, 0, 4.w, 10.h),
                        child: Text('Menu',
                            style: AppText.custom(
                                size: 11,
                                weight: FontWeight.w700,
                                color: AppColors.textPlaceholder,
                                letterSpacing: 0.6)),
                      ),
                      if (stillLoading)
                        const _MenuSkeleton()
                      else
                        for (final e in navCatalog)
                          if (visible(e.modules) && inPlan(e))
                            ..._row(context, ref, e, expanded, visible),
                    ],
                  ),
                ),
                _footer(context, ref),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(WidgetRef ref) {
    final org = ref.watch(sessionControllerProvider).user?.primaryOrg;
    final workspace = (org != null && org.name.isNotEmpty)
        ? org.name
        : AppConstants.workspaceName;
    final workspaceSub = (org != null && org.subdomain.isNotEmpty)
        ? org.subdomain
        : _seedWorkspaceSub;

    return Container(
      padding: EdgeInsets.fromLTRB(18.w, 56.h, 18.w, 16.h),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderCardSoft)),
      ),
      child: Row(
        children: [
          Container(
            width: 44.w,
            height: 44.w,
            decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(13.r)),
            child: Icon(PhosphorIconsFill.buildings,
                size: 22.sp, color: AppColors.white),
          ),
          SizedBox(width: 11.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(workspace,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w800,
                        color: AppColors.textPrimary)),
                Text(workspaceSub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.captionStrong(
                        color: AppColors.textPlaceholder)),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => _close(ref),
            child: Container(
              width: 32.w,
              height: 32.w,
              decoration: BoxDecoration(
                  color: AppColors.bgChipGrey,
                  borderRadius: BorderRadius.circular(9.r)),
              child: Icon(PhosphorIconsBold.x,
                  size: 15.sp, color: AppColors.textLabelAlt),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _row(
    BuildContext context,
    WidgetRef ref,
    NavEntry e,
    Map<String, bool> expanded,
    bool Function(List<String>) visible,
  ) {
    final open = expanded[e.key] ?? false;
    // Field Pulse also needs something to show: the team (managers) or the
    // user's own days (tracked). Unknown (loading, failed, mock mode) keeps
    // it, the same fail-open rule as the modules.
    // Read only when the module already shows the row, so users without
    // `field_tracking` never call `context/`.
    final modulesOk = e.children.where((c) => visible(c.modules)).toList();
    final pulse = modulesOk.any((c) => c.path == fieldPulseNavPath)
        ? ref.watch(trackingContextProvider).valueOrNull
        : null;
    final pulseUseful = pulse == null || pulse.canViewTeam || pulse.isTracked;
    final children = modulesOk
        .where((c) => c.path != fieldPulseNavPath || pulseUseful)
        .toList();
    final anyChildActive = children.any((c) => _childActive(c.path)) ||
        (e.path != null && _childActive(e.path!));
    final active = anyChildActive;
    // Gated against the *visible* children: a group whose rows are all hidden
    // stops behaving like a group (no caret, no expand).
    final isGroup = children.isNotEmpty;

    final rows = <Widget>[
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final groups = ref.read(drawerExpandedProvider.notifier);
          if (isGroup && open) {
            // Webapp Sidebar: the header is a toggle — tapping an open group
            // collapses it in place.
            groups.state = {...groups.state, e.key: false};
          } else if (isGroup) {
            // One group open at a time (webapp `openGroup`). A group that is
            // also a workspace (CRM → its home) still goes there on open.
            groups.state = {e.key: true};
            if (e.path != null) _navigate(context, ref, e.path!);
          } else {
            // Choosing a top-level page collapses any open group (webapp).
            groups.state = const {};
            _navigate(context, ref, e.path!);
          }
        },
        child: Container(
          height: 44.h,
          padding: EdgeInsets.symmetric(horizontal: 12.w),
          decoration: BoxDecoration(
            color: active ? AppColors.blueSubtle : Colors.transparent,
            borderRadius: BorderRadius.circular(11.r),
          ),
          child: Row(
            children: [
              Icon(e.icon,
                  size: 19.sp,
                  color: active ? AppColors.navy : AppColors.textLabelAlt),
              SizedBox(width: 12.w),
              Expanded(
                child: Text(e.label,
                    style: AppText.custom(
                        size: 14.5,
                        weight: active ? FontWeight.w700 : FontWeight.w600,
                        color:
                            active ? AppColors.navy : AppColors.textSecondary)),
              ),
              if (e.key == approvalsNavKey) const _ApprovalsBadge(),
              if (e.key == channelsNavKey) const _ChannelsBadge(),
              if (isGroup)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // The arrow only opens / closes the group; a finger-sized
                  // target so a tap near it doesn't land on the row instead.
                  onTap: () => ref.read(drawerExpandedProvider.notifier).update(
                      (m) => open ? {...m, e.key: false} : {e.key: true}),
                  child: SizedBox(
                    width: 44.w,
                    height: 44.h,
                    child: Center(
                      child: Icon(
                          open
                              ? PhosphorIconsBold.caretUp
                              : PhosphorIconsBold.caretDown,
                          size: 12.sp,
                          color: anyChildActive
                              ? AppColors.navy
                              : AppColors.textPlaceholder),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];

    if (isGroup && open) {
      for (final c in children) {
        final childActive = _childActive(c.path);
        rows.add(GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _navigate(context, ref, c.path),
          child: Container(
            height: 40.h,
            margin: EdgeInsets.only(top: 2.h),
            padding: EdgeInsets.only(left: 43.w, right: 12.w),
            decoration: BoxDecoration(
              color: childActive ? AppColors.blueSubtle : Colors.transparent,
              borderRadius: BorderRadius.circular(10.r),
            ),
            alignment: Alignment.centerLeft,
            child: Text(c.label,
                style: AppText.custom(
                    size: 13.5,
                    weight: childActive ? FontWeight.w700 : FontWeight.w500,
                    color: childActive ? AppColors.navy : AppColors.textLabel)),
          ),
        ));
      }
    }
    rows.add(SizedBox(height: 2.h));
    return rows;
  }

  Widget _footer(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionControllerProvider).user;
    final hasName = user?.fullName.trim().isNotEmpty ?? false;
    // Seed identity is mock-mode only; the live API never shows it.
    final seed = !ApiConfig.apiEnabled;
    final name = hasName ? user!.fullName : (seed ? _seedName : '');
    final initials = hasName
        ? UserDirectory.initialsOf(user!.fullName)
        : (seed ? _seedInitials : '');
    // Only the true no-session state (mock mode / not yet resolved) gets the
    // seed placeholder. A resolved session with no assigned role is a real,
    // meaningful empty state — showing "System Admin" there would be a lie.
    final roleLabel = user == null ? (seed ? _seedRole : '') : user.roleLabel;
    final avatarUrl = user?.avatarUrl ?? '';

    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 22.h),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderCardSoft)),
      ),
      child: Row(
        children: [
          _avatar(initials, avatarUrl),
          SizedBox(width: 11.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong()
                        .copyWith(fontWeight: FontWeight.w700)),
                if (roleLabel.isNotEmpty)
                  Text(roleLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption(color: AppColors.textPlaceholder)),
              ],
            ),
          ),
          // Settings — hidden until there is a settings screen to open. The
          // gear only ever raised a "coming soon" toast, which reads as a
          // broken button rather than a feature that isn't built yet.
          // _footerIcon(
          //   PhosphorIconsRegular.gearSix,
          //   AppColors.textLabelAlt,
          //   () {
          //     _close(ref);
          //     ref.read(toastProvider.notifier).show('Settings — coming soon');
          //   },
          // ),
          // SizedBox(width: 8.w),
          // Product tours — only when the tours switch is on in this build.
          if (onboardingToursEnabled) ...[
            Semantics(
              button: true,
              label: 'Product tours',
              child: _footerIcon(
                PhosphorIconsRegular.compass,
                AppColors.textLabelAlt,
                () {
                  _close(ref);
                  context.push(Routes.productTours);
                },
              ),
            ),
            SizedBox(width: 8.w),
          ],
          _footerIcon(
            PhosphorIconsRegular.signOut,
            AppColors.error,
            () => _signOut(context, ref),
          ),
        ],
      ),
    );
  }

  /// The profile picture when the account has one, initials otherwise. A broken
  /// or slow image falls back to the same initials block rather than a gap.
  Widget _avatar(String initials, String url) {
    final fallback = Container(
      width: 40.w,
      height: 40.w,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: AppColors.navy, borderRadius: BorderRadius.circular(11.r)),
      child: Text(initials,
          style: AppText.custom(
              size: 13, weight: FontWeight.w700, color: AppColors.white)),
    );
    if (url.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(11.r),
      child: Image.network(
        url,
        width: 40.w,
        height: 40.w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }

  /// Ends the session for real: blacklists the refresh token, purges the cached
  /// tenant data and drops the gate, which sends the router to /login. Mock
  /// mode has no session to end, so it keeps the toast-only behavior.
  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    // Confirm first, with the drawer still open behind the prompt — cancelling
    // then leaves the user exactly where they were. Styling mirrors
    // `confirmDiscard` in the ops form scaffold (white sheet, 16r corners, the
    // same title/body scale) so this reads as part of the app rather than a
    // stock Material dialog.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Text('Log out?',
            style: AppText.custom(
                size: 17,
                weight: FontWeight.w800,
                color: AppColors.textPrimary)),
        content: Text('You will need to sign in again to get back in.',
            style: AppText.body(color: AppColors.textMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel',
                style: AppText.bodyStrong(color: AppColors.textLabelAlt)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log out',
                style: AppText.bodyStrong(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    _close(ref);
    if (!ApiConfig.apiEnabled) {
      ref.read(toastProvider.notifier).show('Signed out');
      return;
    }
    // No toast and no `ref` after the await: the gate flip routes to /login,
    // which unmounts this drawer along with the toast host.
    await ref.read(sessionControllerProvider.notifier).logout();
  }

  Widget _footerIcon(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36.w,
        height: 36.w,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: AppColors.borderChip),
        ),
        child: Icon(icon, size: 17.sp, color: color),
      ),
    );
  }
}

/// Requests waiting for this user (webapp sidebar badge). Nothing while the
/// count is unknown or zero.
class _ApprovalsBadge extends ConsumerWidget {
  const _ApprovalsBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ApprovalCountDot(
      count: ref.watch(approvalCountsProvider).valueOrNull?.pendingForMe ?? 0);
}

/// Unread Channels messages (team chat). Nothing while zero.
class _ChannelsBadge extends ConsumerWidget {
  const _ChannelsBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ApprovalCountDot(
      count: ref.watch(channelsUnreadProvider.select((u) => u.unreadMessages)));
}

/// Placeholder rows shown only while the very first `/auth/me/modules/` fetch
/// of the session is in flight — sized like real entries so the menu doesn't
/// jump when the actual (filtered) list replaces it.
class _MenuSkeleton extends StatelessWidget {
  const _MenuSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.borderCardSoft,
      highlightColor: AppColors.bgScreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < 5; i++) ...[
            SkeletonBox(height: 44.h, radius: 10),
            SizedBox(height: 12.h),
          ],
        ],
      ),
    );
  }
}
