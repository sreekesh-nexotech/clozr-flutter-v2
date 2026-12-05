/// Every backend route the app calls, in one place. Paths are relative to
/// `ApiConfig.baseUrl + ApiConfig.apiPrefix` (`/api/v1`). Detail routes use the
/// model's UUID field (`lead_id`, `task_id`, …), never the integer pk.
class ApiEndpoints {
  ApiEndpoints._();

  // ── Auth (accounts app) ──
  static const login = '/auth/login/';
  static const loginRefresh = '/auth/login/refresh/';
  static const login2fa = '/auth/login/2fa/';
  static const login2faEnrolStart = '/auth/login/2fa/enrol/start/';
  static const login2faEnrolConfirm = '/auth/login/2fa/enrol/confirm/';
  static const logout = '/auth/logout/';
  static const me = '/auth/me/';
  static const myModules = '/auth/me/modules/';
  static const passwordReset = '/auth/password-reset/';
  static const passwordResetConfirm = '/auth/password-reset/confirm/';

  // ── Unified Approvals (`docs-flutter/APPROVALS_FLUTTER_ROUTEMAP.md`) ──
  static const approvals = '/approvals/';
  static String approval(String id) => '/approvals/$id/';
  static String approvalAction(String id, String action) =>
      '/approvals/$id/$action/';
  static const approvalCounts = '/approvals/counts/';
  static const approvalBulkDecide = '/approvals/bulk-decide/';
  static const approvalForRecord = '/approvals/for-record/';

  // ── CRM: leads ──
  static const leads = '/crm/leads/';
  static String lead(String id) => '/crm/leads/$id/';
  static const leadSchema = '/crm/leads/schema/';
  static const leadBoard = '/crm/leads/board/';
  static const leadStatusCounts = '/crm/leads/status-counts/';
  static String leadConvert(String id) => '/crm/leads/$id/convert/';
  static String leadLostImpact(String id) => '/crm/leads/$id/lost-impact/';

  /// Users a new record of `module` may be owned by / assigned to.
  static const assignableUsers = '/management/assignable-users/';
  static const assignableTeams = '/management/assignable-teams/';
  static const leadLostReasons = '/crm/lead-lost-reasons/';
  static String leadAssignableUsers(String id) =>
      '/crm/leads/$id/assignable-users/';
  static const leadStatuses = '/crm/lead-statuses/';
  static const leadSources = '/crm/lead-sources/';
  static const industries = '/crm/industries/';
  static const territories = '/crm/territories/';

  // ── CRM: country codes (the phone country-code picker) ──
  static const countryCodes = '/crm/country-codes/';

  // ── CRM: Exotel telephony (click-to-call) ──
  static const exotelStatus = '/crm/exotel/status/';
  static const exotelCall = '/crm/exotel/call/';

  // ── CRM: saved filters (the saved-view chips above a list) ──
  static const savedFilters = '/crm/saved-filters/';
  static String savedFilter(String id) => '/crm/saved-filters/$id/';

  // ── CRM: customers ──
  static const customers = '/crm/customers/';
  static String customer(String id) => '/crm/customers/$id/';
  static String customerLostImpact(String id) =>
      '/crm/customers/$id/lost-impact/';
  static const customerSchema = '/crm/customers/schema/';
  static const customerStatuses = '/crm/customer-statuses/';
  static String customerUpsell(String id) => '/crm/customers/$id/upsell/';

  // ── CRM: tasks & follow-ups (follow-up = task with is_followup=true) ──
  static const crmTasks = '/crm/tasks/';
  static String crmTask(String id) => '/crm/tasks/$id/';
  static const crmTaskSchema = '/crm/tasks/schema/';
  static const crmTaskStatusCounts = '/crm/tasks/status-counts/';
  static const crmTaskStatuses = '/crm/crm-task-statuses/';
  static const taskPriorities = '/crm/task-priorities/';
  static const followUpTypes = '/crm/follow-up-types/';

