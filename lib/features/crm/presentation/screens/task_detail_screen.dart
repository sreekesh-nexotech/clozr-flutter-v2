import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/providers/record_presence_providers.dart';
import '../../../approvals/domain/entities/approval.dart';
import '../../../approvals/presentation/components/approval_parts.dart';
import '../../../approvals/presentation/components/approval_request_note.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../data/api/roster.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/models/note.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/action_menu.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_refresh.dart';
import '../../../../core/widgets/detail_app_bar.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/keyboard_visibility.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../../core/widgets/notes_thread.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../core/utils/upload_rules.dart';
import '../../../../core/widgets/file_name_dialog.dart';
import '../../../../data/mock/mock_users.dart';
import '../../../../data/mock/status_meta.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../../../core/utils/attachment_link.dart';
import '../../../../core/utils/relative_time.dart';
import '../../application/providers/attachments_providers.dart';
import '../../application/providers/audit_log_providers.dart';
import '../../application/providers/crm_notes_providers.dart';
import '../../application/followup_detail_rules.dart' show deleteTaskMessage;
import '../../application/record_rows.dart';
import '../../../../data/api/status_keys.dart';
import '../../application/providers/crm_catalog_providers.dart';
import '../../application/providers/crm_tasks_providers.dart';
import '../../application/providers/leads_providers.dart';
import '../../domain/entities/audit_entry.dart';
import '../../domain/entities/crm_task.dart';
import '../../domain/entities/lead_file.dart';
import '../components/closing_note.dart';
import '../components/crm_async.dart';
import '../components/crm_detail_parts.dart';
import '../components/inline_edit_row.dart';
import 'crm_status_sheet.dart';
import '../components/due_date_change.dart';
import '../components/option_picker_sheet.dart';
import '../components/sla_clocks_section.dart';
import '../sheets/add_sheet_kit.dart';
import '../../domain/entities/crm_catalog.dart';
import '../../../../core/network/network_providers.dart';
import '../../../auth/presentation/components/permission_guard.dart';
import '../../../record_forms/presentation/components/record_forms_card.dart';

/// Task type → Phosphor glyph (mirrors the prototype's TASKTYPES map).
const _taskTypeIcons = <String, IconData>{
  'Task': PhosphorIconsRegular.checkSquare,
  'Call': PhosphorIconsRegular.phone,
  'Email': PhosphorIconsRegular.envelopeSimple,
  'Meeting': PhosphorIconsRegular.usersThree,
  'Deadline': PhosphorIconsRegular.flag,
  'Site visit': PhosphorIconsRegular.mapPin,
  'Quote': PhosphorIconsRegular.fileText,
  'Admin': PhosphorIconsRegular.clipboardText,
  'Follow-up': PhosphorIconsRegular.arrowUUpRight,
};

/// `GET /crm/task-settings/` — read for the reopen rule; null on failure.
final _taskSettingsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  try {
    final body = await ref
        .read(apiServiceProvider)
        .get('/crm/task-settings/', quiet: true);
    return body is Map ? Map<String, dynamic>.from(body) : null;
  } on Object {
    return null;
  }
});

/// Webapp `relatedModelLabel`.
String relatedModelLabel(String? model) =>
    switch ((model ?? '').toLowerCase()) {
      'lead' => 'Lead',
      'customer' => 'Customer',
      'product' => 'Product',
      'quotation' => 'Quote',
      'issue' => 'Ticket',
      'contact' || 'organization_contact' => 'Contact',
      'deal' => 'Deal',
      '' => 'Record',
      final m => m
          .split('_')
          .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
          .join(' '),
    };

class TaskDetailScreen extends ConsumerStatefulWidget {
  const TaskDetailScreen({super.key});

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  int _tab = 0; // 0 = Description, 1 = Files
  bool _uploading = false;
  final _notesKey = GlobalKey<NotesThreadState>();

  /// Drives [_focusNotes] — the page list has to be scrollable from code for
  /// the notes card to be reachable before it has been built.
  final ScrollController _notesScrollCtrl = ScrollController();

  @override
  void dispose() {
    _notesScrollCtrl.dispose();
    super.dispose();
  }

