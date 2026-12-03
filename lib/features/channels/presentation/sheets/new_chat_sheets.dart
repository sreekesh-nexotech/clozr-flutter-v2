import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';
import '../components/channels_widgets.dart';

/// "New channel": name, description, members (webapp `NewChatDialog`).
/// Returns the created channel.
Future<ChatConversation?> showNewChannelSheet(BuildContext context) =>
    showClozrSheet<ChatConversation>(
        context: context, builder: (_) => const _NewChannelSheet());

/// "New direct message": pick a colleague → the DM (created or existing).
Future<ChatConversation?> showNewDirectSheet(BuildContext context) =>
    showClozrSheet<ChatConversation>(
        context: context, builder: (_) => const _NewDirectSheet());

/// Pick people to add to a channel. [exclude]: already members.
Future<List<ChatUser>?> showPeoplePickerSheet(BuildContext context,
        {Set<String> exclude = const {}, String title = 'Add people'}) =>
    showClozrSheet<List<ChatUser>>(
      context: context,
      builder: (_) => _PeoplePickerSheet(exclude: exclude, title: title),
    );

class _NewChannelSheet extends ConsumerStatefulWidget {
  const _NewChannelSheet();

  @override
  ConsumerState<_NewChannelSheet> createState() => _NewChannelSheetState();
}

class _NewChannelSheetState extends ConsumerState<_NewChannelSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _members = <ChatUser>[];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty && _members.isNotEmpty;

  Future<void> _create() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = await ref.read(channelsRepositoryProvider).createChannel(
            title: _name.text.trim(),
            description: _description.text.trim(),
            memberIds: [for (final m in _members) m.userId],
          );
      if (mounted) Navigator.of(context).pop(c);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is AppError ? e.message : "Couldn't create the channel.";
      });
    }
  }

  Future<void> _addMembers() async {
    final picked = await showPeoplePickerSheet(context,
        exclude: {for (final m in _members) m.userId}, title: 'Add members');
    if (picked != null && mounted) setState(() => _members.addAll(picked));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18.w, 0, 18.w, 18.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetHeader(title: 'New channel'),
            SizedBox(height: 8.h),
            _label('Name'),
            TextField(
              controller: _name,
              maxLength: 100,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: _input('e.g. sales-team',
                  prefix: Icon(PhosphorIconsBold.hash,
                      size: 16.sp, color: AppColors.textMuted)),
            ),
            _label('Description (optional)'),
            TextField(
              controller: _description,
              maxLength: 250,
              maxLines: 2,
              minLines: 1,
              decoration: _input('What is this channel about?'),
            ),
            Row(
              children: [
                Expanded(child: _label('Members · ${_members.length}')),
                TextButton.icon(
                  onPressed: _addMembers,
                  icon: Icon(PhosphorIconsRegular.userPlus, size: 16.sp),
                  label: const Text('Add'),
                ),
              ],
            ),
            if (_members.isEmpty)
              Text('Add at least one person.', style: AppText.caption())
            else
              Wrap(
                spacing: 6.w,
                runSpacing: 6.h,
                children: [
                  for (final m in _members)
                    InputChip(
                      avatar: PersonAvatar(user: m, size: 22),
                      label: Text(m.name),
                      onDeleted: () => setState(() => _members.remove(m)),
                    ),
                ],
              ),
            if (_error != null) ...[
              SizedBox(height: 10.h),
              Text(_error!, style: AppText.caption(color: AppColors.error)),
            ],
            SizedBox(height: 18.h),
            FilledButton(
              onPressed: _valid && !_saving ? _create : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                minimumSize: Size.fromHeight(46.h),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r)),
              ),
              child: _saving
                  ? SizedBox(
                      width: 18.w,
                      height: 18.w,
                      child: const CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.white))
                  : const Text('Create channel'),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _label(String t) => Padding(
      padding: EdgeInsets.only(top: 10.h, bottom: 6.h),
      child: Text(t,
          style: AppText.custom(
              size: 12.5, weight: FontWeight.w700, color: AppColors.textSecondary)),
    );