  // ── CRM: call logs (telephony activity on a lead / customer) ──
  static const callLogs = '/crm/call-logs/';
  static String callLog(String id) => '/crm/call-logs/$id/';
  static String callLogTranscribe(String id) =>
      '/crm/call-logs/$id/transcribe/';
  static String callLogSummarize(String id) => '/crm/call-logs/$id/summarize/';
  static String exotelCallNote(String id) => '/crm/exotel/call-logs/$id/note/';
  static String exotelCallTask(String id) => '/crm/exotel/call-logs/$id/task/';
  static const exotelSyncCalls = '/crm/exotel/sync-calls/';

  // ── CRM: notes / attachments / products ──
  static const notes = '/crm/notes/';
  static String note(String id) => '/crm/notes/$id/';
  static String noteReplies(String id) => '/crm/notes/$id/replies/';
  static const noteTypes = '/crm/note-types/';
  static const attachments = '/crm/attachments/';
  static String attachment(String id) => '/crm/attachments/$id/';
  static const products = '/crm/products/';
  static String product(String id) => '/crm/products/$id/';

  /// The org's own product categories — `product_type_id` + `type_name`. The
  /// category chips on the Products list read this, not a built-in list.
  static const productTypes = '/crm/product-types/';

  /// `GET /crm/products/{id}/usage/` — the leads and quotes this catalog item
  /// actually appears on, with counts. Separate from the product record, which
  /// carries no usage figures at all.
  static String productUsage(String id) => '/crm/products/$id/usage/';

  /// The org's Product layout (`org-view-settings-api.md` — `model_name:
  /// product`, list/detail/mobile; there is no kanban for this module).
  static const productSchema = '/crm/products/schema/';

  // ── CRM: notifications feed ──
  static const notifications = '/crm/notifications/';
  static String notification(String id) => '/crm/notifications/$id/';
  static const notificationsMarkAllRead = '/crm/notifications/mark-all-read/';
  static String notificationPin(String id) => '/crm/notifications/$id/pin/';
  static String notificationUnpin(String id) => '/crm/notifications/$id/unpin/';
  static String notificationSnooze(String id) =>
      '/crm/notifications/$id/snooze/';
  static String notificationUnsnooze(String id) =>
      '/crm/notifications/$id/unsnooze/';
  static String notificationMarkRead(String id) =>
      '/crm/notifications/$id/mark-read/';

  // ── CRM: push-notification device tokens (FCM) ──
  /// POST registers / reactivates `{device_token, platform, device_name}`;
  /// GET lists this user's active devices.
  static const devices = '/crm/devices/';

  /// DELETE deactivates one device (by `user_device_id`).
  static String device(String id) => '/crm/devices/$id/';

  /// POST `{old_token, new_token, platform}` after an FCM token rotation.
  static const devicesRefresh = '/crm/devices/refresh/';

  // ── Quotations / payments ──
  static const quotations = '/quotations/quotations/';
  static String quotation(String id) => '/quotations/quotations/$id/';
  static const quotationSchema = '/quotations/quotations/schema/';
  static const quotationTemplates = '/quotations/templates/';
  static const quotationStatuses = '/quotations/statuses/';
  static const payments = '/quotations/payments/';
  static String payment(String id) => '/quotations/payments/$id/';

  /// Server-computed totals for one invoice: paid / remaining, the next due
  /// date, and the record counts by state
  /// (`quotation-schema-and-list-view-api.md` §2b).
  static String paymentSummary(String id) =>
      '/quotations/payments/$id/summary/';

  /// The org's Payment layout. `model_name: payment` in the view-settings engine
  /// is this collection — the invoice header — not `payment-records/`.
  static const paymentSchema = '/quotations/payments/schema/';

  /// Every installment in the org, flat. The backend confirmed this is the
  /// collection for "all installments" — the header list above never embeds
  /// `records` (only `payment(id)` does).
  static const paymentRecords = '/quotations/payment-records/';
  static String paymentRecord(String id) => '/quotations/payment-records/$id/';

  // ── Billing (subscription invoices) ──
  static const billingInvoices = '/billing/invoices/';

