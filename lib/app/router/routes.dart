/// Central route table. Path constants + per-route chrome metadata used by the
/// shell to decide which bottom nav (if any) to render.
///
/// Keep this in sync with `app_router.dart`. Nothing else in the app should
/// hardcode a path string.
library;

enum NavContext { crm, ops, help, dash, acc, none }

class RouteMeta {
  final NavContext nav;
  final bool showNav;
  const RouteMeta(this.nav, this.showNav);
}

class Routes {
  Routes._();

  // Auth (outside the shell — no status bar / bottom nav chrome)
  static const splash = '/splash';
  static const login = '/login';

  /// Public "email me a reset link" screen.
  static const forgotPassword = '/forgot-password';

  /// Public "set a new password" screen. Same path as the webapp's emailed
  /// link (`?uid=&token=`), so `clozr://app/password-reset/confirm?…` opens it.
  static const passwordResetConfirm = '/password-reset/confirm';

  /// Screens reachable without a session.
  static const publicAuthRoutes = {forgotPassword, passwordResetConfirm};

  // CRM
  static const home = '/home';
  static const leads = '/leads';
  static const leadDetail = '/leads/detail';
  static const addLead = '/leads/add';
  static const customers = '/customers';
  static const customerDetail = '/customers/detail';
  static const editCustomer = '/customers/edit';
  static const followups = '/followups';
  static const followupDetail = '/followups/detail';
  static const editFollowup = '/followups/edit';
  static const tasks = '/tasks';
  static const taskDetail = '/tasks/detail';
  static const editCrmTask = '/tasks/edit';
  static const addCrmTask = '/tasks/add';
  static const dueDateApprovals = '/tasks/due-date-approvals';
  static const quotes = '/quotes';
  static const quoteDetail = '/quotes/detail';
  static const addQuote = '/quotes/add';
  static const editQuote = '/quotes/edit';
  static const quoteApprovals = '/quotes/approvals';
  static const quoteWinLoss = '/quotes/win-loss';
  static const payments = '/payments';
  static const paymentDetail = '/payments/detail';
  static const invoiceDetail = '/invoices/detail';
  static const products = '/products';
  static const productDetail = '/products/detail';
  static const billing = '/billing';
  static const reports = '/reports';

  // Operations
  static const opsHome = '/ops/home';
  static const opsProjects = '/ops/projects';
  static const projectDetail = '/ops/projects/detail';
  static const createProject = '/ops/projects/create';
  static const editProject = '/ops/projects/edit';
  static const opsTasks = '/ops/tasks';
  static const opsTaskDetail = '/ops/tasks/detail';
  static const opsSubtask = '/ops/tasks/subtask';
  static const createTask = '/ops/tasks/create';
  static const editTask = '/ops/tasks/edit';

  // Helpdesk
  static const helpHome = '/help/home';
  static const tickets = '/help/tickets';
  static const ticketDetail = '/help/tickets/detail';
  static const createTicket = '/help/tickets/create';
  static const editTicket = '/help/tickets/edit';
  static const ticketTrash = '/help/tickets/trash';
  static const helpBoards = '/help/boards';

  // Training
  static const lmsOverview = '/training/overview';
  static const lmsCourses = '/training/courses';
  static const lmsCourseDetail = '/training/courses/detail';
  static const lmsBuilder = '/training/builder';
  static const lmsLearners = '/training/learners';
  static const lmsLearnerDetail = '/training/learners/detail';
  static const lmsMy = '/training/my';
  static const lmsPlayer = '/training/player';

  // Cross-cutting
  static const dashboard = '/dashboard';
  static const notifications = '/notifications';

  /// Product tours: every tour with Start / Resume / Replay.
  static const productTours = '/product-tours';

  /// Attendance check-in flow, opened from CRM Home's check-in card.
  static const attendance = '/attendance';
  static const attendanceLocation = '/attendance/location';
  static const attendanceReminder = '/attendance/reminder';
  static const attendanceAllSet = '/attendance/done';
  static const myAttendance = '/attendance/me';

