import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../application/field_tracking_rules.dart';
import '../../application/providers/field_tracking_providers.dart';
import '../../domain/entities/field_tracking.dart';
import '../components/field_map.dart';

/// How a visit ended, as the webapp's visits log words it.
String visitEndLabel(String reason) => switch (reason) {
      'manual' => 'Checked out',
      'next_visit' => 'Next visit',
      'session_closed' => 'Day ended',
      _ => '',
    };

/// The team visits log for one day (webapp Visits view), newest first, a
/// page at a time. [teamId] narrows it server-side; [query] filters the
/// loaded rows by member name.
class TeamVisitsView extends ConsumerStatefulWidget {
  const TeamVisitsView({
    super.key,
    required this.date,
    this.teamId,
    this.query = '',
    required this.onOpen,
  });

  /// `YYYY-MM-DD`.
  final String date;
  final String? teamId;
  final String query;

  /// Opens the member's day.
  final void Function(String memberId, String date) onOpen;

  @override
  ConsumerState<TeamVisitsView> createState() => TeamVisitsViewState();
}

class TeamVisitsViewState extends ConsumerState<TeamVisitsView> {
  final _visits = <TeamVisit>[];
  int _page = 0;
  int _count = 0;
  bool _hasMore = false;
  bool _loading = false;
  AppError? _error;

  /// Bumped on every reload so a slow, stale page is dropped.
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(TeamVisitsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date || oldWidget.teamId != widget.teamId) {
      reload();
    }
  }

  Future<void> reload() {
    _gen++;
    setState(() {
      _visits.clear();
      _page = 0;
      _count = 0;
      _hasMore = false;
      _error = null;
    });
    return _more();
  }

  Future<void> _more() async {
    final gen = _gen;
    setState(() => _loading = true);
    try {
      final page = await ref.read(fieldTrackingRepositoryProvider).teamVisits(
          from: widget.date,
          to: widget.date,
          teamId: widget.teamId,
          page: _page + 1);
      if (!mounted || gen != _gen) return;
      setState(() {
        _page++;
        _count = page.count;
        _hasMore = page.hasMore;
        _visits.addAll(page.visits);
      });
    } on AppError catch (e) {
      if (mounted && gen == _gen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final needle = widget.query.trim().toLowerCase();
    final rows = needle.isEmpty
        ? _visits
        : _visits
            .where((v) => v.memberName.toLowerCase().contains(needle))
            .toList();

    if (_error != null && _visits.isEmpty) {
      return ErrorState.forError(_error!, onRetry: reload);
    }
    if (_loading && _visits.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 60.h),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_visits.isEmpty) {
      return const EmptyState(
        icon: PhosphorIconsRegular.flag,
        title: 'No visits on this day.',
        body: 'Visits appear when members check in at a field site or a '
            'pinned lead from the Clozr mobile app.',
      );
    }

    final now = DateTime.now().toUtc();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$_count ${_count == 1 ? 'visit' : 'visits'}',
            style: AppText.custom(
                size: 12.5,
                weight: FontWeight.w600,
                color: AppColors.textMuted)),
        SizedBox(height: 8.h),
        if (rows.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24.h),
            child: Text('No visits by members matching "${widget.query}".',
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
              for (var i = 0; i < rows.length; i++)
                _row(rows[i], now, last: i == rows.length - 1),
            ]),
          ),
        if (_hasMore) ...[
          SizedBox(height: 10.h),
          Center(
            child: _loading
                ? const CircularProgressIndicator()
                : TextButton(
                    onPressed: _more, child: const Text('Load more visits')),
          ),
        ],
      ],
    );
  }

  Widget _row(TeamVisit tv, DateTime now, {required bool last}) {
    final v = tv.visit;
    final from = clockText(v.checkedInAt.toLocal());
    final to =
        v.checkedOutAt == null ? 'now' : clockText(v.checkedOutAt!.toLocal());
    final length = v.isOpen
        ? now.difference(v.checkedInAt)
        : Duration(seconds: v.durationSeconds);
    final end = visitEndLabel(v.endReason);
    return InkWell(
      onTap: tv.memberId.isEmpty
          ? null
          : () => widget.onOpen(
              tv.memberId, v.localDate.isEmpty ? widget.date : v.localDate),
      child: Container(
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 12.w, 12.h),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: EdgeInsets.only(top: 2.h),
            child: Icon(
                v.isLead
                    ? PhosphorIconsRegular.user
                    : PhosphorIconsRegular.buildings,
                size: 18.r,
                color: routeVisitBlue),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.targetName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.custom(
                        size: 14.5,
                        weight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                Text(tv.memberName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.custom(
                        size: 13,
                        weight: FontWeight.w600,
                        color: AppColors.textLabel)),
                SizedBox(height: 2.h),
                Text(
                    [
                      v.isLead ? 'Lead' : 'Site',
                      '$from – $to',
                      '${formatDistance(v.distanceM)} from the pin',
                      if (end.isNotEmpty) end,
                      if (v.isMock) 'Mock location',
                    ].join(' · '),
                    style: AppText.custom(
                        size: 12,
                        weight: FontWeight.w500,
                        color: v.isMock
                            ? routeGapAmber
                            : AppColors.textPlaceholder)),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Text(formatHoursMinutes(length),
              style: AppText.custom(
                  size: 14,
                  weight: FontWeight.w600,
                  color: AppColors.textPrimary)),
        ]),
      ),
    );
  }
}