  // ── Projects / operations ──
  static const projects = '/projects/projects/';
  static String project(String id) => '/projects/projects/$id/';

  /// Archive **or restore** one project — `{"is_archive": true|false}`.
  /// A toggle, not a one-way action (`operations.md` §8).
  static String projectArchive(String id) => '/projects/projects/$id/archive/';
  static const projectStatusCounts = '/projects/projects/status-counts/';
  static const projectStatuses = '/projects/project-statuses/';

  /// The Type facet on the projects drawer (`operations.md` §4).
  static const projectTypes = '/projects/project-types/';
  static const projectTasks = '/projects/tasks/';
  static String projectTask(String id) => '/projects/tasks/$id/';

  /// One task's own activity feed (`operations-task.md` §3B).
  ///
  /// Not the org-wide `/access-control/audit-logs/`: this one is gated by
  /// `view_task`, so a PM without `view_audit_log` still reads the history of a
  /// task they can already see. Rows arrive pre-humanized (`summary` +
  /// `event_type`) rather than as raw diffs.
  static String projectTaskActivity(String id) =>
      '/projects/tasks/$id/activity/';
  static const projectTaskStatusCounts = '/projects/tasks/status-counts/';
  static const projectTaskStatuses = '/projects/project-task-statuses/';
  static const taskGroups = '/projects/task-groups/';

  /// The project Files tab (`operations.md` §15).
  static const projectAttachments = '/projects/project-attachments/';

  /// Dependency edges. Reads come inline on the task detail; this collection is
  /// for adding and removing them (`operations-task.md` §3D).
  static const taskDependencies = '/projects/task-dependencies/';
  static String taskDependency(String edgeId) =>
      '/projects/task-dependencies/$edgeId/';

  // ── Helpdesk (issues) ──
  static const issues = '/crm/issues/';
  static String issue(String id) => '/crm/issues/$id/';

  /// The ticket Trash (soft delete) and its restore action.
  static const issuesDeleted = '/crm/issues/deleted/';
  static String issueRestore(String id) => '/crm/issues/$id/restore/';
  static const issueStatuses = '/crm/issue-statuses/';

  /// Per-status tab counts for the tickets list, under the same filters
  /// (`issue-filters.md`). Verified against the dev backend.
  static const issueStatusCounts = '/crm/issues/status-counts/';

  /// Support Overview — stats strip, SLA watch, workload and pipeline
  /// (`helpdesk.md` §7). Takes the same filters as the list.
  static const issueSummary = '/crm/issues/summary/';
  static const issueTypes = '/crm/issue-types/';
  static String issueReplies(String id) => '/crm/issues/$id/replies/';
  static String issueChildren(String id) => '/crm/issues/$id/children/';
  static String issueLogFirstResponse(String id) =>
      '/crm/issues/$id/log-first-response/';

  /// One ticket's own activity feed (`helpdesk.md` §10) — gated by `view_issue`
  /// rather than `view_audit_log`, unlike the org-wide audit trail.
  static String issueActivity(String id) => '/crm/issues/$id/activity/';

  /// The Operations tasks raised from one ticket (§10).
  static String issueTasks(String id) => '/crm/issues/$id/tasks/';

  /// How a billable ticket's charge is invoiced: the tenant's GST basis for
  /// `billable_amount` and the default SAC (`{amounts_are, default_sac,
  /// default_gst_rate_pct}`).
  static const issueBillingDefaults = '/crm/issues/billing-defaults/';

  /// A customer's contacts (`?customer_id=`) — the ticket form's Contact picker.
  static const contacts = '/crm/contacts/';

  // ── Access control: the audit trail behind every record's activity log ──
  static const auditLogs = '/access-control/audit-logs/';

  // ── Management: members / roles / teams ──
  static const users = '/management/users/';
  static String user(String id) => '/management/users/$id/';
  static String userActivity(String id) => '/management/users/$id/activity/';
  static const roles = '/management/roles/';
  static String role(String id) => '/management/roles/$id/';

