import 'package:flutter/material.dart';
import '../../features/crm/presentation/sheets/add_followup_sheet.dart'
    show AddTaskLauncher;
import 'package:go_router/go_router.dart';

import 'package:sentry_flutter/sentry_flutter.dart';

import '../../core/auth/module_access_gate.dart';
import '../../features/auth/presentation/components/module_guard.dart';
import '../../core/auth/session_gate.dart';
import '../../core/config/api_config.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/password_reset_confirm_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/shell/domain/nav_catalog.dart';
import '../../features/shell/presentation/clozr_shell.dart';
import 'routes.dart';

// CRM
import '../../features/crm/presentation/screens/crm_home_screen.dart';
import '../../features/crm/presentation/screens/leads_screen.dart';
import '../../features/crm/presentation/screens/lead_detail_screen.dart';
import '../../features/crm/presentation/screens/add_lead_screen.dart';
import '../../features/crm/presentation/screens/customers_screen.dart';
import '../../features/crm/presentation/screens/customer_detail_screen.dart';
import '../../features/crm/presentation/screens/edit_customer_screen.dart';
import '../../features/crm/presentation/screens/followups_screen.dart';
import '../../features/crm/presentation/screens/followup_detail_screen.dart';
import '../../features/crm/presentation/screens/tasks_screen.dart';
import '../../features/crm/presentation/screens/edit_crm_task_screen.dart';
import '../../features/crm/presentation/screens/task_detail_screen.dart';
import '../../features/crm/presentation/screens/quotes_screen.dart';
import '../../features/crm/presentation/screens/quote_detail_screen.dart';
import '../../features/crm/presentation/screens/add_quote_screen.dart';
import '../../features/crm/presentation/screens/quote_approvals_screen.dart';
import '../../features/crm/presentation/screens/quote_win_loss_screen.dart';
import '../../features/crm/presentation/screens/payments_screen.dart';
import '../../features/crm/presentation/screens/payment_detail_screen.dart';
import '../../features/crm/presentation/screens/invoice_detail_screen.dart';
import '../../features/crm/presentation/screens/products_screen.dart';
import '../../features/crm/presentation/screens/product_detail_screen.dart';
import '../../features/crm/presentation/screens/billing_screen.dart';
import '../../features/crm/presentation/screens/reports_screen.dart';
// Operations
import '../../features/operations/presentation/screens/ops_home_screen.dart';
import '../../features/operations/presentation/screens/projects_screen.dart';
import '../../features/operations/presentation/screens/project_detail_screen.dart';
import '../../features/operations/presentation/screens/create_project_screen.dart';
import '../../features/operations/presentation/screens/edit_project_screen.dart';
import '../../features/operations/presentation/screens/ops_tasks_screen.dart';
import '../../features/operations/presentation/screens/ops_task_detail_screen.dart';
import '../../features/operations/presentation/screens/subtask_detail_screen.dart';
import '../../features/operations/presentation/screens/create_task_screen.dart';
import '../../features/operations/presentation/screens/edit_task_screen.dart';
// Helpdesk
import '../../features/helpdesk/presentation/screens/help_home_screen.dart';
import '../../features/helpdesk/presentation/screens/tickets_screen.dart';
import '../../features/helpdesk/presentation/screens/ticket_detail_screen.dart';
import '../../features/helpdesk/presentation/screens/ticket_trash_screen.dart';
import '../../features/attendance/presentation/attendance_all_set_screen.dart';
import '../../features/attendance/presentation/attendance_day_screen.dart';
import '../../features/attendance/presentation/attendance_history_screen.dart';
import '../../features/attendance/presentation/attendance_intro_screen.dart';
import '../../features/attendance/presentation/attendance_location_screen.dart';
import '../../features/attendance/presentation/attendance_reminder_screen.dart';
import '../../features/attendance/presentation/field_pulse_screen.dart';
import '../../features/attendance/presentation/nearby_places_screen.dart';
import '../../features/attendance/presentation/my_attendance_screen.dart';
import '../../features/onboarding/presentation/product_tours_screen.dart';
import '../../features/onboarding/presentation/tour_popup_observer.dart';
import '../../features/helpdesk/presentation/screens/create_ticket_screen.dart';
import '../../features/helpdesk/presentation/screens/edit_ticket_screen.dart';
import '../../features/helpdesk/presentation/screens/boards_screen.dart';
// Training
import '../../features/training/presentation/screens/lms_overview_screen.dart';
import '../../features/training/presentation/screens/lms_courses_screen.dart';
import '../../features/training/presentation/screens/lms_course_detail_screen.dart';
import '../../features/training/presentation/screens/lms_builder_screen.dart';
import '../../features/training/presentation/screens/lms_learners_screen.dart';
import '../../features/training/presentation/screens/lms_learner_detail_screen.dart';
import '../../features/training/presentation/screens/lms_my_courses_screen.dart';
import '../../features/training/presentation/screens/lms_player_screen.dart';
import '../../features/training/presentation/components/lms_admin_guard.dart';
// Cross-cutting
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/rewards/presentation/screens/rewards_screen.dart';
import '../../features/approvals/presentation/screens/approval_detail_screen.dart';
import '../../features/approvals/presentation/screens/approvals_screen.dart';
import '../../features/people/presentation/screens/members_screen.dart';
import '../../features/people/presentation/screens/member_detail_screen.dart';
import '../../features/people/presentation/screens/teams_screen.dart';
import '../../features/people/presentation/screens/roles_screen.dart';
import '../../features/messages/presentation/screens/messages_screen.dart';
import '../../features/messages/presentation/screens/chat_screen.dart';
import '../../features/channels/presentation/screens/channels_screen.dart';
import '../../features/channels/presentation/screens/conversation_screen.dart';
import '../../features/channels/presentation/screens/conversation_details_screen.dart';
// Accounting
import '../../features/accounting/presentation/screens/acc_document_detail_screen.dart';
import '../../features/accounting/presentation/screens/acc_document_print_screen.dart';
import '../../features/accounting/presentation/screens/acc_home_screen.dart';
import '../../features/accounting/presentation/screens/acc_invoices_screen.dart';
import '../../features/accounting/presentation/screens/acc_money_screen.dart';
import '../../features/accounting/presentation/screens/acc_purchases_screen.dart';
import '../../features/accounting/presentation/screens/acc_vendor_detail_screen.dart';
import '../../features/accounting/presentation/screens/acc_vendors_screen.dart';
import '../../features/accounting/presentation/screens/acc_new_invoice_screen.dart';
import '../../features/accounting/presentation/screens/acc_periods_screen.dart';
import '../../features/accounting/presentation/screens/acc_report_screen.dart';
import '../../features/accounting/presentation/screens/acc_reports_screen.dart';
import '../../features/accounting/presentation/screens/acc_status_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final shellNavigatorKey = GlobalKey<NavigatorState>();

