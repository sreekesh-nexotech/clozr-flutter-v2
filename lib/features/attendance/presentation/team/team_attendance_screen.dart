import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/segmented_control.dart';
import '../../../../core/widgets/tab_chip.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/field_tracking_rules.dart';
import '../../application/providers/field_tracking_providers.dart';
import '../../application/team_rules.dart';
import '../../domain/entities/field_tracking.dart';
import 'team_map_view.dart';
import 'team_parts.dart';
import 'team_visits_view.dart';

/// Opens a member's day (as their manager sees it).
void openMemberDay(BuildContext context,
    {required String memberId, required String name, required String date}) {
  context.push(Uri(path: Routes.attendanceDay, queryParameters: {
    'date': date,
    'member': memberId,
    if (name.isNotEmpty) 'name': name,
  }).toString());
}

enum _View { list, map, visits }

/// Field Pulse for managers (webapp W1/W2): every visible tracked member for
/// a day — status chips with counts, search, team filter, sort, a list, a
/// live map (today) and the visits log. Today is polled every minute (the
/// server caches 30 s). Only shown when `context.viewer.can_view_team`.
class TeamAttendanceScreen extends ConsumerStatefulWidget {
  const TeamAttendanceScreen({super.key, required this.ctx});

  final TrackingContext ctx;

  @override
  ConsumerState<TeamAttendanceScreen> createState() =>
      _TeamAttendanceScreenState();
}

class _TeamAttendanceScreenState extends ConsumerState<TeamAttendanceScreen> {
  late String _today;
  late String _date;
  TeamGroup? _chip;
  final Set<String> _teams = {};
  final _search = TextEditingController();
  bool _searchOpen = false;
  _View _view = _View.list;
  TeamSort _sort = TeamSort.priority;
  Timer? _poll;
  final _visitsKey = GlobalKey<TeamVisitsViewState>();

  TrackingContext get _ctx => widget.ctx;
  bool get _isToday => _date == _today;

