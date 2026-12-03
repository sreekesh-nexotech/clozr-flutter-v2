import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/detail_app_bar.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../data/api/roster.dart';
import '../../../../data/mock/mock_users.dart';
import '../../../../data/mock/status_meta.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../../core/utils/phone_rules.dart';
import '../../../../core/widgets/phone_controller.dart';
import '../../../../core/widgets/phone_input_field.dart';
import '../../application/providers/lead_schema_providers.dart';
import '../../application/providers/leads_providers.dart';
import '../../domain/entities/lead.dart';
import '../../domain/entities/lead_schema.dart';
import '../../infrastructure/data_sources/remote/leads_remote_ds.dart';
import '../components/crm_async.dart';
import '../components/duplicate_notice.dart';
import '../components/lead_schema_form.dart';
import '../../../../app/router/routes.dart';
import '../../application/providers/crm_catalog_providers.dart';
import '../components/lead_lifecycle_sheets.dart';
import '../../../../core/network/network_providers.dart';
import '../../../document_scan/application/doc_scan_providers.dart';
import '../../../document_scan/application/scan_prefill.dart';
import '../../../document_scan/domain/doc_scan.dart';
import '../../../document_scan/presentation/scan_document_sheet.dart';

/// Add lead — a grouped form (Contact / Deal / Qualification / Schedule /
/// Pipeline). Static submit validates name + phone, then toasts and pops.
///
/// Doubles as **Edit lead** when opened with `?id=<lead_id>` (from the lead
/// detail screen's overflow menu and its sticky-bar edit affordance): the form
/// prefills from the record and saves with `PATCH` instead of creating a
/// second lead.
class AddLeadScreen extends ConsumerStatefulWidget {
  const AddLeadScreen({super.key});

  @override
  ConsumerState<AddLeadScreen> createState() => _AddLeadScreenState();
}

class _AddLeadScreenState extends ConsumerState<AddLeadScreen> {
  final _name = TextEditingController();
  final _phone = PhoneController();
  final _email = TextEditingController();
  final _company = TextEditingController();
  final _project = TextEditingController();
  final _value = TextEditingController();
  final _industry = TextEditingController();
  final _website = TextEditingController();
  final _employees = TextEditingController();
  final _revenue = TextEditingController();
  final _territory = TextEditingController();
  final _fitout = TextEditingController();
  final _nextFu = TextEditingController();
  final _expClose = TextEditingController();
  final _source = TextEditingController(text: 'Website');
  final _note = TextEditingController();

  String _owner = 'am';
  String _status = 'new';
  bool _showErrors = false;

  /// Reads the schema-driven form's values at submit time.
  final _formKey = GlobalKey<LeadSchemaFormState>();

  /// True while a save is in flight, so the button can't be double-tapped into
  /// two writes.
  bool _saving = false;

  /// The org's duplicate rule matched: refused ([_dupBlocked]) or saved with
  /// a warning, in which case [_createdId] is the lead that was saved.
  LeadDuplicate? _dup;
  bool _dupBlocked = false;
  String? _createdId;
  final _scroll = ScrollController();

  /// Newer record version learned from a 412, used for the next save.
  String? _version;

  /// The document scan applied to this form (Add only), kept for the save:
  /// values for lead fields the form does not show, and the marker keys that
  /// let the server log the scan on the lead and stamp consent (§5.8.6).
  _ScanFill? _scan;

  /// Whether the record has been copied into the fields yet. One-shot, so a
  /// late-arriving detail fetch never overwrites what the user has typed.
  bool _prefilled = false;

  /// The lead being edited — empty for the Add case.
  String get _editingId =>
      GoRouterState.of(context).uri.queryParameters['id'] ?? '';

  /// The form's values (JSON) the moment the user first touched it. Compared
  /// with the current values on system back to tell whether anything was
  /// typed — taken at the first touch so a late-arriving default or prefill is
  /// not mistaken for an edit.
  String? _baseline;

  String _snapshot() {
    try {
      return jsonEncode(
          _formKey.currentState?.payload ?? const <String, dynamic>{});
    } on Object {
      return '';
    }
  }

  bool get _dirty => _baseline != null && _snapshot() != _baseline;

