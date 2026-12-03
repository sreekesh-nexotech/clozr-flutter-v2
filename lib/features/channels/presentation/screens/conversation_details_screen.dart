import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/channels_rules.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';
import '../components/channels_widgets.dart';
import '../sheets/new_chat_sheets.dart';

/// Details (webapp `DetailsPanel` + `ConversationInfoDrawer`): About,
/// Members, Linked records, then the settings — mute, retention, and for
/// channel admins rename / people / roles; Leave channel.
class ConversationDetailsScreen extends ConsumerWidget {
  const ConversationDetailsScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(conversationControllerProvider(conversationId));
    final c = state.conversation;
    final myId = ref.watch(channelsMyIdProvider);
    return Container(
      color: AppColors.bgScreen,
      child: Column(
        children: [
          ChannelsHeader(
              title: 'Details',
              subtitle: c == null
                  ? null
                  : (c.isGroup ? '#${c.title}' : c.displayName)),
          Expanded(
            child: c == null
                ? (state.loading
                    ? const ListSkeleton(itemBuilder: ListSkeleton.row)
                    : channelsError(state.error,
                        onRetry: () => ref
                            .read(conversationControllerProvider(conversationId)
                                .notifier)
                            .load()))
                : _Body(conversation: c, myId: myId),
          ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.conversation, required this.myId});
  final ChatConversation conversation;
  final String myId;

  String get _id => conversation.conversationId;

  void _toastError(WidgetRef ref, Object e, String fallback) =>
      ref.read(toastProvider.notifier).showError(
          e is AppError && e.message.isNotEmpty ? e.message : fallback);

  Future<void> _refresh(WidgetRef ref) =>
      ref.read(conversationControllerProvider(_id).notifier).refreshDetail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = conversation;
    final repo = ref.read(channelsRepositoryProvider);
    final members = sortMembers(c.members, myId);
    final linked = ref.watch(linkedRecordsProvider(_id));

    Future<void> run(Future<void> Function() action, String fallback) async {
      try {
        await action();
        await _refresh(ref);
      } on Object catch (e) {
        _toastError(ref, e, fallback);
      }
    }

    return ListView(
      padding: EdgeInsets.only(bottom: 40.h),
      children: [
        // ── About ──
        const SectionLabel('About'),
        _card([
          Padding(
            padding: EdgeInsets.all(14.w),
            child: Row(
              children: [
                ConversationAvatar(conversation: c, size: 44),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.displayName,
                          style:
                              AppText.custom(size: 16, weight: FontWeight.w700)),
                      if (c.isGroup && c.description.isNotEmpty)
                        Text(c.description, style: AppText.body()),
                      if (c.isDirect &&
                          (c.directPeer?.designation ?? '').isNotEmpty)
                        Text(c.directPeer!.designation!, style: AppText.body()),
                      SizedBox(height: 2.h),
                      Text(
                          c.isDirect
                              ? 'Direct message'
                              : (c.createdAt == null
                                  ? 'Channel'
                                  : 'Created ${DateFormat('d MMM y').format(c.createdAt!)}'),
                          style: AppText.caption()),
                    ],
                  ),
                ),
                if (canManageChannel(c))
                  IconButton(
                    tooltip: 'Edit name and description',
                    onPressed: () => _editAbout(context, ref),
                    icon: Icon(PhosphorIconsRegular.pencilSimple,
                        size: 18.sp, color: AppColors.textSecondary),
                  ),
              ],
            ),
          ),
        ]),