  /// Scrolls the notes card into view and focuses the composer (#13).
  /// Scrolls the notes card into view and focuses its composer.
  ///
  /// The page is a lazy [ListView], so when the notes card is below the fold it
  /// has not been built and its key has no context — `ensureVisible` then does
  /// nothing at all, which is why this action looked dead. Nudging the list
  /// towards the end first forces the card to build, and the second pass lands
  /// on it precisely.
  Future<void> _focusNotes() async {
    if (_notesKey.currentContext == null && _notesScrollCtrl.hasClients) {
      await _notesScrollCtrl.animateTo(
        _notesScrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOut,
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final ctx = _notesKey.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 240),
          alignment: 0.05,
          curve: Curves.easeOut);
    }
    _notesKey.currentState?.focusComposer();
  }

  /// Records a status change for an existing task, applying an optimistic
  /// override so the detail + list reflect it immediately. In API mode the write
  /// is awaited: on failure the override is rolled back to its prior value and
  /// the error is surfaced; [successMessage] is toasted only after the write
  /// lands. Mock mode is unchanged (optimistic + success toast).
  ///
  /// Closing may need approval (Unified Approvals): [typeCode] is the target
  /// lane's status type and [label] its name, for the "This needs approval"
  /// comment. A move the server holds keeps the task's status, so the
  /// optimistic override is rolled back and the shell says it is waiting.
  Future<void> _setStatus(String id, String status, String successMessage,
      {String? typeCode, String? label}) async {
    var requestNote = '';
    if (ApiConfig.apiEnabled) {
      final note = await approvalNoteForClose(context, ref,
          module: ApprovalModules.task,
          objectId: id,
          statusCode: typeCode ?? (status == 'done' ? 'completed' : null),
          statusLabel: label ?? 'the new status');
      if (note == null || !mounted) return;
      requestNote = note;
    }
    final prev = ref.read(crmTaskStatusOverrideProvider);
    ref.read(crmTaskStatusOverrideProvider.notifier).state = {
      ...prev,
      id: status
    };
    void rollback() {
      final rolled = {...ref.read(crmTaskStatusOverrideProvider)};
      if (prev.containsKey(id)) {
        rolled[id] = prev[id]!;
      } else {
        rolled.remove(id);
      }
      ref.read(crmTaskStatusOverrideProvider.notifier).state = rolled;
    }

    if (ApiConfig.apiEnabled) {
      var held = false;
      try {
        held = await ref
            .read(crmTasksRepositoryProvider)
            .setTaskStatusByKey(id, status, requestNote: requestNote);
      } on AppError catch (e) {
        rollback();
        if (!mounted) return;
        // The org wants a closing note first (UI/UX audit #05 / #59): the
        // same "Add note & complete" dialog as Lead › Activity, instead of
        // only flashing the refusal.
        if (status == 'done' && needsClosingNote(e)) {
          final task = ref.read(taskRowProvider(id)).valueOrNull;
          final done = await completeWithClosingNote(context, ref,
              taskId: id,
              title: '${task?['title'] ?? ''}'.trim(),
              followup: false,
              cause: e,
              complete: () => ref
                  .read(crmTasksRepositoryProvider)
                  .setTaskStatusByKey(id, 'done', requestNote: requestNote));
          if (done && mounted) {
            ref.invalidate(taskRowProvider(id));
            ref.invalidate(crmTasksProvider);
            ref.invalidate(leadTasksProvider);
            _refreshAudit(id);
          }
          return;
        }
        // Webapp: the server's own words, without the `status:` prefix.
        ref.read(apiServiceProvider).handled(e);
        ref.read(toastProvider.notifier).showError(_bare(e));
        return;
      }
      if (held) {
        rollback();
        ref.invalidate(taskRowProvider(id));
        return;
      }
      // The info panel reads the raw record, so the optimistic override alone
      // would leave its Status row showing the old value until a refetch. This
      // is what made a status change look like it had not applied.
      ref.invalidate(taskRowProvider(id));
      ref.invalidate(crmTasksProvider);
      // The lead detail Tasks tab reads its own per-lead family, which neither
      // of the above touches — without this it keeps serving the pre-change
      // record after popping back.
      ref.invalidate(leadTasksProvider);
      _refreshAudit(id);
    }
    ref.read(toastProvider.notifier).show(successMessage);
  }

  /// An error's first field message (no `field:` prefix), else its message.
  static String _bare(AppError e) {
    for (final v in (e.fieldErrors ?? const <String, List<String>>{}).values) {
      if (v.isNotEmpty) return v.first;
    }
    return e.message;
  }

  /// Webapp reopen rule: a completed task stays completed while the org's
  /// task setting `reopen_completed_tasks` is off.
  static const reopenOffHint =
      'Reopening completed tasks is turned off (Settings → CRM Settings → Task Settings).';

  bool _reopenBlocked(bool done) {
    if (!done) return false;
    final settings = ref.watch(_taskSettingsProvider).valueOrNull;
    return settings != null && settings['reopen_completed_tasks'] != true;
  }

  /// PATCH one or more fields; due-date moves go through the reason flow.
  Future<void> _patch(CrmTask task, Map<String, dynamic> fields,
      {String success = 'Task updated',
      String dateKey = 'due_date',
      String fieldLabel = 'Due date'}) async {
    final row = ref.read(taskRowProvider(task.id)).valueOrNull;
    final hadDate = '${row?[dateKey] ?? ''}'.isNotEmpty;
    try {
      final r = await writeWithDueDateFlow(context, ref,
          path: ApiEndpoints.crmTask(task.id),
          fields: fields,
          hadDate: hadDate,
          dateKey: dateKey,
          fieldLabel: fieldLabel);
      if (r == DueDateWrite.cancelled || !mounted) return;
      if (r == DueDateWrite.saved)
        ref.read(toastProvider.notifier).show(success);
    } on AppError catch (e) {
      if (!mounted) return;
      ref.read(apiServiceProvider).handled(e);
      ref.read(toastProvider.notifier).showError(e.statusCode == 403 &&
              e.code == 'committed_due_date_locked'
          ? 'The committed date is locked. Only admins and Executive Leadership can change it.'
          : _bare(e));
      return;
    }
    ref.invalidate(taskRowProvider(task.id));
    ref.invalidate(crmTasksProvider);
    ref.invalidate(leadTasksProvider);
    _refreshAudit(task.id);
  }

  /// Webapp: the audit row lands a moment after the write, so the log is read
  /// again at ~0.8, 1.8 and 3.2 s.
  void _refreshAudit(String id) {
    for (final ms in const [800, 1800, 3200]) {
      Future<void>.delayed(Duration(milliseconds: ms), () {
        if (mounted) ref.invalidate(taskActivityLogProvider(id));
      });
    }
  }

  /// Copies a task: the same record, re-posted as a new one.
  ///
  /// Built from the **record**, not the mapped entity, so fields the entity
  /// drops (description, due time, duration, team) come along too.
  Future<void> _duplicate(CrmTask task) async {
    final toast = ref.read(toastProvider.notifier);
    final row = ref.read(taskRowProvider(task.id)).valueOrNull;
    if (row == null) {
      toast.show('Still loading this task — try again in a moment');
      return;
    }
    final related = row['related_to'];
    try {
      await ref.read(crmTasksRepositoryProvider).createTask({
        'title': '${row['title'] ?? task.title} (copy)',
        'task_type': row['task_type'] ?? task.type,
        'description': row['description'] ?? '',
        'due_date': row['due_date'] ?? '',
        'due_time': row['due_time'] ?? '',
        // Carry the link so the copy sits beside the original.
        if (related is Map && related['model'] != null)
          'related_to': related['model'],
        if (related is Map && related['id'] != null)
          'related_to_id': related['id'],
      });
    } on AppError catch (e) {
      toast.showError(e.message);
      return;
    }
    ref.invalidate(crmTasksProvider);
    ref.invalidate(leadTasksProvider);
    toast.show('Task duplicated');
  }

  /// Deleting is irreversible, so it asks first.
  Future<void> _confirmDelete(CrmTask task) async {
    // The confirm names how many notes and files go with the task (webapp).
    final notes = ref
        .read(crmNotesProvider(CrmNotesSeed(
            'TASK-${task.id}', () => <NoteEntry>[],
            apiModel: 'task')))
        .length;
    // Loaded on demand, like the webapp, so the count is there when the dialog
    // opens; a slow or failed fetch just falls back to the generic sentence.
    int? files = ref.read(taskFilesProvider(task.id)).valueOrNull?.length;
    if (files == null) {
      try {
        files = (await ref
                .read(taskFilesProvider(task.id).future)
                .timeout(const Duration(seconds: 3)))
            .length;
      } on Object {
        files = null;
      }
      if (!mounted) return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text(deleteTaskMessage('task', notes, files)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final toast = ref.read(toastProvider.notifier);
    try {
      await ref.read(crmTasksRepositoryProvider).deleteTask(task.id);
    } on AppError catch (e) {
      toast.showError(e.message);
      return;
    }
    ref.invalidate(crmTasksProvider);
    ref.invalidate(leadTasksProvider);
    toast.show('Task deleted');
    if (mounted) context.pop();
  }

  void _openTaskMenu(CrmTask task, bool done) {
    final canUpdate = hasPermission(ref, 'task', PermVerb.update);
    final canCreate = hasPermission(ref, 'task', PermVerb.create);
    final canDelete = hasPermission(ref, 'task', PermVerb.delete);
    showActionMenu(
      context,
      actions: [
        MenuAction(
          icon: PhosphorIconsRegular.pencilSimple,
          label: 'Edit task',
          enabled: !done && canUpdate,
          sublabel: done
              ? 'Task is done'
              : canUpdate
                  ? null
                  : permissionCopy(PermVerb.update),
          onTap: () => context.push('${Routes.editCrmTask}?id=${task.id}'),
        ),
        MenuAction(
            icon: PhosphorIconsRegular.copy,
            label: 'Duplicate task',
            enabled: canCreate,
            sublabel: canCreate ? null : permissionCopy(PermVerb.create),
            onTap: () => _duplicate(task)),
        MenuAction(
            icon: PhosphorIconsRegular.notePencil,
            label: 'Add note',
            onTap: _focusNotes),
        MenuAction(
            icon: PhosphorIconsRegular.trash,
            label: 'Delete task',
            destructive: true,
            enabled: canDelete,
            sublabel: canDelete ? null : permissionCopy(PermVerb.delete),
            onTap: () => _confirmDelete(task)),
      ],
    );
  }

  /// Pull-to-refresh: the task, its raw row (which the schema-driven info panel
  /// renders from), attachments, notes, audit trail and the org's detail layout.
  ///
  /// The status override is cleared too — it exists only to bridge the gap
  /// between an optimistic tick and the refetch, and keeping it would let a
  /// local guess win over what the server just said.
  Future<void> _refresh(String id) async {
    ref
        .read(crmTaskStatusOverrideProvider.notifier)
        .update((s) => {...s}..remove(id));
    ref.invalidate(crmTasksProvider);
    ref.invalidate(taskRowProvider(id));
    ref.invalidate(taskFilesProvider(id));
    ref.invalidate(taskActivityLogProvider(id));
    ref.invalidate(taskDetailSchemaFutureProvider);
    // The notifier loads in its constructor, so dropping the family is what
    // re-reads the thread.
    ref.invalidate(crmNotesProvider);
    await settle([
      ref.read(crmTasksProvider.future),
      ref.read(taskRowProvider(id).future),
      ref.read(taskFilesProvider(id).future),
      ref.read(taskDetailSchemaFutureProvider.future),
    ]);
  }

  /// Wraps a loading / error / not-found state under the section app bar so the
  /// back control stays available in every state.
  Widget _stateScaffold(Widget child) => Container(
        color: AppColors.bgDetail,
        child: Column(
          children: [
            DetailAppBar(section: 'Task', onBack: () => context.pop()),
            Expanded(child: child),
          ],
        ),
      );

  /// "Task not found" with a way back to the list, which is refreshed so the stale
  /// row disappears too.
  Widget _notFound(BuildContext context) => EmptyState(
        icon: PhosphorIconsRegular.checkSquare,
        title: 'Task not found',
        body: 'It may have been deleted or moved.',
        ctaLabel: 'Go to tasks',
        onCta: () {
          ref.invalidate(crmTasksProvider);
          context.pop();
        },
      );

  @override
  Widget build(BuildContext context) {
    final id = GoRouterState.of(context).uri.queryParameters['id'] ?? '';
    final async = ref.watch(crmTasksProvider);
    return async.when(
      loading: () => _stateScaffold(const DetailSkeleton()),
      error: (e, _) => _stateScaffold(
        ErrorState.forError(crmAppError(e),
            onRetry: () => ref.invalidate(crmTasksProvider)),
      ),
      data: (_) => _buildTask(context, id),
    );
  }

  Widget _buildTask(BuildContext context, String id) {
    final task = ref.watch(crmTaskByIdProvider(id));
    if (task == null) return _stateScaffold(_notFound(context));
    // The row above comes from the loaded list, which can outlive the record:
    // ask the record endpoint, and show the webapp's not-found state on a 404.
    final gone = ref
            .watch(
                recordGoneProvider(RecordProbe(ApiEndpoints.crmTask(task.id))))
            .valueOrNull ??
        false;
    if (gone) return _stateScaffold(_notFound(context));

    // The org's own lane name ("Open", "Cancelled"), not the built-in bucket
    // it folds into — the same vocabulary the Tasks list and its tabs use.
    final meta = crmTaskStatusMeta(
        task, ref.watch(taskStatusCatalogProvider).valueOrNull ?? const []);
    final assignee = MockUsers.of(task.assignee);
    final leads = ref.watch(leadsProvider).valueOrNull ?? const [];
    final lead = task.leadId == null
        ? null
        : leads.where((l) => l.id == task.leadId).firstOrNull;
    final done = task.status == 'done';

    // Notes thread (#13) — tasks start with an empty thread; the shared
    // composer stays usable regardless of the task's status.
    final notesSeed =
        CrmNotesSeed('TASK-${task.id}', () => <NoteEntry>[], apiModel: 'task');
    final notes = ref.watch(crmNotesProvider(notesSeed));

    // The notes composer lives inside the list below. With the keyboard up the
    // sticky Mark-complete bar would sit between it and the keys, so it stands
    // down until the field is dismissed.
    final keyboardOpen = KeyboardVisibility.of(context);

    return Container(
      color: AppColors.bgDetail,
      child: Column(
        children: [
          DetailAppBar(
            section: 'Task',
            name: task.title,
            onBack: () => context.pop(),
            trailing: DetailIconAction(
              icon: PhosphorIconsBold.dotsThreeVertical,
              onTap: () => _openTaskMenu(task, done),
            ),
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: () => _refresh(task.id),
              child: ListView(
                controller: _notesScrollCtrl,
                // Dragging the page puts the keyboard away — the only other exit
                // from the notes composer was submitting or leaving the screen.
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 24.h),
                children: [
                  _titleCard(task, meta),
                  // Webapp: SLA clocks then the pending due-date banner, under
                  // the header.
                  SizedBox(height: 14.h),
                  LeadSlaClocks(leadId: task.id, module: 'task'),
                  PendingDueDateBanner(
                      pending: ref
                              .watch(taskRowProvider(task.id))
                              .valueOrNull?['pending_due_date_change'] is Map
                          ? Map<String, dynamic>.from(ref
                              .watch(taskRowProvider(task.id))
                              .valueOrNull!['pending_due_date_change'] as Map)
                          : null),
                  ApprovalBanner(
                      module: ApprovalModules.task, objectId: task.id),
                  _relatedRecordCard(task, lead),
                  SizedBox(height: 14.h),
                  _infoCard(task, assignee),
                  SizedBox(height: 14.h),
                  _peopleCard(task),
                  SizedBox(height: 14.h),
                  _descFilesCard(task, lead),
                  // §9.19.4 (D4): CRM tasks take checklists (and forms if a
                  // template allows); follow-ups have their own screen.
                  RecordFormsCard(
                    record: (kind: 'task', id: task.id),
                    kinds: const ['checklist', 'form'],
                  ),
                  SizedBox(height: 14.h),
                  NotesThread(
                    author: ref.watch(noteAuthorProvider),
                    key: _notesKey,
                    notes: notes,
                    onAddNote: (body, atts) => ref
                        .read(crmNotesProvider(notesSeed).notifier)
                        .addNote(body, atts, ref.read(noteAuthorProvider)),
                    onAddReply: (noteId, body) => ref
                        .read(crmNotesProvider(notesSeed).notifier)
                        .addReply(noteId, body, ref.read(noteAuthorProvider)),
                    // Webapp NotesPanel (`task`): Tag, @mention from the org's
                    // user directory, and Insert.
                    webappToolbar: true,
                    noteTypes:
                        ref.watch(noteTypesProvider).valueOrNull ?? const [],
                    mentionables:
                        ref.watch(taskMentionUsersProvider).valueOrNull ??
                            const [],
                    onAddTypedNote: (body, atts, typeId, typeName, mentions) =>
                        ref.read(crmNotesProvider(notesSeed).notifier).addNote(
                            body, atts, ref.read(noteAuthorProvider),
                            noteTypeId: typeId,
                            noteTypeName: typeName,
                            mentionedUserIds: mentions),
                  ),
                  SizedBox(height: 14.h),
                  _activityCard(task, meta, assignee),
                ],
              ),
            ),
          ),
          if (!keyboardOpen) _bottomBar(task, done),
        ],
      ),
    );
  }

  Widget _titleCard(CrmTask task, StatusMeta meta) {
    final overdue = task.isOverdue;
    return ClozrCard(
      radius: 18,
      padding: EdgeInsets.all(18.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46.w,
                height: 46.w,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: const Color(0xFFEEF1F4),
                    borderRadius: BorderRadius.circular(13.r)),
                child: Icon(
                    _taskTypeIcons[task.type] ??
                        PhosphorIconsRegular.checkSquare,
                    size: 22.sp,
                    color: AppColors.navy),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title,
                        style: AppText.custom(
                            size: 19,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
                            height: 1.3)),
                    SizedBox(height: 3.h),
                    // Webapp: "<type> · <related>" — never the record's uuid.
                    Text(_subtitle(task),
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: AppColors.textMuted)),
                    SizedBox(height: 5.h),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('Due ${task.due}',
                            style: AppText.custom(
                                size: 12.5,
                                weight: FontWeight.w700,
                                color: AppColors.textSecondary)),
                        if (task.dueNote.isNotEmpty) ...[
                          SizedBox(width: 8.w),
                          Text(task.dueNote,
                              style: AppText.custom(
                                  size: 12,
                                  weight: FontWeight.w700,
                                  color: overdue
                                      ? AppColors.error
                                      : AppColors.warningDeep)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const ClozrDivider(margin: EdgeInsets.symmetric(vertical: 14)),
          Row(
            children: [
              _statusChip(meta, () => _openStatusSheet(task, meta)),
              SizedBox(width: 9.w),
              PriorityPill(priority: task.priority),
            ],
          ),
        ],
      ),
    );
  }

  /// The record's `related_to` (`{model, id, label, reference}`), or null.
  Map<String, dynamic>? _related(CrmTask task) {
    final r = ref.watch(taskRowProvider(task.id)).valueOrNull?['related_to'];
    return r is Map && r['id'] != null ? Map<String, dynamic>.from(r) : null;
  }

  String _subtitle(CrmTask task) {
    // The list row may omit `task_type`; the record has it.
    final recType =
        '${ref.watch(taskRowProvider(task.id)).valueOrNull?['task_type'] ?? ''}'
            .trim();
    final type =
        recType.isNotEmpty ? recType : (task.type.isEmpty ? 'Task' : task.type);
    final label = '${_related(task)?['label'] ?? ''}'.trim();
    return label.isEmpty || label == 'null' ? type : '$type · $label';
  }

  Widget _statusChip(StatusMeta meta, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        decoration: BoxDecoration(
            color: meta.color.withOpacity(0.09),
            borderRadius: BorderRadius.circular(9.r)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 8.w,
                height: 8.w,
                decoration:
                    BoxDecoration(color: meta.color, shape: BoxShape.circle)),
            SizedBox(width: 7.w),
            Text(meta.label,
                style: AppText.custom(
                    size: 12.5, weight: FontWeight.w700, color: meta.color)),
            SizedBox(width: 6.w),
            Icon(PhosphorIconsBold.caretDown,
                size: 10.sp, color: AppColors.textMuted2),
          ],
        ),
      ),
    );
  }

  /// The org's own lanes when the catalog has loaded, the built-in four
  /// otherwise (mock mode, or a failed fetch).
  ///
  /// The sheet used to offer "To do / In Progress / Blocked / Done" against an
  /// org running Open / In Progress / Completed / Cancelled — so the list you
  /// picked from named lanes the org does not have, and "Blocked" stood in for
  /// "Cancelled".
  void _openStatusSheet(CrmTask task, StatusMeta meta) {
    final statuses =
        ref.read(taskStatusCatalogProvider).valueOrNull ?? const [];
    if (statuses.isEmpty) {
      showCrmStatusSheet(
        context: context,
        ref: ref,
        title: 'Update task status',
        options: const ['todo', 'inprogress', 'blocked', 'done'],
        meta: StatusMeta$.task,
        current: task.status,
        onSelect: (k) => _setStatus(task.id, k, 'Status updated'),
      );
      return;
    }
    final currentName = task.statusName.trim().toLowerCase();
    showCrmStatusSheet(
      context: context,
      ref: ref,
      title: 'Update task status',
      options: [for (final s in statuses) s.name],
      meta: {
        for (final s in statuses)
          s.name: StatusMeta(s.name, crmTaskStatusColor(s)),
      },
      current: statuses
              .where((s) => s.name.trim().toLowerCase() == currentName)
              .map((s) => s.name)
              .firstOrNull ??
          '',
      // The lane's own key is what the tick, the strikethrough and the overdue
      // rule read, so the folded key is what the override carries.
      onSelect: (name) {
        final lane = statuses.firstWhere((s) => s.name == name);
        final key = crmTaskStatusKey(name: lane.name, type: lane.statusType);
        if (_reopenBlocked(task.status == 'done') && key != 'done') {
          ref.read(toastProvider.notifier).show(reopenOffHint);
          return;
        }
        _setStatus(task.id, key, 'Status updated',
            typeCode: lane.statusType, label: lane.name);
      },
    );
  }

  /// The record's link (webapp Related card), or the internal-task note.
  Widget _relatedRecordCard(CrmTask task, dynamic lead) {
    final r = _related(task);
    if (r == null) {
      if (lead != null)
        return Padding(
            padding: EdgeInsets.only(top: 14.h), child: _relatedCard(lead));
      return Padding(
        padding: EdgeInsets.only(top: 14.h),
        child: Text('Internal task — not linked to any record.',
            style: AppText.caption()),
      );
    }
    final model = '${r['model'] ?? ''}'.toLowerCase();
    final label = relatedModelLabel(model);
    final ref0 = '${r['reference'] ?? ''}'.trim();
    final caption = ref0.isEmpty || ref0 == 'null' ? label : '$label · $ref0';
    final name = '${r['label'] ?? ''}'.trim();
    final id = '${r['id']}';
    final route = switch (model) {
      'lead' => '${Routes.leadDetail}?id=$id',
      'customer' => '${Routes.customerDetail}?id=$id',
      'quotation' => '${Routes.quoteDetail}?id=$id',
      _ => null,
    };
    return Padding(
      padding: EdgeInsets.only(top: 14.h),
      child: ClozrCard(
        radius: 18,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
        onTap: route == null ? null : () => context.push(route),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RELATED TO',
                  style: AppText.custom(
                      size: 11,
                      weight: FontWeight.w700,
                      color: AppColors.textPlaceholder,
                      letterSpacing: 0.5)),
              SizedBox(height: 2.h),
              Text(name.isEmpty || name == 'null' ? label : name,
                  style: AppText.custom(
                      size: 15,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              SizedBox(height: 1.h),
              Text(caption, style: AppText.caption()),
            ]),
          ),
          if (route != null)
            Icon(PhosphorIconsBold.caretRight,
                size: 15.sp, color: AppColors.textPlaceholder),
        ]),
      ),
    );
  }

  // ── Owner & assignees (webapp TaskDetailScreen) ──

  Widget _peopleCard(CrmTask task) {
    final row = ref.watch(taskRowProvider(task.id)).valueOrNull;
    if (row == null) return const SizedBox.shrink();
    final owner = row['assigned_to'] is Map ? row['assigned_to'] as Map : null;
    final ownerId = '${owner?['user_id'] ?? ''}';
    String nameOf(Map u) => '${u['full_name'] ?? u['username'] ?? ''}'.trim();
    final assignees = [
      for (final a
          in (row['assignees'] is List ? row['assignees'] as List : const []))
        if (a is Map && a['user_id'] != null) a,
    ];
    final canEdit = hasPermission(ref, 'task', PermVerb.update);
    return ClozrCard(
      radius: 18,
      padding: EdgeInsets.all(18.r),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Owner & assignees',
            style: AppText.custom(
                size: 15,
                weight: FontWeight.w700,
                color: AppColors.textPrimary)),
        SizedBox(height: 10.h),
        Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(owner == null ? 'Unassigned' : nameOf(owner),
                  style: AppText.bodyStrong()),
              Text('Task owner', style: AppText.caption()),
            ]),
          ),
          if (canEdit)
            TextButton(
              onPressed: () => _reassign(task, ownerId),
              child: Text(owner == null ? 'Assign owner' : 'Reassign owner'),
            ),
        ]),
        SizedBox(height: 8.h),
        if (assignees.isEmpty)
          Text('No assignees yet', style: AppText.caption())
        else
          Wrap(spacing: 8.w, runSpacing: 8.h, children: [
            for (final a in assignees)
              Chip(
                avatar: '${a['user_id']}' == ownerId
                    ? Icon(PhosphorIconsFill.circle,
                        size: 8.sp, color: AppColors.navy)
                    : null,
                label: Text(nameOf(a)),
                // The owner chip has no ×: the owner is always an assignee.
                onDeleted: canEdit && '${a['user_id']}' != ownerId
                    ? () => _setAssignees(
                        task,
                        [
                          for (final x in assignees)
                            if (x != a) '${x['user_id']}'
                        ],
                        'Assignee removed')
                    : null,
              ),
          ]),
        if (canEdit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _addAssignee(
                  task, [for (final a in assignees) '${a['user_id']}']),
              icon: Icon(PhosphorIconsBold.plus, size: 14.sp),
              label: const Text('Add assignee'),
            ),
          ),
      ]),
    );
  }

  Future<List<CatalogOption>> _taskUsers() =>
      ref.read(assignableUsersForModuleProvider('task').future);

  Future<void> _reassign(CrmTask task, String currentOwner) async {
    final users = await _taskUsers();
    if (!mounted) return;
    final picked = await showOptionPicker(
      context: context,
      title: 'Reassign task owner',
      options: users,
      selected: {if (currentOwner.isNotEmpty) currentOwner},
    );
    if (picked == null || picked.isEmpty || picked.first == currentOwner)
      return;
    await _patch(task, {'assigned_to': picked.first}, success: 'Owner updated');
  }

  Future<void> _addAssignee(CrmTask task, List<String> current) async {
    final users = [
      for (final u in await _taskUsers())
        if (!current.contains(u.id)) u
    ];
    if (!mounted) return;
    final picked = await showOptionPicker(
      context: context,
      title: 'Add assignee',
      options: users,
      selected: const {},
      emptyNote: 'No more users',
    );
    if (picked == null || picked.isEmpty) return;
    await _setAssignees(task, [...current, picked.first], 'Assignee added');
  }

  Future<void> _setAssignees(CrmTask task, List<String> ids, String success) =>
      _patch(task, {'assignees': ids}, success: success);

  Widget _relatedCard(dynamic lead) {
    return ClozrCard(
      radius: 18,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 15.h),
      onTap: () => context.push('${Routes.leadDetail}?id=${lead.id}'),
      child: Row(
        children: [
          Container(
            width: 42.w,
            height: 42.w,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: Color(0xFFEEF1F4), shape: BoxShape.circle),
            child: Text(lead.initials,
                style: AppText.custom(
                    size: 14, weight: FontWeight.w700, color: AppColors.navy)),
          ),
          SizedBox(width: 13.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RELATED TO',
                    style: AppText.custom(
                        size: 11,
                        weight: FontWeight.w700,
                        color: AppColors.textPlaceholder,
                        letterSpacing: 0.5)),
                SizedBox(height: 2.h),
                Text(lead.company ?? lead.name,
                    style: AppText.custom(
                        size: 15,
                        weight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                SizedBox(height: 1.h),
                Text('Lead · #${lead.id}', style: AppText.caption()),
              ],
            ),
          ),
          Icon(PhosphorIconsBold.caretRight,
              size: 15.sp, color: AppColors.textPlaceholder),
        ],
      ),
    );
  }

  /// The icon for a schema column, by field name. Anything unrecognised — an
  /// org's custom field, or a built-in we have no icon for — gets the neutral
  /// one rather than being dropped.
  static IconData _rowIcon(String name) => switch (name) {
        'task_type' => PhosphorIconsRegular.tag,
        'priority' => PhosphorIconsRegular.flag,
        'due_date' || 'due_time' => PhosphorIconsRegular.calendarBlank,
        'duration' => PhosphorIconsRegular.timer,
        'assigned_to' || 'assignees' => PhosphorIconsRegular.userCircle,
        'assigned_team' => PhosphorIconsRegular.usersThree,
        'related_to' => PhosphorIconsRegular.link,
        'description' => PhosphorIconsRegular.textAlignLeft,
        'status' => PhosphorIconsRegular.circleDashed,
        _ => PhosphorIconsRegular.info,
      };

  /// The built-in rows, used when the org's detail layout has not loaded (and
  /// in mock mode) — the panel as it was before the layout became configurable.
  List<(IconData, String, String)> _fallbackRows(
          CrmTask task, dynamic assignee) =>
      [
        (PhosphorIconsRegular.tag, 'Type', task.type),
        (
          PhosphorIconsRegular.flag,
          'Priority',
          StatusMeta$.priorityLabel(task.priority)
        ),
        (PhosphorIconsRegular.calendarBlank, 'Due date', task.due),
        (PhosphorIconsRegular.userCircle, 'Assigned to', assignee.name),
        (PhosphorIconsRegular.hash, 'Task ID', task.id),
      ];

  /// Saves one edited field of the Task information card
  /// (`PATCH /crm/tasks/{id}/`) — webapp: "Task updated".
  Future<void> _saveField(
      CrmTask task, String key, Object? value, String label) async {
    if (key == 'title') {
      // Webapp: trimmed, capped at 280; blank or unchanged sends nothing.
      var t = '${value ?? ''}'.trim();
      if (t.length > 280) t = t.substring(0, 280);
      if (t.isEmpty || t == task.title) return;
      value = t;
    }
    await _patch(
        task,
        inlineWriteBody(
            key, value, ref.read(taskRowProvider(task.id)).valueOrNull));
  }

  /// Webapp row rules: Name first; title/description/status and the people
  /// (shown in their own sections) left out; Committed due date after Due date.
  static const _skipRows = {
    'title',
    'description',
    'status',
    'assigned_to',
    'assignees',
    'committed_due_date'
  };

  Future<void> _pickRow(CrmTask task, String name, String label,
      Map<String, dynamic>? row) async {
    if (!ensurePermission(ref, 'task', PermVerb.update)) return;
    switch (name) {
      case 'priority':
        final opts = [
          const CatalogOption(id: '__none__', name: 'No priority'),
          ...ref.read(taskPriorityOptionsProvider)
        ];
        final p = await showOptionPicker(
            context: context, title: label, options: opts, selected: const {});
        if (p == null || p.isEmpty) return;
        await _patch(
            task, {'priority': p.first == '__none__' ? null : p.first});
      case 'assigned_team':
        final teams =
            await ref.read(assignableTeamsForModuleProvider('task').future);
        if (!mounted) return;
        final p = await showOptionPicker(
            context: context,
            title: label,
            options: [
              const CatalogOption(id: '__none__', name: 'No team'),
              ...teams
            ],
            selected: const {});
        if (p == null || p.isEmpty) return;
        await _patch(
            task, {'assigned_team': p.first == '__none__' ? null : p.first});
      case 'task_type':
        final p = await showOptionPicker(
            context: context,
            title: label,
            options: ref.read(taskTypeOptionsProvider),
            selected: {task.type});
        if (p == null || p.isEmpty || p.first == task.type) return;
        await _patch(task, {'task_type': p.first});
      case 'due_date':
      case 'committed_due_date':
        final committed = name == 'committed_due_date';
        if (committed && row?['can_change_committed_date'] != true) {
          ref.read(toastProvider.notifier).show(
              'Locked once set; admins and Executive Leadership can change it');
          return;
        }
        final d = await pickSheetDate(context, '${row?[name] ?? ''}');
        if (d == null || !mounted) return;
        await _patch(task, {name: sheetIsoDate(d)},
            dateKey: name,
            fieldLabel: committed ? 'Committed due date' : 'Due date');
    }
  }

  Widget _infoCard(CrmTask task, dynamic assignee) {
    // The org's own layout over the raw record. Both must be present: the
    // schema says which rows, the record supplies their values.
    final schema = ref.watch(taskDetailSchemaProvider);
    final row = ref.watch(taskRowProvider(task.id)).valueOrNull;
    final rows = <(IconData, String, String, dynamic, String)>[];
    if (schema.isEmpty || row == null) {
      for (final r in _fallbackRows(task, assignee)) {
        rows.add((r.$1, r.$2, r.$3, null, ''));
      }
    } else {
      rows.add((
        PhosphorIconsRegular.info,
        'Name',
        task.title,
        schema.column('title'),
        'title'
      ));
      var committedAdded = false;
      void addCommitted() {
        if (committedAdded) return;
        committedAdded = true;
        final v = '${row['committed_due_date'] ?? ''}';
        final moved = rescheduleLabel(row);
        final text = v.isEmpty ? 'Not committed yet' : dueDateLabel(v);
        rows.add((
          PhosphorIconsRegular.lockSimple,
          'Committed due date',
          moved == null ? text : '$text\n$moved',
          null,
          'committed_due_date'
        ));
      }

      for (final r in recordRows(row, schema, skip: _skipRows)) {
        var value = r.value;
        if (r.name == 'duration' && value != '—') value = '$value min';
        if (r.name == 'priority' && row['priority'] is Map)
          value = StatusMeta$.priorityLabel(
              '${(row['priority'] as Map)['name'] ?? value}');
        // The record sends the team as an id; its name rides beside it.
        if (r.name == 'assigned_team' && row['assigned_team'] != null) {
          final name = '${row['assigned_team_name'] ?? ''}'.trim();
          final team = row['assigned_team'];
          value = name.isNotEmpty
              ? name
              : (team is Map ? '${team['name'] ?? value}' : 'Team assigned');
        }
        rows.add((_rowIcon(r.name), r.label, value, r.column, r.name));
        if (r.name == 'due_date') addCommitted();
      }
      addCommitted();
    }
    const pickerRows = {
      'priority',
      'assigned_team',
      'task_type',
      'due_date',
      'committed_due_date'
    };
    return ClozrCard(
      radius: 18,
      padding: EdgeInsets.all(18.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Task information',
              style: AppText.custom(
                  size: 15,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          SizedBox(height: 6.h),
          // Long-press a row to edit it in place; a row that cannot be edited
          // says why rather than ignoring the press.
          for (int i = 0; i < rows.length; i++)
            Builder(builder: (_) {
              final line = Container(
                padding: EdgeInsets.symmetric(vertical: 9.h),
                decoration: BoxDecoration(
                  border: i == rows.length - 1
                      ? null
                      : const Border(
                          bottom: BorderSide(color: Color(0xFFF3F4F5))),
                ),
                child: Row(
                  children: [
                    SizedBox(
                        width: 20.w,
                        child: Icon(rows[i].$1,
                            size: 17.sp, color: AppColors.textPlaceholder)),
                    SizedBox(width: 12.w),
                    SizedBox(
                        width: 92.w,
                        child: Text(rows[i].$2,
                            style: AppText.custom(
                                size: 13,
                                weight: FontWeight.w500,
                                color: AppColors.textMuted))),
                    Expanded(
                      child: Text(rows[i].$3,
                          textAlign: TextAlign.right,
                          style: AppText.custom(
                              size: 13,
                              weight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                    ),
                  ],
                ),
              );
              if (pickerRows.contains(rows[i].$5)) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () =>
                      _pickRow(task, rows[i].$5, rows[i].$2, row),
                  child: line,
                );
              }
              return InlineEditRow(
                label: rows[i].$2,
                display: rows[i].$3,
                column: rows[i].$4,
                rawValue: rows[i].$5 == 'title'
                    ? task.title
                    : rawFieldValue(row, rows[i].$4),
                editForm: 'Edit task',
                canEdit: hasPermission(ref, 'task', PermVerb.update),
                onSave: (key, value) =>
                    _saveField(task, key, value, rows[i].$2),
                onBlocked: (msg) => ref.read(toastProvider.notifier).show(msg),
                child: line,
              );
            }),
        ],
      ),
    );
  }

  Widget _descFilesCard(CrmTask task, dynamic lead) {
    // The task's own description, from the record. This used to be a sentence
    // assembled from the task's other fields — which read as a description the
    // user had written, and was not.
    final row = ref.watch(taskRowProvider(task.id)).valueOrNull;
    final written = (row?['description'] ?? '').toString().trim();
    final desc = written.isNotEmpty ? written : 'No description added yet.';
    return ClozrCard(
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DetailUnderlineTabs(
              labels: const ['Description', 'Files'],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i)),
          if (_tab == 0)
            Padding(
              padding: EdgeInsets.only(top: 12.h),
              child: Text(desc,
                  style: AppText.custom(
                          size: 14,
                          weight: FontWeight.w500,
                          color: AppColors.textLabelAlt)
                      .copyWith(height: 1.6)),
            )
          else
            _filesTab(task),
        ],
      ),
    );
  }

  /// The task's attachments, from the shared polymorphic table.
  Widget _filesTab(CrmTask task) {
    final async = ref.watch(taskFilesProvider(task.id));
    final files = async.valueOrNull ?? const <LeadFile>[];
    return Padding(
      padding: EdgeInsets.only(top: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Loading and error both used to read as "no files attached", which
          // made a list that had simply not arrived look empty.
          if (async.isLoading && files.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 10.h),
              child: Text('Loading files…',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
            )
          else if (async.hasError && files.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 10.h),
              child: Text(crmAppError(async.error!).message,
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.error)),
            )
          else if (files.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 10.h),
              child: Text('No files attached yet.',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
            )
          else
            for (final f in files) _fileRow(f, task),
          SizedBox(height: 10.h),
          GestureDetector(
            onTap: _uploading ? null : () => _uploadFiles(task),
            child: Container(
              height: 40.h,
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10.r),
                  border: Border.all(color: AppColors.borderInput)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(PhosphorIconsRegular.uploadSimple,
                      size: 15.sp, color: AppColors.navy),
                  SizedBox(width: 7.w),
                  Text(_uploading ? 'Uploading…' : 'Upload file',
                      style: AppText.bodyStrong()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One attachment. Tapping it opens the stored file — a row was previously
  /// inert, so an uploaded file could be listed but never viewed.
  Widget _fileRow(LeadFile f, CrmTask task) {
    final uploader = MockUsers.of(f.uploadedBy).name.split(' ').first;
    final meta = [
      f.ext,
      if (uploader.isNotEmpty) uploader,
      if (f.uploadedAt.isNotEmpty) f.uploadedAt,
    ].join(' · ');
    return InkWell(
      onTap: () => _openFile(f),
      borderRadius: BorderRadius.circular(10.r),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8.h),
        child: Row(
          children: [
            Container(
              width: 34.w,
              height: 34.w,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: AppColors.bgChipGrey,
                  borderRadius: BorderRadius.circular(10.r)),
              child: Icon(attachmentIcon(f.ext),
                  size: 17.sp, color: AppColors.textSecondary),
            ),
            SizedBox(width: 11.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.custom(
                          size: 13.5,
                          weight: FontWeight.w600,
                          color: AppColors.textPrimary)),
                  SizedBox(height: 2.h),
                  Text(meta, style: AppText.caption()),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Icon(PhosphorIconsRegular.arrowSquareOut,
                size: 16.sp, color: AppColors.textPlaceholder),
            IconButton(
              tooltip: 'Remove',
              onPressed: () => _removeFile(task, f),
              icon: Icon(PhosphorIconsRegular.trash,
                  size: 16.sp, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  /// Hands one attachment to the OS viewer, reporting why if it cannot be.
  Future<void> _openFile(LeadFile f) async {
    final failure = await openAttachment(f.url);
    if (failure != null && mounted)
      ref.read(toastProvider.notifier).show(failure);
  }

  /// Picks files off the device and uploads each against this task.
  /// Webapp: removes one attachment (`DELETE /crm/attachments/{id}/`).
  Future<void> _removeFile(CrmTask task, LeadFile f) async {
    final toast = ref.read(toastProvider.notifier);
    if (!ApiConfig.apiEnabled) {
      toast.show('Files are removed once the app is connected to the API.');
      return;
    }
    try {
      await ref.read(apiServiceProvider).delete(ApiEndpoints.attachment(f.id));
    } on AppError catch (e) {
      ref.read(apiServiceProvider).handled(e);
      if (mounted) toast.showError(e.bareMessage);
      return;
    }
    if (!mounted) return;
    ref.invalidate(taskFilesProvider(task.id));
    toast.show('File removed');
  }

  Future<void> _uploadFiles(CrmTask task) async {
    if (_uploading) return;
    final toast = ref.read(toastProvider.notifier);

    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: false, // paths only — a large file should not sit in memory
      );
    } on Object catch (e) {
      // A native plugin added since the last full build is not registered on a
      // hot restart, and every call throws. Report it rather than look inert.
      if (mounted) toast.show('Could not open the file picker: $e');
      return;
    }
    if (picked == null || !mounted) return; // cancelled

    // Refuse a wrong type, an empty or an over-limit file before anything is
    // sent — the webapp's validation and messages.
    for (final f in picked.files) {
      final problem = fileProblem(f.name, f.size);
      if (problem.isNotEmpty) {
        toast.showError(problem);
        return;
      }
    }
    final files = [
      for (final f in picked.files)
        if (f.path != null) (path: f.path!, name: f.name),
    ];
    if (files.isEmpty) return;

    // One file: offer its name (the extension stays) like the webapp's dialog.
    if (files.length == 1) {
      final typed = await showFileNameDialog(context, files.first.name);
      if (typed == null || !mounted) return;
      files[0] = (
        path: files.first.path,
        name: storedFileName(typed, files.first.name)
      );
    }

    if (!ApiConfig.apiEnabled) {
      toast.show('Files upload once the app is connected to the API.');
      return;
    }

    setState(() => _uploading = true);
    final repo = ref.read(attachmentsRepositoryProvider);
    var stored = 0;
    String? failure;
    for (final f in files) {
      try {
        final saved = await repo.uploadFile(
          relatedTo: 'task',
          relatedToId: task.id,
          path: f.path,
          name: f.name,
        );
        if (saved != null) stored++;
      } on AppError catch (e) {
        failure = e.message;
        break;
      }
    }
    if (!mounted) return;
    setState(() => _uploading = false);

    if (stored > 0) ref.invalidate(taskFilesProvider(task.id));
    if (failure != null) {
      // Say what did land before what didn't, so a partial batch is not read
      // as a total failure.
      toast.show(stored == 0 ? failure : '$stored uploaded · $failure');
    } else {
      toast.show(stored == 1 ? 'File uploaded' : '$stored files uploaded');
    }
  }

  /// The row styling for one kind of audit event.
  static ActivityItem _activityRow(AuditEntry e) {
    final (icon, tone, bg) = switch (e.kind) {
      AuditEventKind.created => (
          PhosphorIconsRegular.plusCircle,
          AppColors.textMuted2,
          AppColors.bgChipGrey
        ),
      AuditEventKind.statusChanged => (
          PhosphorIconsRegular.arrowsClockwise,
          AppColors.blueBright,
          AppColors.tintBlue
        ),
      AuditEventKind.noteAdded => (
          PhosphorIconsRegular.note,
          AppColors.success,
          AppColors.tintGreen
        ),
      AuditEventKind.childAdded => (
          PhosphorIconsRegular.paperclip,
          AppColors.warningDeep,
          AppColors.tintAmber
        ),
      AuditEventKind.deleted => (
          PhosphorIconsRegular.trash,
          AppColors.error,
          AppColors.bgChipGrey
        ),
      _ => (
          PhosphorIconsRegular.pencilSimple,
          AppColors.textMuted2,
          AppColors.bgChipGrey
        ),
    };
    return ActivityItem(
        icon: icon,
        tone: tone,
        bg: bg,
        title: e.title,
        sub: e.subtitle,
        time: relativeTime(e.at));
  }

  Widget _activityCard(CrmTask task, StatusMeta meta, dynamic assignee) {
    // The task's real audit trail. It refetches off the API write tick, so an
    // edit, a status change, a note or an upload all land here without this
    // card being told about each one.
    final entries =
        ref.watch(taskActivityLogProvider(task.id)).valueOrNull ?? const [];
    if (entries.isEmpty) return const SizedBox.shrink();
    final items = [for (final e in entries) _activityRow(e)];
    return ClozrCard(
      radius: 18,
      padding: EdgeInsets.fromLTRB(16.r, 16.r, 16.r, 6.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(PhosphorIconsRegular.pulse,
                  size: 16.sp, color: AppColors.textLabelAlt),
              SizedBox(width: 7.w),
              Text('Activity',
                  style: AppText.custom(
                      size: 15,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
            ],
          ),
          SizedBox(height: 12.h),
          ActivityTimeline(items: items),
        ],
      ),
    );
  }

  Widget _bottomBar(CrmTask task, bool done) {
    return Container(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 22.h),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.borderCardSoft)),
      ),
      child: Row(
        children: [
          // The pencil beside Mark complete opens the same edit screen as the
          // menu's "Edit task" — it read as an edit affordance either way.
          GestureDetector(
            onTap: () {
              if (ensurePermission(ref, 'task', PermVerb.update)) {
                context.push('${Routes.editCrmTask}?id=${task.id}');
              }
            },
            child: Container(
              width: 48.w,
              height: 48.w,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(color: AppColors.borderInput)),
              child: Icon(PhosphorIconsRegular.pencilSimple,
                  size: 21.sp, color: AppColors.navy),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (_reopenBlocked(done)) {
                  ref.read(toastProvider.notifier).show(reopenOffHint);
                  return;
                }
                _setStatus(task.id, done ? 'todo' : 'done',
                    done ? 'Task reopened' : 'Task marked complete');
              },
              child: Opacity(
                opacity: _reopenBlocked(done) ? 0.5 : 1,
                child: Container(
                  height: 48.h,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done ? AppColors.tintGreen : AppColors.navy,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          done
                              ? PhosphorIconsFill.checkCircle
                              : PhosphorIconsBold.check,
                          size: 17.sp,
                          color: done ? AppColors.success : AppColors.white),
                      SizedBox(width: 8.w),
                      Text(done ? 'Completed · reopen' : 'Mark complete',
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w700,
                              color:
                                  done ? AppColors.success : AppColors.white)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}
