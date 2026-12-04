import 'package:flutter/widgets.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../auth/domain/entities/module_access.dart';

/// A leaf row inside a grouped [NavEntry] (e.g. "Customers" under "CRM").
class NavGroupChild {
  final String label;
  final String path;

  /// Backend module keys (`docs-flutter/permissions.md`) that make this row
  /// visible. Empty = never gated.
  final List<String> modules;
  const NavGroupChild(this.label, this.path, {this.modules = const []});
}

/// One top-level drawer/landing destination.
class NavEntry {
  final String key;
  final String label;
  final IconData icon;
  final String? path; // for direct items (and the group "home")
  final List<NavGroupChild> children;

  /// Backend module keys that make this entry visible. A group lists every key
  /// its children use, so the parent disappears only when all of them do.
  final List<String> modules;

  /// A subscription-plan feature (`/billing/features/me/`) the entry also
  /// needs. Null = not plan-gated. Checked by the drawer only: the landing
  /// fallback keeps to modules, and an accounting-only role on a plan without
  /// the feature lands on the Accounting home, which says so in words.
  final String? planFeature;

  /// Whether [landingPathFor] may pick this entry as a role's first screen.
  /// Off for an entry every user sees (Training's "My Trainings"), which would
  /// otherwise outrank the sections a role was actually given.
  final bool landing;
  const NavEntry({
    required this.key,
    required this.label,
    required this.icon,
    this.path,
    this.children = const [],
    this.modules = const [],
    this.planFeature,
    this.landing = true,
  });

  bool get isGroup => children.isNotEmpty;

  /// Where tapping this entry actually goes — its own path, or its first
  /// child's when it is a path-less group (People, Training).
  String? get landingPath =>
      path ?? (children.isNotEmpty ? children.first.path : null);
}

/// The app's top-level sections, in the order the drawer renders them. The
/// single source of truth for both [AppDrawer] and the router's post-login
/// landing screen — a module key gates the same entry the same way in both
/// places, so a role's first screen is always one it can also see in the menu.
/// The dashboard modules — any one of them unlocks the Dashboard, as on web
/// (`DASHBOARD_MODULE_KEYS`). The server grants these four; a plain
/// `dashboard` key is kept for older payloads that still send it.
const List<String> dashboardModuleKeys = [
  'admin_dashboard',
  'crm_dashboard',
  'pmo_dashboard',
  'issue_dashboard',
  'dashboard',
];

/// The Approvals entry's key — the drawer puts the pending count on it.
const String approvalsNavKey = 'approvals';

/// The Channels entry's key — the drawer puts the unread count on it.
const String channelsNavKey = 'channels';

/// The backend module behind Field Pulse (field-team check-ins). The webapp
/// lists its Field Pulse item for any `field_tracking` grant (`can_read` for
/// managers, a create-only grant for tracked members).
const String fieldTrackingModuleKey = 'field_tracking';

/// Field Pulse's drawer row (under CRM). It opens the team view for a
/// manager and My Attendance for a tracked member; the drawer also hides it
/// once `context/` says the user is neither (a `field_tracking` grant whose
/// scope reaches no one else, and no `can_create`).
const String fieldPulseNavPath = Routes.fieldPulse;