  /// A month of attendance; `?member=<user_id>&name=` shows a team member's
  /// (managers), otherwise the user's own.
  static const attendanceHistory = '/attendance/history';

  /// One day of attendance; takes `?date=yyyy-mm-dd`, and `?member=&name=`
  /// for a team member's day.
  static const attendanceDay = '/attendance/day';

  /// The Field Pulse menu entry: the team view for managers, My Attendance
  /// for a tracked member (decided from `context/`).
  static const fieldPulse = '/attendance/pulse';

  /// Field Pulse: field sites and pinned leads near the member, to check in
  /// at.
  static const nearbyPlaces = '/attendance/nearby';
  static const rewards = '/rewards';

  /// Unified Approvals (`docs-flutter/APPROVALS_FLUTTER_ROUTEMAP.md`). Takes
  /// `?tab=` and `?kind=`.
  static const approvals = '/approvals';
  static const approvalDetail = '/approvals/detail';
  static const members = '/members';
  static const memberDetail = '/members/detail';
  static const teams = '/teams';
  static const roles = '/roles';
  static const messages = '/messages';
  static const chat = '/chat';

  // Channels — team chat (backend `team_chat`); `?id=<conversation_id>`.
  static const channels = '/channels';
  static const channelChat = '/channels/chat';
  static const channelDetails = '/channels/details';

  // Accounting (`docs-flutter/ACCOUNTING_FLUTTER_PLAN.md` §4)
  static const accHome = '/acc/home';
  static const accInvoices = '/acc/invoices';
  static const accNewInvoice = '/acc/invoices/add';
  static const accDocumentDetail = '/acc/documents/detail';
  static const accDocumentPrint = '/acc/documents/print';
  static const accMoney = '/acc/money';
  static const accPurchases = '/acc/purchases';
  static const accVendors = '/acc/vendors';
  static const accVendorDetail = '/acc/vendors/detail';
  static const accReports = '/acc/reports';
  static const accReport = '/acc/reports/view';
  static const accPeriods = '/acc/periods';
  static const accStatus = '/acc/status';