/// Builds a route whose page has no transition animation. Tab switches inside
/// the shell should feel instant, like the prototype's screen swaps.
///
/// `name` is what Sentry reads off `RouteSettings` for its navigation
/// breadcrumbs and screen transactions — without it these pages report as
/// `unknown`. Routes built from [_push] get it for free (GoRouter names the
/// pages it wraps itself); the ones built here supply their own page, so they
/// have to pass it.
GoRoute _r(String path, Widget child) => GoRoute(
      path: path,
      pageBuilder: (context, state) =>
          NoTransitionPage(key: state.pageKey, name: path, child: child),
    );

/// Builds a route with the default push transition (for detail/create/edit
/// screens that are pushed on top and popped back).
GoRoute _push(String path, Widget child) => GoRoute(
      path: path,
      builder: (context, state) => child,
    );

/// Builds a route that slides in from the right on every platform, with the
/// page beneath shifting left and iOS's edge swipe back. For step-by-step
/// flows (Field Pulse setup), where Android's default rise-from-below reads
/// as a new screen rather than the next step.
GoRoute _slide(String path, Widget child) => GoRoute(
      path: path,
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        name: path,
        child: child,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (context, animation, secondary, child) =>
            const CupertinoPageTransitionsBuilder().buildTransitions(
                ModalRoute.of(context)! as PageRoute<void>,
                context,
                animation,
                secondary,
                child),
      ),
    );

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: Routes.dashboard,
  // Navigation breadcrumbs, so a crash report shows the path the user took to
  // reach it. Screen-load *transactions* are left to the shell navigator's
  // observer below: the ShellRoute is pushed once and stays for the whole
  // session, so timing it here would produce one transaction per session
  // instead of one per screen.
  observers: [
    SentryNavigatorObserver(enableAutoTransactions: false),
    // Product tours: no offer over a dialog / sheet; a running tour pauses.
    TourPopupTracker.instance.observer(),
  ],
  // Auth gate — active only when a backend is configured. Mock mode keeps the
  // original boot-straight-into-the-shell behavior. Merged with
  // [ModuleAccessGate] so the redirect below re-runs the moment the signed-in
  // user's role is actually known, not just on auth transitions.
  refreshListenable:
      Listenable.merge([SessionGate.instance, ModuleAccessGate.instance]),
  redirect: (context, state) {
    if (!ApiConfig.apiEnabled) return null;
    final status = SessionGate.instance.status;
    final loc = state.matchedLocation;
    // While restoring the saved session, hold on the splash — don't flash the
    // login screen at a returning user, and don't render an authed screen that
    // would fire 401s before we know the session state.
    if (status == SessionStatus.restoring) {
      // The public reset screens make no authed calls, so a reset link that
      // cold-starts the app opens straight away instead of being swallowed
      // by the splash.
      if (Routes.publicAuthRoutes.contains(loc)) return null;
      return loc == Routes.splash ? null : Routes.splash;
    }
    final loggedIn = status == SessionStatus.authenticated;
    final atAuthRoute = loc == Routes.login ||
        loc == Routes.splash ||
        loc == Routes.forgotPassword;
    // Signed out: sign-in plus the public password-reset screens.
    if (!loggedIn) {
      return loc == Routes.login || Routes.publicAuthRoutes.contains(loc)
          ? null
          : Routes.login;
    }
    // A reset link tapped while signed in still opens: it may be for this
    // account (or another), and the link is single-use either way.
    if (loc == Routes.passwordResetConfirm) return null;

    // A signed-in user lands on the Dashboard — but only a role that can
    // actually see it. [landingPathFor] falls back to Dashboard itself while
    // the role is still loading (`!gate.loaded`), so this is a no-op until
    // the real answer is in.
    final gate = ModuleAccessGate.instance;
    final landing =
        gate.loaded ? landingPathFor(gate.access) : Routes.dashboard;
    if (atAuthRoute) return landing;
    // Self-correct even off the auth route: someone parked on Dashboard while
    // their role was still resolving is moved the instant it resolves, rather
    // than waiting for their next manual navigation (or worse, staying put
    // long enough for the screen's own fetch to 403).
    if (loc == Routes.dashboard && gate.loaded && landing != Routes.dashboard) {
      return landing;
    }
    return null;
  },
  routes: [
    GoRoute(
      path: Routes.splash,
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: Routes.login,
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: Routes.forgotPassword,
      builder: (context, state) => ForgotPasswordScreen(
        initialEmail: state.uri.queryParameters['email'],
      ),
    ),
    GoRoute(
      path: Routes.passwordResetConfirm,
      builder: (context, state) {
        final uid = state.uri.queryParameters['uid'] ?? '';
        final token = state.uri.queryParameters['token'] ?? '';
        // Keyed by the link, so a second reset link opened over this screen
        // starts fresh instead of keeping the first link's state.
        return PasswordResetConfirmScreen(
          key: ValueKey('reset:$uid:$token'),
          uid: uid,
          token: token,
        );
      },
    ),
    // The webapp's Operations URLs, so a shared link (`clozr://app/operations/
    // tasks/<id>`, or the same path from a notification) opens the matching
    // screen — which then applies its own ModuleGuard like the webapp does.
    GoRoute(
        path: '/operations/projects', redirect: (_, __) => Routes.opsProjects),
    GoRoute(
      path: '/operations/projects/:id',
      redirect: (_, s) =>
          '${Routes.projectDetail}?id=${s.pathParameters['id']}',
    ),
    GoRoute(path: '/operations/tasks', redirect: (_, __) => Routes.opsTasks),
    GoRoute(
      path: '/operations/tasks/:id',
      redirect: (_, s) =>
          '${Routes.opsTaskDetail}?id=${s.pathParameters['id']}',
    ),
    // The webapp's Helpdesk URLs, so a shared ticket link
    // (`clozr://app/helpdesk/tickets/<id>`) opens the ticket on the phone.
    GoRoute(path: '/helpdesk/tickets', redirect: (_, __) => Routes.tickets),
    GoRoute(
        path: '/helpdesk/tickets/new',
        redirect: (_, __) => Routes.createTicket),
    GoRoute(
      path: '/helpdesk/tickets/:id',
      redirect: (_, s) => '${Routes.ticketDetail}?id=${s.pathParameters['id']}',
    ),
    GoRoute(path: '/helpdesk/boards', redirect: (_, __) => Routes.helpBoards),
    ShellRoute(
      navigatorKey: shellNavigatorKey,
      builder: (context, state, child) => ClozrShell(child: child),
      // Every screen behind the login gate lives on this navigator, so this is
      // the observer that measures screen loads.
      observers: [
        SentryNavigatorObserver(),
        TourPopupTracker.instance.observer(),
      ],
      routes: [
        // CRM — each module's screens sit behind the webapp's ModuleGuard, so a
        // role without the module gets the lock panel instead of a 403.
        _r(Routes.home, const CrmHomeScreen()),
        _r(Routes.leads,
            const ModuleGuard(module: 'lead', child: LeadsScreen())),
        _push(Routes.leadDetail,
            const ModuleGuard(module: 'lead', child: LeadDetailScreen())),
        _push(Routes.addLead,
            const ModuleGuard(module: 'lead', child: AddLeadScreen())),
        _r(Routes.customers,
            const ModuleGuard(module: 'customer', child: CustomersScreen())),
        _push(
            Routes.customerDetail,
            const ModuleGuard(
                module: 'customer', child: CustomerDetailScreen())),
        _push(Routes.editCustomer,
            const ModuleGuard(module: 'customer', child: EditCustomerScreen())),
        _r(Routes.followups,
            const ModuleGuard(module: 'followup', child: FollowupsScreen())),
        _push(
            Routes.followupDetail,
            const ModuleGuard(
                module: 'followup', child: FollowupDetailScreen())),
        // A follow-up is a Task with `is_followup=true`, so the Task edit form
        // serves both — only the schema and the labels differ.
        _push(
            Routes.editFollowup,
            const ModuleGuard(
                module: 'followup',
                child: EditCrmTaskScreen(isFollowup: true))),
        _r(Routes.tasks,
            const ModuleGuard(module: 'task', child: TasksScreen())),
        _push(Routes.taskDetail,
            const ModuleGuard(module: 'task', child: TaskDetailScreen())),
        _push(Routes.editCrmTask,
            const ModuleGuard(module: 'task', child: EditCrmTaskScreen())),
        // Same schema-driven form, with no `?id=` — which is what puts it in
        // create mode.
        _push(Routes.addCrmTask,
            const ModuleGuard(module: 'task', child: AddTaskLauncher())),
        // Due-date approvals now live in Unified Approvals (webapp: the old
        // link lands on `?kind=due_date`).
        GoRoute(
            path: Routes.dueDateApprovals,
            redirect: (_, __) => '${Routes.approvals}?kind=due_date'),
        _r(Routes.quotes,
            const ModuleGuard(module: 'quotation', child: QuotesScreen())),
        _push(Routes.quoteDetail,
            const ModuleGuard(module: 'quotation', child: QuoteDetailScreen())),
        _push(Routes.addQuote,
            const ModuleGuard(module: 'quotation', child: AddQuoteScreen())),
        _push(Routes.editQuote,
            const ModuleGuard(module: 'quotation', child: AddQuoteScreen())),
        _push(
            Routes.quoteApprovals,
            const ModuleGuard(
                module: 'quotation', child: QuoteApprovalsScreen())),
        _push(
            Routes.quoteWinLoss,
            const ModuleGuard(
                module: 'quotation', child: QuoteWinLossScreen())),
        _r(Routes.payments,
            const ModuleGuard(module: 'payment', child: PaymentsScreen())),
        _push(Routes.paymentDetail,
            const ModuleGuard(module: 'payment', child: PaymentDetailScreen())),
        _push(Routes.invoiceDetail,
            const ModuleGuard(module: 'payment', child: InvoiceDetailScreen())),
        _r(Routes.products, const ProductsScreen()),
        _push(Routes.productDetail, const ProductDetailScreen()),
        _r(Routes.billing, const BillingScreen()),
        _r(Routes.reports, const ReportsScreen()),
        // Operations
        // Each screen sits behind the webapp's ModuleGuard for its own module
        // (`project` for Projects, `project_task` for Tasks), so a role
        // without it — or a link opened by such a role — gets the lock panel
        // and fires no request.
        _r(
            Routes.opsHome,
            const ModuleGuard(
                module: 'project',
                anyOf: ['project_task'],
                child: OpsHomeScreen())),
        _r(Routes.opsProjects,
            const ModuleGuard(module: 'project', child: ProjectsScreen())),
        _push(Routes.projectDetail,
            const ModuleGuard(module: 'project', child: ProjectDetailScreen())),
        _push(Routes.createProject,
            const ModuleGuard(module: 'project', child: CreateProjectScreen())),
        _push(Routes.editProject,
            const ModuleGuard(module: 'project', child: EditProjectScreen())),
        _r(Routes.opsTasks,
            const ModuleGuard(module: 'project_task', child: OpsTasksScreen())),
        _push(
            Routes.opsTaskDetail,
            const ModuleGuard(
                module: 'project_task', child: OpsTaskDetailScreen())),
        _push(
            Routes.opsSubtask,
            const ModuleGuard(
                module: 'project_task', child: SubtaskDetailScreen())),
        _push(
            Routes.createTask,
            const ModuleGuard(
                module: 'project_task', child: CreateTaskScreen())),
        _push(Routes.editTask,
            const ModuleGuard(module: 'project_task', child: EditTaskScreen())),
        // Helpdesk — the list, boards and forms sit behind the webapp's
        // ModuleGuard('issue'). The ticket itself does not: a ticket's assignee
        // may always read it, even without the Helpdesk module (the server
        // allows it, and the webapp leaves /helpdesk/tickets/:id unguarded).
        _r(Routes.helpHome,
            const ModuleGuard(module: 'issue', child: HelpHomeScreen())),
        _r(Routes.tickets,
            const ModuleGuard(module: 'issue', child: TicketsScreen())),
        _push(Routes.ticketDetail, const TicketDetailScreen()),
        _push(Routes.createTicket,
            const ModuleGuard(module: 'issue', child: CreateTicketScreen())),
        _push(Routes.editTicket,
            const ModuleGuard(module: 'issue', child: EditTicketScreen())),
        _push(Routes.ticketTrash,
            const ModuleGuard(module: 'issue', child: TicketTrashScreen())),
        _r(Routes.helpBoards,
            const ModuleGuard(module: 'issue', child: BoardsScreen())),
        // Training
        // Admin surfaces sit behind the webapp's TrainingAdminGuard; My
        // Trainings and the lesson player are every learner's.
        _r(Routes.lmsOverview, const LmsAdminGuard(child: LmsOverviewScreen())),
        _r(Routes.lmsCourses, const LmsAdminGuard(child: LmsCoursesScreen())),
        _push(Routes.lmsCourseDetail,
            const LmsAdminGuard(child: LmsCourseDetailScreen())),
        _push(
            Routes.lmsBuilder, const LmsAdminGuard(child: LmsBuilderScreen())),
        _r(Routes.lmsLearners, const LmsAdminGuard(child: LmsLearnersScreen())),
        _push(Routes.lmsLearnerDetail,
            const LmsAdminGuard(child: LmsLearnerDetailScreen())),
        _r(Routes.lmsMy, const LmsMyCoursesScreen()),
        _push(Routes.lmsPlayer, const LmsPlayerScreen()),
        // Cross-cutting
        _r(Routes.dashboard, const DashboardScreen()),
        _push(Routes.notifications, const NotificationsScreen()),
        _push(Routes.productTours, const ProductToursScreen()),
        _slide(Routes.attendance, const AttendanceIntroScreen()),
        _slide(Routes.attendanceLocation, const AttendanceLocationScreen()),
        _slide(Routes.attendanceReminder, const AttendanceReminderScreen()),
        _slide(Routes.attendanceAllSet, const AttendanceAllSetScreen()),
        _push(Routes.myAttendance, const MyAttendanceScreen()),
        _push(Routes.attendanceHistory, const AttendanceHistoryScreen()),
        _push(Routes.attendanceDay, const AttendanceDayScreen()),
        _push(Routes.fieldPulse, const FieldPulseScreen()),
        _push(Routes.nearbyPlaces, const NearbyPlacesScreen()),
        _r(Routes.rewards, const RewardsScreen()),
        // Unified Approvals. Webapp: no module guard — anyone may have
        // requests of their own, and the server scopes every row; what a
        // viewer may do comes from the rows' `can_*` flags.
        GoRoute(
          path: Routes.approvals,
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            name: Routes.approvals,
            child: ApprovalsScreen(
              initialTab: state.uri.queryParameters['tab'],
              initialKind: state.uri.queryParameters['kind'],
            ),
          ),
        ),
        GoRoute(
          path: Routes.approvalDetail,
          builder: (context, state) => ApprovalDetailScreen(
              approvalId: state.uri.queryParameters['id'] ?? ''),
        ),
        _r(Routes.members, const MembersScreen()),
        _push(Routes.memberDetail, const MemberDetailScreen()),
        _r(Routes.teams, const TeamsScreen()),
        _r(Routes.roles, const RolesScreen()),
        _push(Routes.messages, const MessagesScreen()),
        _push(Routes.chat, const ChatScreen()),
        _push(Routes.channels, const ChannelsScreen()),
        GoRoute(
          path: Routes.channelChat,
          builder: (context, state) => ConversationScreen(
              conversationId: state.uri.queryParameters['id'] ?? ''),
        ),
        GoRoute(
          path: Routes.channelDetails,
          builder: (context, state) => ConversationDetailsScreen(
              conversationId: state.uri.queryParameters['id'] ?? ''),
        ),
        // Accounting (plan §4). Home is the landing for the Accountant /
        // Finance Viewer roles, whose grants are all `acc_*`.
        _r(Routes.accHome, const AccHomeScreen()),
        _r(Routes.accInvoices, const AccInvoicesScreen()),
        _push(Routes.accNewInvoice, const AccNewInvoiceScreen()),
        _push(Routes.accDocumentDetail, const AccDocumentDetailScreen()),
        _push(Routes.accDocumentPrint, const AccDocumentPrintScreen()),
        _push(Routes.accStatus, const AccStatusScreen()),
        _r(Routes.accMoney, const AccMoneyScreen()),
        _r(Routes.accPurchases, const AccPurchasesScreen()),
        _push(Routes.accVendors, const AccVendorsScreen()),
        _push(Routes.accVendorDetail, const AccVendorDetailScreen()),
        _push(Routes.accReports, const AccReportsScreen()),
        _push(Routes.accReport, const AccReportScreen()),
        _push(Routes.accPeriods, const AccPeriodsScreen()),
      ],
    ),
  ],
);