const List<NavEntry> navCatalog = [
  NavEntry(
      key: 'dashboard',
      label: 'Dashboard',
      icon: PhosphorIconsRegular.layout,
      path: Routes.dashboard,
      modules: dashboardModuleKeys),
  // Unified Approvals — for everyone signed in, as on the webapp
  // (`requires: 'signedIn'`): anyone may have requests of their own and the
  // server scopes every row, so the entry is never module-gated. Never a
  // landing screen — it would otherwise outrank the sections a role was
  // actually given.
  NavEntry(
      key: approvalsNavKey,
      label: 'Approvals',
      icon: PhosphorIconsRegular.sealCheck,
      path: Routes.approvals,
      landing: false),
  // Channels (team chat) — for everyone signed in on a plan with
  // `team_chat`, as on the webapp (`requires: 'signedIn'`, not a module).
  NavEntry(
      key: channelsNavKey,
      label: 'Channels',
      icon: PhosphorIconsRegular.hash,
      path: Routes.channels,
      planFeature: 'team_chat',
      landing: false),
  NavEntry(
      key: 'crm',
      label: 'CRM',
      icon: PhosphorIconsRegular.usersThree,
      path: Routes.home,
      modules: [
        'lead',
        'customer',
        'quotation',
        'payment',
        'task',
        'followup',
        'contact',
        'call_log',
      ],
      children: [
        NavGroupChild('Customers', Routes.customers, modules: ['customer']),
        NavGroupChild('Quotes', Routes.quotes, modules: ['quotation']),
        NavGroupChild('Payments', Routes.payments, modules: ['payment']),
        NavGroupChild('Field Pulse', fieldPulseNavPath,
            modules: [fieldTrackingModuleKey]),
      ]),
  NavEntry(
      key: 'ops',
      label: 'Operations',
      icon: PhosphorIconsRegular.kanban,
      path: Routes.opsHome,
      modules: ['project', 'project_task']),
  NavEntry(
      key: 'helpdesk',
      label: 'Helpdesk',
      icon: PhosphorIconsRegular.headset,
      path: Routes.helpHome,
      modules: ['issue']),
  NavEntry(
      key: 'rewards',
      label: 'My Rewards',
      icon: PhosphorIconsRegular.trophy,
      path: Routes.rewards,
      modules: ['milestone']),
  // Webapp Training group: gated on the `lms` plan feature only — every user
  // on the plan gets "My Trainings" (their own enrolments); the three admin
  // surfaces (`staffHidden`) need the `course` module.
  NavEntry(
      key: 'training',
      label: 'Training',
      icon: PhosphorIconsRegular.graduationCap,
      planFeature: 'lms',
      landing: false,
      children: [
        NavGroupChild('Training Dashboard', Routes.lmsOverview,
            modules: ['course']),
        NavGroupChild('My Trainings', Routes.lmsMy),
        NavGroupChild('Learners', Routes.lmsLearners, modules: ['course']),
        NavGroupChild('Course builder', Routes.lmsCourses, modules: ['course']),
      ]),
  NavEntry(
      key: 'products',
      label: 'Products',
      icon: PhosphorIconsRegular.package,
      path: Routes.products,
      modules: ['product']),
  NavEntry(
      key: 'users',
      label: 'People',
      icon: PhosphorIconsRegular.users,
      modules: [
        'user_management',
        'team',
        'role'
      ],
      children: [
        NavGroupChild('Members', Routes.members, modules: ['user_management']),
        NavGroupChild('Teams', Routes.teams, modules: ['team']),
        NavGroupChild('Roles & permissions', Routes.roles, modules: ['role']),
      ]),
  NavEntry(
      key: 'reports',
      label: 'Reports',
      icon: PhosphorIconsRegular.chartBar,
      path: Routes.reports,
      modules: ['report']),
  NavEntry(
      key: 'billing',
      label: 'Billing',
      icon: PhosphorIconsRegular.creditCard,
      path: Routes.billing,
      // An org-level, admin-only screen — subscription/plan/storage, the same
      // class as Settings and the admin Dashboard per permissions.md — not the
      // CRM `payment` module a plain CRM User already has.
      modules: ['settings']),
  NavEntry(
      key: 'accounting',
      label: 'Accounting',
      icon: PhosphorIconsRegular.calculator,
      path: Routes.accHome,
      planFeature: 'accounting',
      // The seven permission areas the accounting module ships with. They are
      // already returned by `/auth/me/modules/`, and no other entry lists any
      // of them - so an Accountant or Finance Viewer failed `canAny` for every
      // entry above, got an empty drawer, and was landed on a Dashboard that
      // 403s with only Logout working.
      modules: [
        'acc_setup',
        'acc_document',
        'acc_purchase',
        'acc_settlement',
        'acc_period',
        'acc_journal',
        'acc_report',
      ],
      children: [
        NavGroupChild('Invoices', Routes.accInvoices,
            modules: ['acc_document']),
        NavGroupChild('Money', Routes.accMoney, modules: ['acc_settlement']),
        NavGroupChild('Purchases', Routes.accPurchases,
            modules: ['acc_purchase']),
        NavGroupChild('Vendors', Routes.accVendors, modules: ['acc_purchase']),
        NavGroupChild('Reports', Routes.accReports, modules: ['acc_report']),
        NavGroupChild('Periods', Routes.accPeriods, modules: ['acc_period']),
        NavGroupChild('Status', Routes.accStatus, modules: ['acc_setup']),
      ]),
];

/// The Dashboard's panel tabs (`?tab=`) and the module that unlocks each —
/// webapp `DASH_TAB_MODULE`: Admin (our Business) ← `admin_dashboard`, CRM ←
/// `crm_dashboard`, Operations ← `pmo_dashboard`, Helpdesk ←
/// `issue_dashboard`. The legacy `dashboard` key keeps Business for older
/// payloads.
const Map<String, List<String>> dashboardPanelModules = {
  'business': ['admin_dashboard', 'dashboard'],
  'crm': ['crm_dashboard'],
  'ops': ['pmo_dashboard'],
  'help': ['issue_dashboard'],
};

/// The Dashboard tabs [access] may see, in nav order. `null` access (mock
/// mode, still loading, failed fetch) is not gated — same rule as the drawer.
List<String> visibleDashboardTabs(ModuleAccess? access) => [
      for (final e in dashboardPanelModules.entries)
        if (access == null || access.canAny(e.value)) e.key,
    ];

/// The first screen a signed-in user should actually land on.
///
/// [access] is `null` while it hasn't loaded yet, or for mock mode / a failed
/// fetch — in every one of those cases the Dashboard is still the honest
/// default (the network blip philosophy in [ModuleAccess] applies here too:
/// we don't know the role, so we don't guess it away from Dashboard). Once
/// access is known, this walks [navCatalog] in the same order the drawer
/// renders it and returns the first entry the role can actually see — the
/// same rule twice guarantees a user's landing screen is always something
/// their own menu also offers, so they never land somewhere blocked.
String landingPathFor(ModuleAccess? access) {
  if (access == null) return Routes.dashboard;
  for (final e in navCatalog) {
    if (e.landing && access.canAny(e.modules)) {
      final path = e.landingPath;
      if (path != null) return path;
    }
  }
  // A role with no readable module at all still needs somewhere to sit;
  // Dashboard's own "No access" retry state is a better dead end than a
  // router loop with nowhere to resolve to.
  return Routes.dashboard;
}