  /// System back / swipe, as the webapp's Modal on an accidental dismissal:
  /// asks "Discard changes?" when something was typed. UAT: Cancel and the
  /// header arrow go through the same guard (they used to close at once).
  Future<void> _onSystemBack() async {
    if (_saving) return;
    if (!_dirty) {
      context.pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
        title: Text('Discard changes?',
            style: AppText.custom(
                size: 17,
                weight: FontWeight.w800,
                color: AppColors.textPrimary)),
        content: Text(
            'You have unsaved changes. If you close now, they will be lost.',
            style: AppText.body(color: AppColors.textMuted)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Keep editing',
                  style: AppText.bodyStrong(color: AppColors.textLabelAlt))),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Discard',
                  style: AppText.bodyStrong(color: AppColors.error))),
        ],
      ),
    );
    if (discard == true && mounted) context.pop();
  }

  /// Copies the record into the form, once.
  ///
  /// Runs from build rather than initState because the lead comes from a
  /// provider that may still be loading, and the route's query parameters are
  /// not readable until the widget is in the tree.
  void _prefillFrom(Lead? lead) {
    if (_prefilled || lead == null) return;
    _prefilled = true;
    _name.text = lead.name;
    // The record's own country + national digits, split from the stored
    // E.164 value ("+917045090267") once the country catalog has loaded —
    // see [PhoneController.seedOnce].
    _phone.setPendingSeed(lead.phone);
    _email.text = lead.email;
    _company.text = lead.company ?? '';
    _project.text = lead.project;
    _value.text = lead.value == '—' ? '' : lead.value;
    _industry.text = lead.industry;
    _website.text = lead.website;
    _territory.text = lead.territory;
    _source.text = lead.source;
    _owner = lead.owner;
    _status = lead.status;
    // Painting is already under way; defer the rebuild past this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    // Webapp: the Add lead modal refetches its option lists each time it
    // opens. The catalogs live for the session here, so a team (or source,
    // status, territory, product) added since was missing until a restart.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final p in [
        teamCatalogProvider,
        leadSourceCatalogProvider,
        leadStatusCatalogProvider,
        territoryCatalogProvider,
        productCatalogProvider
      ]) {
        ref.invalidate(p);
      }
    });
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _email,
      _company,
      _project,
      _value,
      _industry,
      _website,
      _employees,
      _revenue,
      _territory,
      _fitout,
      _nextFu,
      _expClose,
      _source,
      _note
    ]) {
      c.dispose();
    }
    _phone.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _nameOk => _name.text.trim().isNotEmpty;

  /// Required here, so a complete number for whichever country is selected —
  /// see [PhoneController.isComplete] / [PhoneRules].
  bool get _phoneOk => _phone.isComplete;
  bool get _projectOk => _project.text.trim().isNotEmpty;

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _showErrors = true;
      // A blocked match is re-checked by this attempt.
      if (_dupBlocked) _dup = null;
    });

    final schema = ref.read(leadDetailSchemaProvider);
    final dynamicForm = schema.editableColumns.isNotEmpty;

    // The built-in layout validates its own required boxes. The schema-driven
    // one does not: which fields are mandatory is the org's call, and the API
    // is the only thing that actually knows — so let it answer and surface the
    // field error rather than inventing rules the org never set.
    if (!dynamicForm && (!_nameOk || !_phoneOk || !_projectOk)) {
      ref
          .read(toastProvider.notifier)
          .show('Please complete the required fields');
      return;
    }
    // The schema-driven layout has no boxes of its own to validate — it just
    // renders whatever the org configured — so the same friendly checks are
    // asked of the form itself, which knows which of its fields are name/phone.
    if (dynamicForm) {
      final errors = _formKey.currentState?.validate() ?? const <String>[];
      if (errors.isNotEmpty) {
        // Shown under each field by the form; the toast repeats the first.
        ref.read(toastProvider.notifier).showError(errors.first);
        return;
      }
    }

    final editingId = _editingId;
    final editing = editingId.isNotEmpty;
    final done = editing ? 'Lead updated' : 'Lead created';

    if (!ApiConfig.apiEnabled) {
      ref.read(toastProvider.notifier).show(done);
      context.pop();
      return;
    }

    // The org's layout is also the org's writable set, so when it is available
    // it decides the payload. The hand-written map stays as the fallback for a
    // failed schema fetch.
    var fields = dynamicForm
        ? (_formKey.currentState?.payload ?? const <String, dynamic>{})
        : LeadsRemoteDataSource.leadWriteFields(
            name: _name.text,
            company: _company.text,
            email: _email.text,
            phone: _phone.toE164() ?? '',
            website: _website.text,
          );
    if (fields.isEmpty) {
      ref.read(toastProvider.notifier).show('Nothing to save');
      return;
    }
    // Scanned values for fields the form does not show go along too; whatever
    // the form itself holds wins.
    final scan = _scan;
    if (scan != null && _editingId.isEmpty) {
      final formCustom = fields['custom_fields'];
      fields = {
        ...scan.extraStandard,
        ...fields,
        if (scan.extraCustom.isNotEmpty)
          'custom_fields': {
            ...scan.extraCustom,
            if (formCustom is Map) ...Map<String, dynamic>.from(formCustom),
          },
        ...scanMarkerKeys(scan.templateKey, scan.consent),
      };
    }

    // A Lost stage needs its reason (webapp: "Choose a lost reason." under the
    // status on Add lead) — asked here rather than letting the server refuse.
    final statusValue = fields['status_id'] ?? fields['status'];
    if (statusValue != null && fields['lost_reason'] == null) {
      final stage = ref
          .read(leadStatusesProvider)
          .where((s) => s.id == '$statusValue')
          .firstOrNull;
      if (stage?.statusType == 'lost') {
        final lost = await showLostReasonSheet(context,
            kind: 'lead', recordId: editingId, statusName: stage!.name);
        if (lost == null || !mounted) return;
        fields = {...fields, ...lost.toBody()};
      }
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(leadsRepositoryProvider);
      LeadDuplicate? warned;
      String? createdId;
      if (editing) {
        // The version the form was filled from goes out as `If-Match`, so a
        // lead changed elsewhere since is refused rather than overwritten.
        await repo.updateLead(editingId, fields,
            version: _version ?? _rowVersion(editingId));
      } else {
        final created = await repo.createLead(fields);
        // Webapp `warn` policy: the 201 carries the match under `warnings`.
        warned = LeadDuplicate.fromWarnings(created?.raw['warnings']);
        createdId = created?.id;
      }
      if (!mounted) return;
      // Both ownership scopes can contain the lead — refresh either view.
      ref.invalidate(leadsScopedProvider);
      if (warned != null) {
        // Saved, but kept open on the matches with a single "Done".
        setState(() {
          _saving = false;
          _dup = warned;
          _dupBlocked = false;
          _createdId = createdId;
        });
        _scrollToTop();
        ref
            .read(toastProvider.notifier)
            .show('Lead created — possible duplicate');
        return;
      }
      // An edit also moves the record the detail screen is showing behind us.
      if (editing) {
        ref.invalidate(leadDetailProvider(editingId));
        // The edit form seeds its boxes from the record row; without this the
        // next "Edit lead" still showed the pre-save values and saving them
        // failed as a stale write (UAT: rename "T" -> "UAT test duplicate").
        ref.invalidate(leadRowProvider(editingId));
      }
      ref.read(toastProvider.notifier).show(done);
      // A new lead opens on its detail page (UI/UX audit #32), as a new
      // project does; an edit returns to where it came from.
      if (!editing && createdId != null && createdId.isNotEmpty) {
        context.pushReplacement('${Routes.leadDetail}?id=$createdId');
        return;
      }
      context.pop();
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (editing && e.statusCode == 412) {
        // Nothing was written. Keep everything typed, show who changed it, and
        // move to the newer version: only the fields edited here are sent, so
        // saving again applies them on top of that change instead of undoing it.
        final current = e.extra?['current_updated_at'];
        if (current is String && current.isNotEmpty) _version = current;
        ref.invalidate(leadDetailProvider(editingId));
        ref
            .read(toastProvider.notifier)
            .showError('Changed elsewhere — ${e.message}');
        return;
      }
      final dup = LeadDuplicate.parse(e.extra?['duplicate']);
      if (!editing && dup != null) {
        ref.read(apiServiceProvider).handled(e);
        setState(() {
          _dup = dup;
          _dupBlocked = true;
        });
        _scrollToTop();
        ref.read(toastProvider.notifier).showError('This lead already exists');
        return;
      }
      // Webapp: each field error goes under its input (scrolled to), and the
      // toast carries the server's own words without the `field:` prefix.
      final fieldErrors = e.fieldErrors ?? const <String, List<String>>{};
      final firsts = {
        for (final f in fieldErrors.entries)
          if (f.value.isNotEmpty) f.key: f.value.first,
      };
      if (firsts.isNotEmpty) _formKey.currentState?.showErrors(firsts);
      // Explained here (under the field, without the `field:` prefix), so the
      // shell's raw failure toast stands down.
      ref.read(apiServiceProvider).handled(e);
      ref.read(toastProvider.notifier).showError(firsts.isNotEmpty
          ? firsts.values.first
          : (e.message.isEmpty
              ? (editing
                  ? 'Could not save your change.'
                  : 'Could not create the lead.')
              : e.message));
    }
  }

  /// Scan a document and copy what was read into the form. Inputs the form
  /// shows are filled (overwriting what was typed); the rest is kept for the
  /// save. The person still reviews and saves the form as usual.
  Future<void> _scanDocument() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final outcome = await showScanDocumentSheet(context, forUpdate: false);
    if (outcome == null || !mounted) return;
    final form = _formKey.currentState;
    if (form == null) return;
    final result = outcome.result;
    final prefill = toAddFormPrefill(result.fields, form.scanFieldNames);
    final applied = form.applyScan(prefill.values);
    // A value its input could not take (none in practice) is still saved.
    final extraStandard = {...prefill.extraStandard};
    final extraCustom = {...prefill.extraCustom};
    for (final e in prefill.values.entries) {
      if (applied.contains(e.key)) continue;
      if (e.key.startsWith(kScanCustomPrefix)) {
        extraCustom[e.key.substring(kScanCustomPrefix.length)] = e.value;
      } else {
        extraStandard[e.key] = e.value;
      }
    }
    setState(() {
      _scan = _ScanFill(
        templateKey: result.templateKey,
        templateName: result.templateName,
        consent: outcome.consent,
        extraStandard: extraStandard,
        extraCustom: extraCustom,
        items: scanSummaryItems(result.fields, prefill, applied, form.labelOf),
        notFound: result.notFound,
        // The summary lists its own hard-to-read values; drop the server's
        // generic sentence about them.
        warnings: [
          for (final w in result.warnings)
            if (!isGenericLowConfidenceWarning(w)) w,
        ],
      );
    });
    _scrollToTop();
  }

  /// "Have an ID card or bill? Scan it to fill this form." — and, after a
  /// scan, what was read (webapp Add lead's scan strip).
  Widget _scanStrip() {
    final scan = _scan;
    final muted = AppText.caption(color: AppColors.textCaption);
    return Container(
      margin: EdgeInsets.only(bottom: 14.h),
      padding: EdgeInsets.all(12.r),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColors.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 1.h),
                child: Icon(PhosphorIconsRegular.scan,
                    size: 18.sp, color: AppColors.textLabelAlt),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: scan == null
                    ? Text(
                        'Have an ID card or bill? Scan it to fill this form.',
                        style: AppText.body(color: AppColors.textSecondary))
                    : Text.rich(TextSpan(children: [
                        TextSpan(
                            text:
                                'Read from ${scan.templateName}: ${scan.items.length} value${scan.items.length == 1 ? '' : 's'}. ',
                            style: AppText.bodyStrong()),
                        TextSpan(
                            text: 'Check them before saving.',
                            style:
                                AppText.body(color: AppColors.textSecondary)),
                      ])),
              ),
            ],
          ),
          if (scan != null) ...[
            SizedBox(height: 8.h),
            for (final it in scan.items)
              Padding(
                padding: EdgeInsets.only(bottom: 4.h),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${it.label}: ', style: muted),
                  TextSpan(
                      text: it.value,
                      style: AppText.caption(color: AppColors.textPrimary)),
                  if (!it.shown)
                    TextSpan(
                        text: ' (not on this form, saved with the lead)',
                        style: muted),
                  if (it.low)
                    TextSpan(
                        text: ' · hard to read, check it',
                        style: AppText.caption(color: AppColors.warningDeep)),
                ])),
              ),
            if (scan.notFound.isNotEmpty)
              Text('Not found on the document: ${scan.notFound.join(', ')}.',
                  style: muted),
            for (final w in scan.warnings)
              Padding(
                padding: EdgeInsets.only(top: 4.h),
                child: Text(w, style: muted),
              ),
          ],
          SizedBox(height: 10.h),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _saving ? null : _scanDocument,
            child: Container(
              height: 40.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.blueCta,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(PhosphorIconsBold.scan,
                      size: 16.sp, color: AppColors.navy),
                  SizedBox(width: 8.w),
                  Text(scan == null ? 'Scan document' : 'Scan again',
                      style: AppText.bodyStrong(color: AppColors.navy)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _scrollToTop() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _openFromNotice(String route) {
    // Leaving a saved (warned) create, or abandoning a blocked one.
    context.pop();
    context.push(route);
  }

  /// `updated_at` of the record the edit form was filled from.
  String? _rowVersion(String id) {
    final v = ref.read(leadRowProvider(id)).valueOrNull?['updated_at'];
    return v is String && v.isNotEmpty ? v : null;
  }

  void _pickOwner() {
    final roster = ref.read(rosterProvider);
    showClozrSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
              title: 'Assign to', onClose: () => Navigator.of(ctx).pop()),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 28.h),
              children: [
                for (final r in roster)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => _owner = r.id);
                      Navigator.of(ctx).pop();
                    },
                    child: Padding(
                      padding:
                          EdgeInsets.symmetric(vertical: 6.h, horizontal: 6.w),
                      child: Row(
                        children: [
                          Container(
                            width: 38.w,
                            height: 38.w,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: const Color(0xFFEEF1F4),
                                borderRadius: BorderRadius.circular(11.r)),
                            child: Text(r.initials,
                                style: AppText.custom(
                                    size: 13,
                                    weight: FontWeight.w700,
                                    color: AppColors.navy)),
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r.name, style: AppText.bodyStrong()),
                                SizedBox(height: 1.h),
                                Text(r.role, style: AppText.caption()),
                              ],
                            ),
                          ),
                          if (_owner == r.id)
                            Icon(PhosphorIconsBold.check,
                                size: 19.sp, color: AppColors.success),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The org-configured form: one input per editable column the schema lists,
  /// in the org's order, under the org's labels.
  Widget _schemaForm(
    BuildContext context, {
    required bool editing,
    required String editingId,
    required LeadListSchema schema,
  }) {
    final rowAsync = editing
        ? ref.watch(leadRowProvider(editingId))
        : const AsyncValue<Map<String, dynamic>?>.data(<String, dynamic>{});
    // An edit must not paint its boxes before the record lands — an empty box
    // is indistinguishable from a cleared one, and saving would persist the
    // difference.
    final waiting =
        editing && rowAsync.valueOrNull == null && !rowAsync.hasError;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onSystemBack();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _baseline ??= _snapshot(),
        child: Container(
          color: AppColors.bgDetail,
          child: Column(
            children: [
              DetailAppBar(
                  section: editing ? 'Edit lead' : 'Add lead',
                  onBack: _onSystemBack),
              Expanded(
                child: waiting
                    ? const DetailSkeleton()
                    : rowAsync.hasError && editing
                        ? ErrorState.forError(
                            crmAppError(rowAsync.error!),
                            onRetry: () =>
                                ref.invalidate(leadRowProvider(editingId)),
                          )
                        : ListView(
                            controller: _scroll,
                            padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 24.h),
                            children: [
                              if (_dup != null)
                                DuplicateNotice(
                                  duplicate: _dup!,
                                  blocked: _dupBlocked,
                                  newLeadId: _createdId,
                                  onOpenLead: (id) => _openFromNotice(
                                      '${Routes.leadDetail}?id=$id'),
                                  onOpenCustomer: (id) => _openFromNotice(
                                      '${Routes.customerDetail}?id=$id'),
                                ),
                              // Add only, and not once a warned create has
                              // already saved the lead (webapp `!warned`).
                              if (!editing &&
                                  !(_dup != null && !_dupBlocked) &&
                                  ref.watch(documentScanAvailableProvider))
                                _scanStrip(),
                              FormSection(
                                title: 'Lead',
                                children: [
                                  LeadSchemaForm(
                                    key: _formKey,
                                    schema: schema,
                                    row: rowAsync.valueOrNull ?? const {},
                                    // Edits send only what changed: resending every
                                    // field undid concurrent changes and cleared
                                    // assignees the form never showed.
                                    diffAgainstRow: editing,
                                    includeCustomFields: true,
                                    // Webapp: only the contact name is required; the
                                    // phone is optional unless the org makes it so.
                                    mobileRequired: false,
                                    // Email is never mandatory on a lead.
                                    optionalColumns: const {'email'},
                                    webAddLeadForm: !editing,
                                  ),
                                ],
                              ),
                            ],
                          ),
              ),
              StickyActionBar(
                children: _dup != null && !_dupBlocked
                    ? [
                        // Webapp: a warned create is already saved — only "Done".
                        Expanded(
                          child: PrimaryButton(
                            label: 'Done',
                            icon: PhosphorIconsBold.check,
                            height: 48,
                            // Already saved — nothing to discard.
                            onTap: () => context.pop(),
                          ),
                        ),
                      ]
                    : [
                        PrimaryButton(
                            label: 'Cancel',
                            ghost: true,
                            expand: false,
                            height: 48,
                            onTap: _onSystemBack),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: PrimaryButton(
                            label: _saving
                                ? 'Saving…'
                                : (editing ? 'Save changes' : 'Add lead'),
                            icon: PhosphorIconsBold.check,
                            height: 48,
                            onTap: waiting ? () {} : _submit,
                          ),
                        ),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editingId = _editingId;
    final editing = editingId.isNotEmpty;

    // The org's layout decides the form. Empty means mock mode or a failed
    // fetch, which falls back to the built-in field set below — the same
    // "empty schema is no opinion" contract the list and detail screens use.
    final schema = ref.watch(leadDetailSchemaProvider);
    if (schema.editableColumns.isNotEmpty) {
      return _schemaForm(context,
          editing: editing, editingId: editingId, schema: schema);
    }

    if (editing) {
      // Only the record carries email, mobile, website and territory — the list
      // row does not, and prefilling from it would blank those boxes and then
      // clear them on save.
      _prefillFrom(ref.watch(leadDetailProvider(editingId)).valueOrNull);
    }

    return Container(
      color: AppColors.bgDetail,
      child: Column(
        children: [
          DetailAppBar(
              section: editing ? 'Edit lead' : 'Add lead',
              onBack: _onSystemBack),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 24.h),
              children: [
                FormSection(
                  title: 'Contact',
                  children: [
                    AppTextField(
                        label: 'Full name',
                        required: true,
                        controller: _name,
                        hint: 'e.g. Anagha Menon',
                        errorText: _showErrors && !_nameOk
                            ? "Please enter the contact's name"
                            : null,
                        onChanged: (_) => setState(() {})),
                    PhoneInputField(
                        label: 'Phone',
                        required: true,
                        controller: _phone,
                        hint: '98470 00000',
                        errorText: _showErrors && !_phoneOk
                            ? phoneDigitsMessage(_phone.rule)
                            : null,
                        onChanged: () => setState(() {})),
                    AppTextField(
                        label: 'Email',
                        controller: _email,
                        hint: 'name@email.com',
                        keyboardType: TextInputType.emailAddress),
                    AppTextField(
                        label: 'Company',
                        controller: _company,
                        hint: 'e.g. Kalyan Silks'),
                  ],
                ),
                SizedBox(height: 22.h),
                FormSection(
                  title: 'Deal',
                  children: [
                    AppTextField(
                        label: 'Product / Need',
                        required: true,
                        controller: _project,
                        hint: 'e.g. Showroom interiors',
                        errorText: _showErrors && !_projectOk
                            ? 'Select the product or need'
                            : null,
                        onChanged: (_) => setState(() {})),
                    AppTextField(
                        label: 'Deal value (₹)',
                        controller: _value,
                        hint: 'e.g. ₹36.5L or ₹1.2Cr'),
                    AppTextField(
                        label: 'Industry',
                        controller: _industry,
                        hint: 'Select industry…'),
                    AppTextField(
                        label: 'Website',
                        controller: _website,
                        hint: 'e.g. www.company.in'),
                  ],
                ),
                SizedBox(height: 22.h),
                FormSection(
                  title: 'Qualification',
                  children: [
                    AppTextField(
                        label: 'Employees',
                        controller: _employees,
                        hint: 'Select employees…'),
                    AppTextField(
                        label: 'Annual revenue',
                        controller: _revenue,
                        hint: 'Select annual revenue…'),
                    AppTextField(
                        label: 'Territory',
                        controller: _territory,
                        hint: 'Select territory…'),
                    AppTextField(
                        label: 'Fit-out type',
                        controller: _fitout,
                        hint: 'Select fit-out type…'),
                  ],
                ),
                SizedBox(height: 22.h),
                FormSection(
                  title: 'Schedule',
                  children: [
                    AppTextField(
                        label: 'Next follow-up',
                        controller: _nextFu,
                        hint: 'e.g. 22 Jun 2026'),
                    AppTextField(
                        label: 'Expected close',
                        controller: _expClose,
                        hint: 'e.g. 30 Aug 2026'),
                  ],
                ),
                SizedBox(height: 22.h),
                FormSection(
                  title: 'Pipeline',
                  children: [
                    AppTextField(
                        label: 'Source',
                        controller: _source,
                        hint: 'e.g. Website'),
                    AppTextField(
                      label: 'Assign to',
                      readOnly: true,
                      onTap: _pickOwner,
                      value: MockUsers.of(_owner).name,
                    ),
                    _statusPicker(),
                    AppTextField(
                        label: 'First note',
                        controller: _note,
                        hint: 'Add context about this enquiry…',
                        multiline: true),
                  ],
                ),
              ],
            ),
          ),
          StickyActionBar(
            children: [
              PrimaryButton(
                  label: 'Cancel',
                  ghost: true,
                  expand: false,
                  height: 48,
                  onTap: _onSystemBack),
              SizedBox(width: 10.w),
              Expanded(
                child: PrimaryButton(
                  label: _saving
                      ? 'Saving…'
                      : (editing ? 'Save changes' : 'Add lead'),
                  icon: PhosphorIconsBold.check,
                  height: 48,
                  onTap: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPicker() {
    const keys = ['new', 'qualified', 'quote', 'negotiation', 'won'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Status',
            style: AppText.custom(
                size: 12,
                weight: FontWeight.w600,
                color: AppColors.textLabelAlt)),
        SizedBox(height: 8.h),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: [
            for (final k in keys)
              GestureDetector(
                onTap: () => setState(() => _status = k),
                child: Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color:
                        _status == k ? AppColors.blueSubtle : AppColors.white,
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: _status == k
                          ? const Color(0xFFA6D1FF)
                          : const Color(0xFFE6E7EA),
                      width: _status == k ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                          width: 9.w,
                          height: 9.w,
                          decoration: BoxDecoration(
                              color: StatusMeta$.lead[k]!.color,
                              shape: BoxShape.circle)),
                      SizedBox(width: 7.w),
                      Text(StatusMeta$.lead[k]!.label,
                          style: AppText.custom(
                            size: 13,
                            weight: _status == k
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _status == k
                                ? AppColors.navy
                                : AppColors.textLabelAlt,
                          )),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A document scan applied to the Add lead form — see `_scan`.
class _ScanFill {
  const _ScanFill({
    required this.templateKey,
    required this.templateName,
    required this.consent,
    required this.extraStandard,
    required this.extraCustom,
    required this.items,
    required this.notFound,
    required this.warnings,
  });

  final String templateKey;
  final String templateName;
  final bool consent;

  /// Scanned values for lead fields the form does not show.
  final Map<String, String> extraStandard;
  final Map<String, String> extraCustom;

  final List<ScanSummaryItem> items;
  final List<String> notFound;
  final List<String> warnings;
}