  @override
  void initState() {
    super.initState();
    _today = _ctx.today.isEmpty ? isoDate(DateTime.now()) : _ctx.today;
    _date = _today;
    _poll = Timer.periodic(const Duration(seconds: 60), (_) {
      // Only while this screen is on top (not under a member's day).
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (_isToday && _view != _View.visits) {
        ref.invalidate(rosterProvider(_date));
      }
      setState(() {}); // "Updated N min ago"
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  DateTime get _dateValue => DateTime.parse(_date);
  DateTime get _firstDay =>
      DateTime.tryParse(_ctx.firstDay) ?? DateTime.parse(_today);

  void _setDate(DateTime d) {
    final iso = isoDate(d);
    if (iso.compareTo(_today) > 0) {
      ref
          .read(toastProvider.notifier)
          .showInfo("Future dates aren't available");
      return;
    }
    if (iso.compareTo(isoDate(_firstDay)) < 0) {
      ref
          .read(toastProvider.notifier)
          .showInfo('Field Pulse started on ${shortDate(_firstDay)}');
      return;
    }
    setState(() {
      _date = iso;
      _chip = null;
      if (_view == _View.map && iso != _today) _view = _View.list;
    });
  }

  void _step(int days) {
    final d = _dateValue;
    _setDate(DateTime(d.year, d.month, d.day + days));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateValue,
      firstDate: _firstDay,
      lastDate: DateTime.parse(_today),
    );
    if (picked != null) _setDate(picked);
  }

  Future<void> _refresh() async {
    if (_view == _View.visits) {
      await _visitsKey.currentState?.reload();
      return;
    }
    ref.invalidate(rosterProvider(_date));
    await ref
        .read(rosterProvider(_date).future)
        .catchError((_) => const Roster(date: ''));
  }

  void _open(String memberId, String name, String date) =>
      openMemberDay(context, memberId: memberId, name: name, date: date);

  Future<void> _pickTeams() async {
    final picked = Set<String>.of(_teams);
    final result = await showClozrSheet<Set<String>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 16.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Teams',
                  style: AppText.custom(
                      size: 17,
                      weight: FontWeight.w800,
                      color: AppColors.textPrimary)),
              SizedBox(height: 6.h),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in _ctx.teams)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: picked.contains(t.id),
                        title: Text(t.name,
                            style: AppText.custom(
                                size: 14.5,
                                weight: FontWeight.w600,
                                color: AppColors.textPrimary)),
                        onChanged: (on) => set(() => on == true
                            ? picked.add(t.id)
                            : picked.remove(t.id)),
                      ),
                  ],
                ),
              ),
              SizedBox(height: 8.h),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed: () => Navigator.of(c).pop(<String>{}),
                      child: const Text('Clear')),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navy),
                      onPressed: () => Navigator.of(c).pop(picked),
                      child: const Text('Apply')),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    if (result != null) {
      setState(() {
        _teams
          ..clear()
          ..addAll(result);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roster =
        _view == _View.visits ? null : ref.watch(rosterProvider(_date));
    final generatedAt = roster?.valueOrNull?.generatedAt;
    final updated = updatedAgo(generatedAt, DateTime.now().toUtc());

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(updated),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 28.h),
                  children: [
                    _dateBar(),
                    SizedBox(height: 10.h),
                    _toolbar(),
                    if (_searchOpen) ...[
                      SizedBox(height: 10.h),
                      SearchField(
                        controller: _search,
                        hint: 'Search members',
                        onChanged: (_) => setState(() {}),
                        onClose: () => setState(() {
                          _search.clear();
                          _searchOpen = false;
                        }),
                      ),
                    ],
                    SizedBox(height: 12.h),
                    if (_view == _View.visits)
                      TeamVisitsView(
                        key: _visitsKey,
                        date: _date,
                        teamId: _teams.length == 1 ? _teams.first : null,
                        query: _search.text,
                        onOpen: (id, d) {
                          final name = roster?.valueOrNull?.rows
                                  .where((r) => r.member.id == id)
                                  .firstOrNull
                                  ?.member
                                  .name ??
                              '';
                          _open(id, name, d);
                        },
                      )
                    else
                      ...roster!.when(
                        skipLoadingOnRefresh: true,
                        skipLoadingOnReload: true,
                        loading: () => [
                          SizedBox(height: 80.h),
                          const Center(child: CircularProgressIndicator()),
                        ],
                        error: (e, _) => [
                          ErrorState.forError(
                              e is AppError
                                  ? e
                                  : const AppError(
                                      type: AppErrorType.unknown,
                                      message:
                                          'Something went wrong. Please try again.'),
                              onRetry: () =>
                                  ref.invalidate(rosterProvider(_date))),
                        ],
                        data: _content,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(Roster roster) {
    if (roster.rows.isEmpty) {
      return [
        const EmptyState(
          icon: PhosphorIconsRegular.mapPinLine,
          title: 'No one in your teams is on Field Pulse yet.',
          body: 'Members appear here once Field Tracking is turned on for '
              'their role (Roles → CRM → Field Tracking) and they check in '
              'from the Clozr mobile app.',
        ),
      ];
    }
    final nonWorking = isNonWorkingDay(_dateValue, _ctx.workingDays);
    final base = teamBaseRows(roster,
        isToday: _isToday,
        nonWorking: nonWorking,
        now: DateTime.now().toUtc(),
        teamIds: _teams,
        query: _search.text);
    final chips = teamChips(isToday: _isToday);
    final chip = chips.contains(_chip) ? _chip : null;
    final rows = sortTeamRows([
      for (final r in base)
        if (chip == null || r.group == chip) r
    ], _view == _View.map ? TeamSort.priority : _sort);
    final anyFilter =
        _search.text.trim().isNotEmpty || _teams.isNotEmpty || chip != null;

    return [
      // At most five chips: a plain scrolling row (all built, unlike a lazy
      // list).
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final g in chips) ...[
            if (g != chips.first) SizedBox(width: 8.w),
            TabChip(
              label: '${g == null ? 'All' : groupLabel(g)} · '
                  '${g == null ? base.length : base.where((r) => r.group == g).length}',
              active: chip == g,
              dotColor: g == null ? null : toneDot(groupTone(g)),
              onTap: () => setState(() => _chip = g),
            ),
          ],
        ]),
      ),
      if (nonWorking) ...[
        SizedBox(height: 10.h),
        Container(
          padding: EdgeInsets.all(12.r),
          decoration: BoxDecoration(
            color: AppColors.blueSubtle,
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: Row(children: [
            Icon(PhosphorIconsRegular.calendarX,
                size: 18.r, color: AppColors.navy),
            SizedBox(width: 8.w),
            Expanded(
              child: Text(
                  '${_dateValue.weekday == DateTime.sunday ? 'Sunday' : 'This'} '
                  'is a non-working day. ${base.length} '
                  '${base.length == 1 ? 'member' : 'members'} checked in anyway.',
                  style: AppText.custom(
                      size: 13,
                      weight: FontWeight.w600,
                      color: AppColors.navy)),
            ),
          ]),
        ),
      ],
      if (roster.truncated) ...[
        SizedBox(height: 8.h),
        Text(
            'Showing the first ${roster.rows.length} members. Filter by '
            'team to see the rest.',
            style: AppText.custom(
                size: 12.5,
                weight: FontWeight.w500,
                color: AppColors.textMuted)),
      ],
      SizedBox(height: 12.h),
      if (rows.isEmpty)
        EmptyState(
          icon: PhosphorIconsRegular.usersThree,
          title: anyFilter
              ? 'No members match these filters.'
              : nonWorking
                  ? 'No one checked in on this non-working day.'
                  : 'No members to show.',
          body: anyFilter ? 'Try another status, team or name.' : '',
          ctaLabel: anyFilter ? 'Clear filters' : null,
          onCta: anyFilter
              ? () => setState(() {
                    _search.clear();
                    _teams.clear();
                    _chip = null;
                  })
              : null,
        )
      else if (_view == _View.map)
        TeamMapView(rows: rows, onOpen: (r) => _open(r.id, r.name, _date))
      else
        for (final r in rows)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: TeamMemberTile(
                view: r,
                isToday: _isToday,
                onOpen: () => _open(r.id, r.name, _date)),
          ),
    ];
  }

  // ── Header ──
  Widget _header(String updated) => Container(
        color: AppColors.white,
        padding: EdgeInsets.fromLTRB(6.w, 8.h, 6.w, 10.h),
        child: Row(children: [
          IconButton(
            onPressed: () =>
                context.canPop() ? context.pop() : context.go(Routes.home),
            icon: Icon(PhosphorIconsRegular.caretLeft,
                size: 24.r, color: AppColors.textPrimary),
            tooltip: 'Back',
          ),
          SizedBox(width: 2.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Field Pulse',
                    style: AppText.custom(
                        size: 19,
                        weight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.2)),
                Text(
                    updated.isEmpty
                        ? 'Field team check-ins and location'
                        : 'Field team · $updated',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.custom(
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _searchOpen = !_searchOpen),
            icon: Icon(PhosphorIconsRegular.magnifyingGlass,
                size: 21.r, color: AppColors.textPrimary),
            tooltip: 'Search members',
          ),
          if (_ctx.isTracked)
            IconButton(
              onPressed: () => context.push(Routes.myAttendance),
              icon: Icon(PhosphorIconsRegular.userCircle,
                  size: 22.r, color: AppColors.textPrimary),
              tooltip: 'My attendance',
            ),
        ]),
      );

  Widget _dateBar() {
    final d = _dateValue;
    Widget arrow(IconData icon, VoidCallback? onTap, String tip) => IconButton(
          onPressed: onTap,
          tooltip: tip,
          icon: Icon(icon,
              size: 18.r,
              color: onTap == null
                  ? AppColors.textPlaceholder
                  : AppColors.textPrimary),
        );
    final atStart = _date.compareTo(isoDate(_firstDay)) <= 0;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Row(children: [
        arrow(PhosphorIconsRegular.caretLeft, atStart ? null : () => _step(-1),
            'Previous day'),
        Expanded(
          child: InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(10.r),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(PhosphorIconsRegular.calendarBlank,
                      size: 16.r, color: AppColors.textLabel),
                  SizedBox(width: 6.w),
                  Text(_isToday ? 'Today · ${shortDate(d)}' : shortDate(d),
                      style: AppText.custom(
                          size: 15,
                          weight: FontWeight.w700,
                          color: AppColors.textPrimary)),
                ],
              ),
            ),
          ),
        ),
        if (!_isToday)
          TextButton(
              onPressed: () => _setDate(DateTime.parse(_today)),
              child: const Text('Today')),
        arrow(PhosphorIconsRegular.caretRight, _isToday ? null : () => _step(1),
            'Next day'),
      ]),
    );
  }

  Widget _toolbar() {
    final views = _View.values;
    return Row(children: [
      SegmentedControl(
        height: 36,
        options: const ['List', 'Map', 'Visits'],
        selectedIndex: views.indexOf(_view),
        onChanged: (i) {
          final v = views[i];
          if (v == _View.map && !_isToday) {
            ref
                .read(toastProvider.notifier)
                .showInfo('Map is available for today only');
            return;
          }
          setState(() => _view = v);
        },
      ),
      const Spacer(),
      if (_ctx.teams.isNotEmpty)
        _toolButton(
          icon: PhosphorIconsRegular.usersThree,
          label: _teams.isEmpty ? 'Teams' : 'Teams · ${_teams.length}',
          active: _teams.isNotEmpty,
          onTap: _pickTeams,
        ),
      if (_view == _View.list) ...[
        SizedBox(width: 6.w),
        PopupMenuButton<TeamSort>(
          tooltip: 'Sort',
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          itemBuilder: (_) => const [
            PopupMenuItem(
                value: TeamSort.priority, child: Text('Needs attention first')),
            PopupMenuItem(value: TeamSort.name, child: Text('Name')),
            PopupMenuItem(
                value: TeamSort.firstCheckIn, child: Text('First check-in')),
            PopupMenuItem(value: TeamSort.hours, child: Text('Most hours')),
          ],
          child: Container(
            width: 38.r,
            height: 36.r,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _sort == TeamSort.priority
                  ? AppColors.white
                  : AppColors.blueSubtle,
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: AppColors.borderCardSoft),
            ),
            child: Icon(PhosphorIconsRegular.sortAscending,
                size: 18.r, color: AppColors.textPrimary),
          ),
        ),
      ],
    ]);
  }

  Widget _toolButton(
          {required IconData icon,
          required String label,
          required bool active,
          required VoidCallback onTap}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10.r),
        child: Container(
          height: 36.r,
          padding: EdgeInsets.symmetric(horizontal: 10.w),
          decoration: BoxDecoration(
            color: active ? AppColors.blueSubtle : AppColors.white,
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16.r, color: AppColors.textPrimary),
            SizedBox(width: 6.w),
            Text(label,
                style: AppText.custom(
                    size: 13,
                    weight: FontWeight.w600,
                    color: AppColors.textPrimary)),
          ]),
        ),
      );
}