  /// The grantable business-module cards and visibility scopes the Add/Edit
  /// role form offers (`roles.md` §1). Static and org-agnostic — a code
  /// registry, not org config.
  static const moduleCatalog = '/management/permissions/module-catalog/';
  static const teams = '/management/teams/';
  static String team(String id) => '/management/teams/$id/';
  static String teamMembers(String teamId) =>
      '/management/teams/$teamId/members/';
  static const allTeamMembers = '/management/teams/members/';

  // ── Dashboards ──
  static const dashboardNew = '/crm/dashboard-new';
  static const dashboardCrm = '/crm/dashboard-crm';
  static const dashboardPmo = '/crm/dashboard-pmo';

  /// The PMO KPI card figures (`admin_operations_dashboard.md` §1). Called with
  /// `scope=own` by the Operations home, which is the caller's own data — only
  /// `scope=admin` needs an org-admin role.
  static const dashboardPmoKpis = '/crm/dashboard-pmo/kpis/';

  /// Completed tasks split by priority and by whether they landed before or
  /// after their due date. Verified against the dev backend:
  /// `{"rows":[{"priority","before_due","after_due"}]}`.
  static const dashboardPmoCompletedGrid =
      '/crm/dashboard-pmo/tasks-completed-grid/';
  static const dashboardIssue = '/crm/dashboard-issue';

  /// The Helpdesk KPI card figures. Called with `scope=own` by the Helpdesk
  /// home — the caller's own tickets.
  static const dashboardIssueKpis = '/crm/dashboard-issue/kpis/';

  /// The Helpdesk home's SLA/priority donuts and resolved grid
  /// (`admin_helpdesk_dashboard.md` §3, §9) — both were computed on the device
  /// from the loaded ticket page before.
  static const dashboardIssueSlaPriorityMix =
      '/crm/dashboard-issue/sla-priority-mix/';
  static const dashboardIssueCompletedGrid =
      '/crm/dashboard-issue/tickets-completed-grid/';
  static const memberPerformance = '/crm/dashboard-crm/member-performance/';

  // ── Notification preferences ──
  static const myNotificationPrefsMatrix =
      '/crm/my-notification-preferences/matrix/';

  // ── LMS / training ──
  static const myCourses = '/lms/my-courses/';
  static String myCourse(String enrollmentId) =>
      '/lms/my-courses/$enrollmentId/';

  // ── Rewards / milestones ──
  static const milestoneProgress = '/milestones/progress/';
  static const milestoneRewards = '/milestones/rewards/';

  /// The Closer Track: a track's ordered steps, each pointing at a milestone.
  static const milestoneTracks = '/milestones/tracks/';
  static const milestoneSteps = '/milestones/steps/';
  static const milestoneCatalog = '/milestones/milestones/';

  // ── WhatsApp messages ──
  static const whatsappConversations = '/whatsapp/conversations/';
  static String whatsappConversation(Object conversationId) =>
      '/whatsapp/conversations/$conversationId/';
  static String whatsappMessages(Object conversationId) =>
      '/whatsapp/conversations/$conversationId/messages/';
  static String whatsappConversationRead(Object conversationId) =>
      '/whatsapp/conversations/$conversationId/read/';
  static const whatsappSendText = '/whatsapp/send/text/';
  static const whatsappSendTemplate = '/whatsapp/send/template/';
  static const whatsappSendImage = '/whatsapp/send/image/';
  static const whatsappSendDocument = '/whatsapp/send/document/';
  static const whatsappTemplates = '/whatsapp/templates/';
  static const whatsappAccounts = '/whatsapp/accounts/';
  static const whatsappBadge = '/whatsapp/badge/';

  /// Binary proxy for a sent/received attachment — Meta's own media URLs are
  /// short-lived and need the org's own token, so this is the only way to
  /// open one (`whatsapp.md` §5).
  static String whatsappMedia(Object mediaId) => '/whatsapp/media/$mediaId/';

  // ── Lookups the accounting screens share ──

