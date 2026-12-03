import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../application/channels_rules.dart';
import '../../domain/entities/chat.dart';

enum MessageAction { reply, copy, edit, delete }

/// What the user picked on a long-pressed message: an emoji, or an action.
typedef MessageActionResult = ({String? emoji, MessageAction? action});

/// Quick reactions on top, then Reply / Copy / Edit / Delete (webapp hover
/// actions + "…" menu).
Future<MessageActionResult?> showMessageActionsSheet(
  BuildContext context, {
  required ChatMessage message,
  required bool canEdit,
  required bool canDelete,
  required bool canReply,
}) {
  return showClozrSheet<MessageActionResult>(
    context: context,
    builder: (ctx) {
      Widget action(IconData icon, String label, MessageAction a,
              {Color? color}) =>
          ListTile(
            leading: Icon(icon, size: 20.sp, color: color ?? AppColors.textSecondary),
            title: Text(label,
                style: AppText.custom(
                    size: 14.5,
                    weight: FontWeight.w600,
                    color: color ?? AppColors.textPrimary)),
            onTap: () => Navigator.of(ctx).pop((emoji: null, action: a)),
          );
      final mine = {
        for (final r in message.reactions)
          if (r.me) r.emoji
      };
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(8.w, 4.h, 8.w, 8.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final e in quickReactions)
                    InkWell(
                      borderRadius: BorderRadius.circular(22.r),
                      onTap: () =>
                          Navigator.of(ctx).pop((emoji: e, action: null)),
                      child: Container(
                        width: 44.w,
                        height: 44.w,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: mine.contains(e)
                              ? AppColors.tintBlue
                              : AppColors.bgSubtle,
                        ),
                        child: Text(e, style: TextStyle(fontSize: 22.sp)),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 8.h),
              const Divider(height: 1, color: AppColors.borderCardSoft),
              if (canReply)
                action(PhosphorIconsRegular.arrowBendUpLeft, 'Reply',
                    MessageAction.reply),
              if (message.body.isNotEmpty)
                action(PhosphorIconsRegular.copy, 'Copy text', MessageAction.copy),
              if (canEdit)
                action(PhosphorIconsRegular.pencilSimple, 'Edit',
                    MessageAction.edit),
              if (canDelete)
                action(PhosphorIconsRegular.trash, 'Delete', MessageAction.delete,
                    color: AppColors.error),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> copyMessageText(ChatMessage m) => Clipboard.setData(ClipboardData(
    text: m.body.replaceAllMapped(RegExp(r'#\[(\d+)\]'), (x) {
      final i = int.parse(x.group(1)!);
      return i < m.links.length ? chipTitle(m.links[i]) : x.group(0)!;
    })));

Future<bool> confirmDeleteMessage(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete this message?'),
      content: const Text('It will be removed for everyone in this conversation.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error))),
      ],
    ),
  );
  return ok ?? false;
}