  /// Chrome metadata per path.
  static const Map<String, RouteMeta> meta = {
    home: RouteMeta(NavContext.crm, true),
    leads: RouteMeta(NavContext.crm, true),
    leadDetail: RouteMeta(NavContext.crm, false),
    addLead: RouteMeta(NavContext.crm, false),
    customers: RouteMeta(NavContext.crm, true),
    customerDetail: RouteMeta(NavContext.crm, false),
    editCustomer: RouteMeta(NavContext.crm, false),
    followups: RouteMeta(NavContext.crm, true),
    followupDetail: RouteMeta(NavContext.crm, false),
    editFollowup: RouteMeta(NavContext.crm, false),
    tasks: RouteMeta(NavContext.crm, true),
    taskDetail: RouteMeta(NavContext.crm, false),
    editCrmTask: RouteMeta(NavContext.crm, false),
    addCrmTask: RouteMeta(NavContext.crm, false),
    dueDateApprovals: RouteMeta(NavContext.crm, false),
    quotes: RouteMeta(NavContext.crm, true),
    quoteDetail: RouteMeta(NavContext.crm, false),
    addQuote: RouteMeta(NavContext.crm, false),
    editQuote: RouteMeta(NavContext.crm, false),
    quoteApprovals: RouteMeta(NavContext.crm, false),
    quoteWinLoss: RouteMeta(NavContext.crm, false),
    payments: RouteMeta(NavContext.crm, true),
    paymentDetail: RouteMeta(NavContext.crm, false),
    invoiceDetail: RouteMeta(NavContext.crm, false),
    products: RouteMeta(NavContext.crm, true),
    productDetail: RouteMeta(NavContext.crm, false),
    billing: RouteMeta(NavContext.crm, true),
    reports: RouteMeta(NavContext.crm, false),
    opsHome: RouteMeta(NavContext.ops, true),
    opsProjects: RouteMeta(NavContext.ops, true),
    projectDetail: RouteMeta(NavContext.ops, false),
    createProject: RouteMeta(NavContext.ops, false),
    editProject: RouteMeta(NavContext.ops, false),
    opsTasks: RouteMeta(NavContext.ops, true),
    opsTaskDetail: RouteMeta(NavContext.ops, false),
    opsSubtask: RouteMeta(NavContext.ops, false),
    createTask: RouteMeta(NavContext.ops, false),
    editTask: RouteMeta(NavContext.ops, false),
    helpHome: RouteMeta(NavContext.help, true),
    tickets: RouteMeta(NavContext.help, true),
    ticketDetail: RouteMeta(NavContext.help, false),
    createTicket: RouteMeta(NavContext.help, false),
    editTicket: RouteMeta(NavContext.help, false),
    ticketTrash: RouteMeta(NavContext.help, false),
    helpBoards: RouteMeta(NavContext.help, true),
    lmsOverview: RouteMeta(NavContext.crm, false),
    lmsCourses: RouteMeta(NavContext.crm, false),
    lmsCourseDetail: RouteMeta(NavContext.crm, false),
    lmsBuilder: RouteMeta(NavContext.crm, false),
    lmsLearners: RouteMeta(NavContext.crm, false),
    lmsLearnerDetail: RouteMeta(NavContext.crm, false),
    lmsMy: RouteMeta(NavContext.crm, false),
    lmsPlayer: RouteMeta(NavContext.crm, false),
    dashboard: RouteMeta(NavContext.dash, true),
    notifications: RouteMeta(NavContext.crm, false),
    productTours: RouteMeta(NavContext.crm, false),
    attendance: RouteMeta(NavContext.crm, false),
    attendanceLocation: RouteMeta(NavContext.crm, false),
    attendanceReminder: RouteMeta(NavContext.crm, false),
    attendanceAllSet: RouteMeta(NavContext.crm, false),
    myAttendance: RouteMeta(NavContext.crm, false),
    attendanceHistory: RouteMeta(NavContext.crm, false),
    attendanceDay: RouteMeta(NavContext.crm, false),
    fieldPulse: RouteMeta(NavContext.crm, false),
    nearbyPlaces: RouteMeta(NavContext.crm, false),
    rewards: RouteMeta(NavContext.crm, false),
    approvals: RouteMeta(NavContext.crm, false),
    approvalDetail: RouteMeta(NavContext.crm, false),
    members: RouteMeta(NavContext.crm, false),
    memberDetail: RouteMeta(NavContext.crm, false),
    teams: RouteMeta(NavContext.crm, false),
    roles: RouteMeta(NavContext.crm, false),
    messages: RouteMeta(NavContext.crm, false),
    chat: RouteMeta(NavContext.crm, false),
    channels: RouteMeta(NavContext.crm, false),
    channelChat: RouteMeta(NavContext.crm, false),
    channelDetails: RouteMeta(NavContext.crm, false),
    accHome: RouteMeta(NavContext.acc, true),
    accInvoices: RouteMeta(NavContext.acc, true),
    accNewInvoice: RouteMeta(NavContext.acc, false),
    accDocumentDetail: RouteMeta(NavContext.acc, false),
    accDocumentPrint: RouteMeta(NavContext.acc, false),
    accMoney: RouteMeta(NavContext.acc, true),
    accPurchases: RouteMeta(NavContext.acc, true),
    accVendors: RouteMeta(NavContext.acc, false),
    accVendorDetail: RouteMeta(NavContext.acc, false),
    accReports: RouteMeta(NavContext.acc, false),
    accReport: RouteMeta(NavContext.acc, false),
    accPeriods: RouteMeta(NavContext.acc, false),
    accStatus: RouteMeta(NavContext.acc, false),
  };

  static RouteMeta metaFor(String location) {
    // Strip query string.
    final path = location.split('?').first;
    return meta[path] ?? const RouteMeta(NavContext.crm, false);
  }
}