  /// GST state codes — `[{code: "32", name: "Kerala", alpha: "KL"}, …]`, any
  /// authenticated user (`ACCOUNTING_FRONTEND_HANDOVER.md` §7.3).
  static const states = '/organizations/states/';

  /// `{plan, features: {accounting: bool, …}}` — the plan-feature pre-check
  /// (handover §2). The plan-gate 403 body is flattened, so this is the only
  /// honest way to tell "not in the plan" from "no permission".
  static const myFeatures = '/billing/features/me/';

  // ── Accounting (`/accounting/`, handover §8) ──
  static const _acc = '/accounting';

  // Setup — the only area not behind the activation gate.
  static const accTenantProfile = '$_acc/setup/tenant-profile/';
  static const accTenantAttributes = '$_acc/setup/tenant-attributes/';
  static const accGates = '$_acc/setup/gates/';
  static const accAccounts = '$_acc/setup/accounts/';
  static const accSeries = '$_acc/setup/series/';

  // Masters
  static const accVendors = '$_acc/masters/vendors/';
  static String accVendor(String id) => '$_acc/masters/vendors/$id/';

  /// [kind] is `customer` or `vendor`.
  static String accPartyTaxProfile(String kind, String id) =>
      '$_acc/masters/parties/$kind/$id/tax-profile/';
  static const accCustomerTaxProfiles =
      '$_acc/masters/parties/customer/tax-profiles/';
  static String accProductTaxProfile(String id) =>
      '$_acc/masters/products/$id/tax-profile/';
  static const accBankAccounts = '$_acc/masters/bank-accounts/';
  static const accHsnRates = '$_acc/masters/hsn-rates/';

  // Sales documents
  static const accDocuments = '$_acc/documents/';
  static String accDocument(String id) => '$_acc/documents/$id/';
  static const accInvoices = '$_acc/documents/invoices/';
  static const accInvoiceFromRecord =
      '$_acc/documents/invoices/from-payment-record/';
  static const accInvoiceFromTicket = '$_acc/documents/invoices/from-ticket/';
  static String accPreviewTax(String id) => '$_acc/documents/$id/preview-tax/';
  static String accIssue(String id) => '$_acc/documents/$id/issue/';
  static String accVoid(String id) => '$_acc/documents/$id/void/';
  static String accCancel(String id) => '$_acc/documents/$id/cancel/';
  static String accRenderContext(String id) =>
      '$_acc/documents/$id/render-context/';
  static const accCreditNotes = '$_acc/documents/credit-notes/';

  // Settlement
  static const accReceipts = '$_acc/settlement/receipts/';
  static String accReceipt(String id) => '$_acc/settlement/receipts/$id/';
  static String accReceiptReverse(String id) =>
      '$_acc/settlement/receipts/$id/reverse/';
  static const accAdvances = '$_acc/settlement/advances/';
  static String accAdvance(String id) => '$_acc/settlement/advances/$id/';
  static const accCustomerCredits = '$_acc/settlement/customer-credits/';
  static String accCustomerCredit(String id) =>
      '$_acc/settlement/customer-credits/$id/';
  static const accVendorPayments = '$_acc/settlement/vendor-payments/';
  static String accVendorPayment(String id) =>
      '$_acc/settlement/vendor-payments/$id/';
  static String accVendorPaymentReverse(String id) =>
      '$_acc/settlement/vendor-payments/$id/reverse/';
  static const accVendorAdvances = '$_acc/settlement/vendor-advances/';

  // Purchases
  static const accVendorBills = '$_acc/purchases/vendor-bills/';
  static const accExpenses = '$_acc/purchases/expenses/';

  // Journal (read-only on mobile)
  static const accJournalEntries = '$_acc/journal/entries/';
  static String accJournalEntry(String id) => '$_acc/journal/entries/$id/';
  static const accLedgerEvents = '$_acc/journal/events/';

  // Periods (read-only on mobile)
  static const accPeriods = '$_acc/periods/';
  static const accFiscalYears = '$_acc/periods/fiscal-years/';
  static String accGstChecklist(String id) =>
      '$_acc/periods/gst/$id/checklist/';