InputDecoration _input(String hint, {Widget? prefix}) => InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: AppText.body(color: AppColors.textPlaceholder),
      prefixIcon: prefix,
      counterText: '',
      filled: true,
      fillColor: AppColors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10.r),
          borderSide: const BorderSide(color: AppColors.borderInput)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10.r),
          borderSide: const BorderSide(color: AppColors.borderInput)),
    );

/// The colleague directory with a search box (`directory/?q=`).
class _Directory extends ConsumerStatefulWidget {
  const _Directory({
    required this.onTap,
    this.selected = const {},
    this.exclude = const {},
  });
  final ValueChanged<ChatUser> onTap;
  final Set<String> selected;
  final Set<String> exclude;

  @override
  ConsumerState<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<_Directory> {
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(channelsDirectoryProvider(_query));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 250), () {
              if (mounted) setState(() => _query = v.trim());
            });
          },
          decoration: _input('Search people',
              prefix: Icon(PhosphorIconsRegular.magnifyingGlass,
                  size: 16.sp, color: AppColors.textMuted)),
        ),
        SizedBox(height: 8.h),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: 360.h),
          child: people.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (e, _) => Padding(
              padding: EdgeInsets.all(16.w),
              child: Text("Couldn't load people.", style: AppText.caption()),
            ),
            data: (rows) {
              final visible = [
                for (final u in rows)
                  if (!widget.exclude.contains(u.userId)) u
              ];
              if (visible.isEmpty) {
                return Padding(
                  padding: EdgeInsets.all(16.w),
                  child: Text('No one matches.', style: AppText.caption()),
                );
              }
              return ListView(
                shrinkWrap: true,
                children: [
                  for (final u in visible)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: PersonAvatar(user: u, size: 34),
                      title: Text(u.name,
                          style: AppText.custom(
                              size: 14, weight: FontWeight.w600)),
                      subtitle: (u.designation ?? '').isEmpty
                          ? null
                          : Text(u.designation!, style: AppText.caption()),
                      trailing: widget.selected.contains(u.userId)
                          ? Icon(PhosphorIconsFill.checkCircle,
                              size: 20.sp, color: AppColors.navy)
                          : null,
                      onTap: () => widget.onTap(u),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NewDirectSheet extends ConsumerStatefulWidget {
  const _NewDirectSheet();

  @override
  ConsumerState<_NewDirectSheet> createState() => _NewDirectSheetState();
}

class _NewDirectSheetState extends ConsumerState<_NewDirectSheet> {
  bool _opening = false;

  Future<void> _open(ChatUser u) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final c = await ref.read(channelsRepositoryProvider).openDirect(u.userId);
      if (mounted) Navigator.of(context).pop(c);
    } on Object {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          18.w, 0, 18.w, MediaQuery.viewInsetsOf(context).bottom + 18.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: 'New direct message'),
          if (_opening) const LinearProgressIndicator(minHeight: 2),
          SizedBox(height: 8.h),
          _Directory(onTap: _open),
        ],
      ),
    );
  }
}

class _PeoplePickerSheet extends StatefulWidget {
  const _PeoplePickerSheet({required this.exclude, required this.title});
  final Set<String> exclude;
  final String title;

  @override
  State<_PeoplePickerSheet> createState() => _PeoplePickerSheetState();
}

class _PeoplePickerSheetState extends State<_PeoplePickerSheet> {
  final _picked = <String, ChatUser>{};

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          18.w, 0, 18.w, MediaQuery.viewInsetsOf(context).bottom + 18.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: widget.title),
          SizedBox(height: 8.h),
          _Directory(
            exclude: widget.exclude,
            selected: _picked.keys.toSet(),
            onTap: (u) => setState(() => _picked.containsKey(u.userId)
                ? _picked.remove(u.userId)
                : _picked[u.userId] = u),
          ),
          SizedBox(height: 12.h),
          FilledButton(
            onPressed: _picked.isEmpty
                ? null
                : () => Navigator.of(context).pop(_picked.values.toList()),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.navy,
              minimumSize: Size.fromHeight(46.h),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r)),
            ),
            child: Text(_picked.isEmpty ? 'Select people' : 'Add ${_picked.length}'),
          ),
        ],
      ),
    );
  }
}