        // ── Members ──
        SectionLabel(
          'Members · ${members.length} members',
          action: canManageChannel(c)
              ? TextButton.icon(
                  onPressed: () async {
                    final picked = await showPeoplePickerSheet(context,
                        exclude: {for (final m in c.members) m.user.userId});
                    if (picked == null || picked.isEmpty) return;
                    await run(
                        () => repo.addMembers(
                            _id, [for (final u in picked) u.userId]),
                        "Couldn't add people.");
                  },
                  icon: Icon(PhosphorIconsRegular.userPlus, size: 15.sp),
                  label: const Text('Add people'),
                )
              : null,
        ),
        _card([
          for (final m in members)
            ListTile(
              dense: true,
              leading: PersonAvatar(user: m.user, size: 32),
              title: Text(
                  m.user.isActive ? m.user.name : '${m.user.name} (deactivated)',
                  style: AppText.custom(size: 14, weight: FontWeight.w600)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      m.user.userId == myId
                          ? 'You'
                          : c.isDirect
                              ? (m.user.designation ?? '')
                              : (m.isAdmin ? 'Admin' : 'Member'),
                      style: AppText.caption()),
                  if (canManageChannel(c) && m.user.userId != myId)
                    PopupMenuButton<String>(
                      tooltip: 'Member options',
                      icon: Icon(PhosphorIconsRegular.dotsThreeVertical,
                          size: 18.sp, color: AppColors.textMuted),
                      onSelected: (v) async {
                        switch (v) {
                          case 'admin':
                            await run(
                                () => repo.setMemberRole(_id, m.user.userId,
                                    m.isAdmin ? MemberRole.member : MemberRole.admin),
                                "Couldn't change the role.");
                          case 'remove':
                            if (!await _confirm(context,
                                title: 'Remove ${m.user.name}?',
                                body:
                                    'They will lose access to this channel and its history.',
                                action: 'Remove')) {
                              return;
                            }
                            await run(() => repo.removeMember(_id, m.user.userId),
                                "Couldn't remove them.");
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                            value: 'admin',
                            child: Text(m.isAdmin ? 'Remove admin' : 'Make admin')),
                        const PopupMenuItem(
                            value: 'remove', child: Text('Remove from channel')),
                      ],
                    ),
                ],
              ),
            ),
        ]),

        // ── Linked records ──
        const SectionLabel('Linked records'),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w),
          child: linked.when(
            loading: () => const LinearProgressIndicator(minHeight: 2),
            error: (_, __) =>
                Text("Couldn't load linked records.", style: AppText.caption()),
            data: (rows) => rows.isEmpty
                ? Text(
                    'Leads, projects and tickets shared here appear in this list.',
                    style: AppText.caption())
                : Column(children: [
                    for (final chip in rows)
                      Padding(
                        padding: EdgeInsets.only(bottom: 8.h),
                        child: LinkedRecordCard(chip: chip),
                      ),
                  ]),
          ),
        ),

        // ── Settings ──
        SectionLabel(c.isGroup ? 'Channel settings' : 'Chat settings'),
        _card([
          ListTile(
            leading: Icon(
                c.isMuted()
                    ? PhosphorIconsRegular.bellSlash
                    : PhosphorIconsRegular.bell,
                size: 20.sp,
                color: AppColors.textSecondary),
            title: Text('Notifications', style: AppText.bodyStrong()),
            subtitle: Text(_muteLabel(c), style: AppText.caption()),
            onTap: () => _mute(context, ref),
          ),
          if (canChangeRetention(c))
            ListTile(
              leading: Icon(PhosphorIconsRegular.clockCounterClockwise,
                  size: 20.sp, color: AppColors.textSecondary),
              title: Text('Delete messages after', style: AppText.bodyStrong()),
              subtitle: Text(
                  c.retentionDays == null
                      ? "Organization's default"
                      : '${c.retentionDays} days',
                  style: AppText.caption()),
              onTap: () => _retention(context, ref),
            ),
          if (c.isGroup)
            ListTile(
              leading: Icon(PhosphorIconsRegular.signOut,
                  size: 20.sp, color: AppColors.error),
              title: Text('Leave channel',
                  style: AppText.bodyStrong(color: AppColors.error)),
              onTap: () async {
                if (!await _confirm(context,
                    title: 'Leave #${c.title}?',
                    body: "You'll stop getting its messages. An admin can add you back.",
                    action: 'Leave')) {
                  return;
                }
                try {
                  await repo.leave(_id);
                  ref.read(channelsInboxProvider.notifier).remove(_id);
                  if (context.mounted) context.go(Routes.channels);
                } on Object catch (e) {
                  _toastError(ref, e, "Couldn't leave the channel.");
                }
              },
            ),
        ]),
      ],
    );
  }

  String _muteLabel(ChatConversation c) {
    if (!c.isMuted()) return 'All new messages';
    final until = c.mutedUntil!;
    if (until.year > DateTime.now().year + 50) {
      return 'Muted until you unmute · mentions still notify';
    }
    return 'Muted until ${DateFormat('d MMM, h:mm a').format(until)} · mentions still notify';
  }

  Widget _card(List<Widget> children) => Container(
        margin: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: AppColors.borderCardSoft),
        ),
        child: Column(children: children),
      );

  Future<void> _mute(BuildContext context, WidgetRef ref) async {
    final c = conversation;
    final pick = await showClozrSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetHeader(title: 'Mute notifications'),
            for (final (key, label) in [
              ('8h', 'For 8 hours'),
              ('1w', 'For 1 week'),
              ('forever', 'Until I unmute'),
              if (c.isMuted()) ('off', 'Unmute'),
            ])
              ListTile(
                title: Text(label, style: AppText.bodyStrong()),
                onTap: () => Navigator.of(ctx).pop(key),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(18.w, 0, 18.w, 12.h),
              child: Text('Mentions still notify you while muted.',
                  style: AppText.caption()),
            ),
          ],
        ),
      ),
    );
    if (pick == null) return;
    final repo = ref.read(channelsRepositoryProvider);
    final now = DateTime.now();
    try {
      await switch (pick) {
        '8h' => repo.mute(_id, until: now.add(const Duration(hours: 8))),
        '1w' => repo.mute(_id, until: now.add(const Duration(days: 7))),
        'forever' => repo.mute(_id, forever: true),
        _ => repo.mute(_id),
      };
      await _refresh(ref);
      ref.read(channelsInboxProvider.notifier).load(silent: true);
    } on Object catch (e) {
      _toastError(ref, e, "Couldn't change notifications.");
    }
  }

  Future<void> _retention(BuildContext context, WidgetRef ref) async {
    final c = conversation;
    final ctrl = TextEditingController(text: c.retentionDays?.toString() ?? '');
    final result = await showDialog<({int? days})>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete messages after'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  suffixText: 'days', hintText: 'e.g. 90'),
            ),
            SizedBox(height: 8.h),
            Text(
                'Shorter than your organization allows only. Leave empty for '
                "the organization's default.",
                style: AppText.caption()),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () {
                final v = int.tryParse(ctrl.text.trim());
                Navigator.of(ctx).pop((days: (v != null && v > 0) ? v : null));
              },
              child: const Text('Save')),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    try {
      await ref
          .read(channelsRepositoryProvider)
          .updateConversation(_id, retentionDays: () => result.days);
      await _refresh(ref);
    } on Object catch (e) {
      final code = e is AppError ? e.code : null;
      ref.read(toastProvider.notifier).showError(code ==
              'RETENTION_EXCEEDS_ORG_LIMIT'
          ? "That's longer than your organization keeps messages."
          : (e is AppError ? e.message : "Couldn't change retention."));
    }
  }

  Future<void> _editAbout(BuildContext context, WidgetRef ref) async {
    final c = conversation;
    final name = TextEditingController(text: c.title);
    final desc = TextEditingController(text: c.description);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit channel'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Name')),
            TextField(
                controller: desc,
                maxLength: 250,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'Description')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save')),
        ],
      ),
    );
    final title = name.text.trim(), description = desc.text.trim();
    name.dispose();
    desc.dispose();
    if (ok != true || title.isEmpty) return;
    try {
      await ref.read(channelsRepositoryProvider).updateConversation(_id,
          title: title == c.title ? null : title,
          description: description == c.description ? null : description);
      await _refresh(ref);
      ref.read(channelsInboxProvider.notifier).load(silent: true);
    } on Object catch (e) {
      _toastError(ref, e, "Couldn't save the channel.");
    }
  }
}

Future<bool> _confirm(BuildContext context,
    {required String title, required String body, required String action}) async {
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action, style: const TextStyle(color: AppColors.error))),
      ],
    ),
  );
  return ok ?? false;
}