  // Reports
  static const accArAging = '$_acc/reports/ar-aging/';
  static const accApAging = '$_acc/reports/ap-aging/';
  static String accCustomerStatement(String id) =>
      '$_acc/reports/customer-statement/$id/';
  static String accVendorStatement(String id) =>
      '$_acc/reports/vendor-statement/$id/';
  static const accPnl = '$_acc/reports/pnl/';
  static const accBalanceSheet = '$_acc/reports/balance-sheet/';
  static const accTrialBalance = '$_acc/reports/trial-balance/';
  static const accGstSummary = '$_acc/reports/gst-summary/';
  static const accTdsSummary = '$_acc/reports/tds-summary/';
  static String accProjectFinancials(String id) =>
      '$_acc/reports/project-financials/$id/';

  // Forms & Checklists (rulebook §9.19) — filling only; design is web.
  static const _rf = '/record-forms';
  static const recordFormsAvailable = '$_rf/available/';
  static const recordFormSubmissions = '$_rf/submissions/';
  static String recordFormSubmission(String id) => '$_rf/submissions/$id/';
  static String recordFormAction(String id, String action) =>
      '$_rf/submissions/$id/$action/';
  static String recordFormFiles(String id) => '$_rf/submissions/$id/files/';
  static String recordFormFile(String id, String attachmentId) =>
      '$_rf/submissions/$id/files/$attachmentId/';

  // Field Pulse — the tracked member's own attendance, GPS and place visits.
  static const _ft = '/field-tracking';
  static const ftContext = '$_ft/context/';
  static const ftStatus = '$_ft/me/status/';
  static const ftCheckIn = '$_ft/me/check-in/';
  static const ftCheckOut = '$_ft/me/check-out/';
  static const ftPoints = '$_ft/me/points/';
  static const ftDay = '$_ft/me/day/';
  static const ftMonth = '$_ft/me/month/';
  static const ftNearby = '$_ft/me/nearby/';
  static const ftVisits = '$_ft/me/visits/';
  static const ftVisitCheckIn = '$_ft/me/visits/check-in/';
  static const ftVisitCheckOut = '$_ft/me/visits/check-out/';
  static const ftSites = '$_ft/sites/';

  // Field Pulse — viewers (managers): their team.
  static const ftRoster = '$_ft/members/roster/';
  static const ftTeamVisits = '$_ft/members/visits/';
  static String ftMemberDay(String userId) =>
      '$_ft/members/${Uri.encodeComponent(userId)}/day/';
  static String ftMemberMonth(String userId) =>
      '$_ft/members/${Uri.encodeComponent(userId)}/month/';

  // Channels — team chat (backend `team_chat`, docs/apis/team-chat.md). The
  // live updates come over the WebSocket at `/ws/team-chat/` (not under
  // `/api/v1`, see `ApiConfig.teamChatWsUrl`).
  static const _tc = '/team-chat';
  static const teamChatDirectory = '$_tc/directory/';
  static const teamChatUnreadSummary = '$_tc/unread-summary/';
  static const teamChatConversations = '$_tc/conversations/';
  static const teamChatDirect = '$_tc/conversations/direct/';
  static String teamChatConversation(String id) => '$_tc/conversations/$id/';
  static String teamChatConversationAction(String id, String action) =>
      '$_tc/conversations/$id/$action/';
  static String teamChatMember(String id, String userId) =>
      '$_tc/conversations/$id/members/$userId/';
  static String teamChatMessages(String id) =>
      '$_tc/conversations/$id/messages/';
  static String teamChatMessage(String id) => '$_tc/messages/$id/';
  static String teamChatReactions(String id) => '$_tc/messages/$id/reactions/';
  static const teamChatAttachments = '$_tc/attachments/';
  static String teamChatAttachmentUrl(String id) =>
      '$_tc/attachments/$id/url/';
  static const teamChatLinkTypes = '$_tc/link-types/';
  static const teamChatLinkSearch = '$_tc/link-search/';
}
