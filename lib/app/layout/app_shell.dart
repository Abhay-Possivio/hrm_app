// The two layouts of the web app:
//  - AdminShell:  AppLayout.tsx + Sidebar.tsx + Topbar.tsx (company admin, HR/IT)
//  - PortalShell: EmployeePortalLayout.tsx + EmployeePortalSidebar.tsx +
//                 EmployeePortalTopbar.tsx (employees, team leads)
//
// Phones get the menu as a drawer; screens 1024px and wider keep it docked
// on the left, like the web app. Links sit in groups that open and close
// (components/layout/NavGroups.tsx); the group holding the current page opens
// by itself, and open groups are remembered.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hrm_app/app/layout/noti_bell.dart';
import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';

const _pageBg = Color(0xFFF8F9FC);
const _gray50 = Color(0xFFF9FAFB);
const _gray200 = Color(0xFFE5E7EB);
const _gray400 = Color(0xFF9CA3AF);
const _gray500 = Color(0xFF6B7280);
const _gray600 = Color(0xFF4B5563);
const _gray900 = Color(0xFF111827);
const _red500 = Color(0xFFEF4444);

// ── Navigation model ────────────────────────────────────────────────────────

class NavEntry {
  const NavEntry(this.label, this.icon, this.path, {this.exact = false});

  final String label;
  final IconData icon;
  final String path;

  /// Like NavLink's `end`: only active on this exact path.
  final bool exact;

  bool isActive(String location) {
    if (exact || path == '/') return location == path;
    return location == path || location.startsWith('$path/');
  }
}

class NavSection {
  const NavSection(this.label, this.entries, {this.groups = const []});

  /// Small caption above the section.
  final String label;

  /// Links shown directly (e.g. Dashboard).
  final List<NavEntry> entries;

  /// Groups that open and close. Empty groups are hidden.
  final List<NavGroup> groups;
}

class NavGroup {
  const NavGroup(this.id, this.title, this.icon, this.entries);

  /// Stable id, used to remember whether the group is open.
  final String id;
  final String title;
  final IconData icon;
  final List<NavEntry> entries;
}

/// Sidebar.tsx, without the superadmin block.
List<NavSection> adminSections(Map<String, dynamic> user) {
  final mobile = user['mobile_punch_module'] == true;
  final isCompanyAdmin = user.isCompanyAdmin;
  final isTeamLead = user.isTeamLead;
  final isBranchStaff = !isCompanyAdmin && !isTeamLead;
  final canDocuments = user.canDocuments;
  final canPayroll = user.canPayroll;

  return [
    if (isCompanyAdmin || isBranchStaff)
      NavSection(
        isCompanyAdmin ? 'Enterprise' : 'Branch',
        const [NavEntry('Dashboard', Icons.dashboard_outlined, '/')],
        groups: [
          NavGroup('people', 'People', Icons.groups_outlined, [
            const NavEntry('Employees', Icons.groups_outlined, '/admin/employees'),
            if (canDocuments) const NavEntry('Documents', Icons.assignment_late_outlined, '/admin/documents'),
            const NavEntry('Assets', Icons.inventory_2_outlined, '/admin/assets'),
          ]),
          const NavGroup('time', 'Time & Attendance', Icons.schedule_outlined, [
            NavEntry('Attendance', Icons.description_outlined, '/admin/attendance', exact: true),
            NavEntry('Leave Management', Icons.description_outlined, '/admin/leaves', exact: true),
            NavEntry('Leave Settings', Icons.event_note_outlined, '/admin/leaves/settings'),
            NavEntry('Corrections', Icons.edit_outlined, '/admin/corrections'),
            NavEntry('Overtime Approval', Icons.timer_outlined, '/admin/overtime', exact: true),
            NavEntry('Overtime Requests', Icons.assignment_turned_in_outlined, '/admin/overtime/requests'),
            NavEntry('Violations', Icons.gpp_maybe_outlined, '/admin/violations'),
            NavEntry('Holidays', Icons.event_available_outlined, '/admin/holidays'),
          ]),
          NavGroup('mobile', 'Mobile Punch', Icons.smartphone_outlined, [
            if (mobile) ...const [
              NavEntry('Mobile Punch Setup', Icons.tune_outlined, '/admin/mobile-setup'),
              NavEntry('Mobile Punches', Icons.where_to_vote_outlined, '/admin/mobile-punches'),
              NavEntry('Live Tracking', Icons.navigation_outlined, '/admin/tracking'),
            ],
          ]),
          NavGroup('payroll', 'Payroll', Icons.account_balance_wallet_outlined, [
            if (canPayroll) ...const [
              NavEntry('Payroll', Icons.account_balance_wallet_outlined, '/admin/payroll', exact: true),
              NavEntry('Salaries', Icons.payments_outlined, '/admin/payroll/salaries'),
            ],
          ]),
          const NavGroup('setup', 'Reports & Setup', Icons.bar_chart_outlined, [
            NavEntry('Reports', Icons.bar_chart_outlined, '/admin/reports'),
            NavEntry('Configuration', Icons.settings_outlined, '/admin/attendance/settings'),
            NavEntry('Hardware Devices', Icons.smartphone_outlined, '/admin/devices'),
          ]),
          NavGroup('organization', 'Organization', Icons.apartment_outlined, [
            if (isCompanyAdmin) ...const [
              NavEntry('Branches', Icons.place_outlined, '/admin/branches'),
              NavEntry('Access Control', Icons.verified_user_outlined, '/admin/users'),
              NavEntry('Audit Trail', Icons.history, '/audit'),
            ],
          ]),
        ],
      ),
    if (isTeamLead)
      const NavSection(
        'Team Management',
        [NavEntry('Team Dashboard', Icons.dashboard_outlined, '/')],
        groups: [
          NavGroup('team', 'My Team', Icons.groups_outlined, [
            NavEntry('Leave Requests', Icons.description_outlined, '/team/leaves'),
            NavEntry('Team Attendance', Icons.bar_chart_outlined, '/team/attendance'),
            NavEntry('Team Corrections', Icons.edit_outlined, '/team/corrections'),
            NavEntry('Team Overtime Requests', Icons.timer_outlined, '/team/overtime'),
          ]),
        ],
      ),
  ];
}

/// EmployeePortalSidebar.tsx
List<NavSection> portalSections(Map<String, dynamic> user) {
  final isTeamLead = user.isTeamLead;
  final mobile = user['mobile_punch_module'] == true;
  return [
    NavSection(
      'Self Service',
      [
        NavEntry(
          isTeamLead ? 'Team Dashboard' : 'My Dashboard',
          Icons.dashboard_outlined,
          isTeamLead ? '/team/dashboard' : '/portal',
          exact: true,
        ),
        if (isTeamLead) const NavEntry('My Personal Dashboard', Icons.account_circle_outlined, '/portal/dashboard'),
        // The app's own Clock In / Out screen (not on the web).
        if (mobile) const NavEntry('Clock In / Out', Icons.fingerprint, '/portal/punch'),
      ],
      groups: [
        const NavGroup('portal-time', 'Attendance & Leave', Icons.calendar_month_outlined, [
          NavEntry('My Attendance', Icons.calendar_month_outlined, '/portal/attendance'),
          NavEntry('Apply for Leave', Icons.assignment_outlined, '/portal/leaves'),
          NavEntry('My Overtime', Icons.timer_outlined, '/portal/overtime'),
        ]),
        // Only when payroll is part of the company's plan.
        NavGroup('portal-pay', 'My Pay', Icons.account_balance_wallet_outlined, [
          if (user.payrollModule) ...const [
            NavEntry('My Salary', Icons.payments_outlined, '/portal/salary'),
            NavEntry('My Payslips', Icons.account_balance_wallet_outlined, '/portal/payslips'),
            NavEntry('Leave Salary', Icons.flight_takeoff_rounded, '/portal/leave-salary'),
          ],
        ]),
        const NavGroup('portal-me', 'Personal', Icons.account_circle_outlined, [
          NavEntry('My Profile', Icons.account_circle_outlined, '/portal/profile'),
          NavEntry('My Documents', Icons.description_outlined, '/portal/documents'),
          NavEntry('My Assets', Icons.inventory_2_outlined, '/portal/assets'),
          NavEntry('Alerts & Messages', Icons.notifications_none, '/portal/alerts'),
        ]),
        NavGroup('portal-team', 'Team Management', Icons.groups_outlined, [
          if (isTeamLead) ...[
            const NavEntry('Team Attendance', Icons.bar_chart_outlined, '/team/attendance'),
            const NavEntry('Team Leave Requests', Icons.assignment_turned_in_outlined, '/team/leaves'),
            const NavEntry('Team Corrections', Icons.edit_outlined, '/team/corrections'),
            const NavEntry('Team Overtime Requests', Icons.timer_outlined, '/team/overtime'),
            if (mobile) const NavEntry('Team Mobile Punches', Icons.where_to_vote_outlined, '/team/mobile-punches'),
          ],
        ]),
      ],
    ),
  ];
}

/// Which menu groups are open (remembered on the phone, like the web's localStorage).
class _OpenGroups extends ChangeNotifier {
  _OpenGroups._() {
    SharedPreferences.getInstance().then((p) {
      _open.addAll(p.getStringList(_key) ?? const []);
      notifyListeners();
    }).catchError((_) {});
  }

  static final instance = _OpenGroups._();
  static const _key = 'sidebar-open-groups';
  final Set<String> _open = {};

  bool isOpen(String id) => _open.contains(id);

  void set(String id, bool open) {
    if (open == _open.contains(id)) return;
    open ? _open.add(id) : _open.remove(id);
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setStringList(_key, _open.toList())).catchError((_) => true);
  }
}

// ── Sidebar styles (indigo console vs. emerald portal) ──────────────────────

class _NavStyle {
  const _NavStyle({
    required this.width,
    required this.padding,
    required this.logoSize,
    required this.logoRadius,
    required this.logoGradient,
    required this.logoInitialSize,
    required this.logoNameSize,
    required this.logoGap,
    required this.labelSize,
    required this.labelColor,
    required this.sectionGap,
    required this.itemPadding,
    required this.itemRadius,
    required this.itemFontSize,
    required this.itemWeight,
    required this.iconSize,
    required this.iconGap,
    required this.activeBg,
    required this.activeFg,
    required this.activeBorder,
  });

  final double width;
  final EdgeInsets padding;
  final double logoSize;
  final double logoRadius;
  final List<Color> logoGradient;
  final double logoInitialSize;
  final double logoNameSize;
  final double logoGap;
  final double labelSize;
  final Color labelColor;
  final double sectionGap;
  final EdgeInsets itemPadding;
  final double itemRadius;
  final double itemFontSize;
  final FontWeight itemWeight;
  final double iconSize;
  final double iconGap;
  final Color activeBg;
  final Color activeFg;
  final Color activeBorder;

  // Sizes are a little larger than the compact web sidebar so items are
  // comfortable to tap.
  static const admin = _NavStyle(
    width: 250,
    padding: EdgeInsets.all(16),
    logoSize: 28,
    logoRadius: 6,
    logoGradient: [Color(0xFF6366F1), Color(0xFFA855F7)],
    logoInitialSize: 14,
    logoNameSize: 16,
    logoGap: 24,
    labelSize: 9,
    labelColor: _gray400,
    sectionGap: 16,
    itemPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    itemRadius: 8,
    itemFontSize: 13,
    itemWeight: FontWeight.w600,
    iconSize: 18,
    iconGap: 10,
    activeBg: Color(0xFFEEF2FF),
    activeFg: Color(0xFF4338CA),
    activeBorder: Color(0xFFE0E7FF),
  );

  static const portal = _NavStyle(
    width: 280,
    padding: EdgeInsets.all(24),
    logoSize: 32,
    logoRadius: 8,
    logoGradient: [Color(0xFF10B981), Color(0xFF14B8A6)],
    logoInitialSize: 18,
    logoNameSize: 18,
    logoGap: 40,
    labelSize: 10,
    labelColor: _gray600,
    sectionGap: 32,
    itemPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    itemRadius: 12,
    itemFontSize: 14,
    itemWeight: FontWeight.w500,
    iconSize: 20,
    iconGap: 12,
    activeBg: Color(0xFFECFDF5),
    activeFg: Color(0xFF059669),
    activeBorder: Color(0xFFA7F3D0),
  );
}

class _SideNav extends StatelessWidget {
  const _SideNav({
    required this.style,
    required this.companyName,
    required this.sections,
    required this.location,
    this.account,
  });

  final _NavStyle style;
  final String companyName;
  final List<NavSection> sections;
  final String location;

  /// Staff only: My Account (password), just above Logout.
  final NavEntry? account;

  void _go(BuildContext context, String path) {
    Scaffold.maybeOf(context)?.closeDrawer();
    if (path != location) context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: style.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Logo
            Padding(
              padding: EdgeInsets.only(bottom: style.logoGap),
              child: Row(
                children: [
                  Container(
                    width: style.logoSize,
                    height: style.logoSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(style.logoRadius),
                      gradient: LinearGradient(
                        begin: Alignment.bottomLeft,
                        end: Alignment.topRight,
                        colors: style.logoGradient,
                      ),
                    ),
                    child: Text(
                      companyName.characters.first.toUpperCase(),
                      style: TextStyle(
                        fontSize: style.logoInitialSize,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      companyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: style.logoNameSize,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: _gray900,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Navigation
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (var s = 0; s < sections.length; s++) ...[
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        style.itemPadding.left,
                        s == 0 ? 0 : style.sectionGap,
                        0,
                        6,
                      ),
                      child: Text(
                        sections[s].label.toUpperCase(),
                        style: TextStyle(
                          fontSize: style.labelSize,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: style.labelColor,
                        ),
                      ),
                    ),
                    for (final entry in sections[s].entries)
                      _NavTile(
                        style: style,
                        icon: entry.icon,
                        label: entry.label,
                        active: entry.isActive(location),
                        onTap: () => _go(context, entry.path),
                      ),
                    for (final group in sections[s].groups)
                      if (group.entries.isNotEmpty)
                        _NavGroupTile(
                          style: style,
                          group: group,
                          location: location,
                          onGo: (path) => _go(context, path),
                        ),
                  ],
                ],
              ),
            ),

            if (account != null)
              _NavTile(
                style: style,
                icon: account!.icon,
                label: account!.label,
                active: location == account!.path,
                onTap: () => _go(context, account!.path),
              ),

            // Logout
            _NavTile(
              style: style,
              icon: Icons.logout,
              label: 'Logout',
              active: false,
              color: _red500.withValues(alpha: 0.8),
              onTap: () {
                Scaffold.maybeOf(context)?.closeDrawer();
                context.read<AuthStore>().logout();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A group that opens and closes. The group holding the current page opens by itself.
class _NavGroupTile extends StatelessWidget {
  const _NavGroupTile({required this.style, required this.group, required this.location, required this.onGo});

  final _NavStyle style;
  final NavGroup group;
  final String location;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final groups = _OpenGroups.instance;
    final hasActive = group.entries.any((e) => e.isActive(location));
    if (hasActive && !groups.isOpen(group.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => groups.set(group.id, true));
    }
    return ListenableBuilder(
      listenable: groups,
      builder: (context, _) {
        final open = groups.isOpen(group.id) || hasActive;
        final titleColor = hasActive && !open ? style.activeFg : const Color(0xFF374151);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Semantics(
                button: true,
                expanded: open,
                child: InkWell(
                  borderRadius: BorderRadius.circular(style.itemRadius),
                  onTap: () => groups.set(group.id, !open),
                  child: Padding(
                    padding: style.itemPadding,
                    child: Row(
                      children: [
                        Icon(group.icon, size: style.iconSize, color: _gray400),
                        SizedBox(width: style.iconGap),
                        Expanded(
                          child: Text(
                            group.title,
                            style: TextStyle(fontSize: style.itemFontSize, fontWeight: FontWeight.w700, color: titleColor),
                          ),
                        ),
                        AnimatedRotation(
                          turns: open ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: const Icon(Icons.expand_more_rounded, size: 18, color: _gray400),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (open)
              for (final entry in group.entries)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: _NavTile(
                    style: style,
                    icon: entry.icon,
                    label: entry.label,
                    active: entry.isActive(location),
                    onTap: () => onGo(entry.path),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.style,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.color,
  });

  final _NavStyle style;
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (active ? style.activeFg : _gray500);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(style.itemRadius),
      side: active ? BorderSide(color: style.activeBorder) : BorderSide.none,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: active,
        button: true,
        child: Material(
          color: active ? style.activeBg : Colors.transparent,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: style.itemPadding,
              child: Row(
                children: [
                  Icon(icon, size: style.iconSize, color: fg),
                  SizedBox(width: style.iconGap),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: style.itemFontSize,
                        fontWeight: style.itemWeight,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Shared frame ────────────────────────────────────────────────────────────

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _today({bool withYear = false}) {
  final now = DateTime.now();
  final base = 'Today, ${_months[now.month - 1]} ${now.day}';
  return withYear ? '$base, ${now.year}' : base;
}

class _Frame extends StatelessWidget {
  const _Frame({
    required this.style,
    required this.sidebar,
    required this.appBar,
    required this.child,
  });

  final _NavStyle style;
  final Widget sidebar;
  final PreferredSizeWidget Function(bool docked) appBar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1024) {
          return Scaffold(
            backgroundColor: _pageBg,
            body: Row(
              children: [
                Container(
                  width: style.width,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(right: BorderSide(color: _gray200)),
                  ),
                  child: sidebar,
                ),
                Expanded(
                  child: Scaffold(
                    backgroundColor: _pageBg,
                    appBar: appBar(true),
                    body: child,
                  ),
                ),
              ],
            ),
          );
        }
        return Scaffold(
          backgroundColor: _pageBg,
          appBar: appBar(false),
          drawer: Drawer(
            width: style.width,
            backgroundColor: Colors.white,
            shape: const RoundedRectangleBorder(),
            child: sidebar,
          ),
          body: child,
        );
      },
    );
  }
}

PreferredSizeWidget _topBar({
  required String title,
  required Widget subtitle,
  required List<Widget> actions,
}) {
  return AppBar(
    backgroundColor: Colors.white,
    foregroundColor: _gray900,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    shape: const Border(bottom: BorderSide(color: _gray200)),
    titleSpacing: 16,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _gray900),
        ),
        subtitle,
      ],
    ),
    actions: [...actions, const SizedBox(width: 12)],
  );
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    // Hidden on narrow phones, like `hidden min-[400px]:block` on the web.
    if (MediaQuery.sizeOf(context).width < 400) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _gray50,
        border: Border.all(color: _gray200),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _gray500),
      ),
    );
  }
}

// ── Admin console ───────────────────────────────────────────────────────────

class AdminShell extends StatelessWidget {
  const AdminShell({
    super.key,
    required this.location,
    required this.title,
    required this.child,
  });

  final String location;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthStore>().user ?? const <String, dynamic>{};
    const style = _NavStyle.admin;

    return _Frame(
      style: style,
      sidebar: _SideNav(
        style: style,
        companyName: user.companyName,
        sections: adminSections(user),
        location: location,
        account: const NavEntry('My Account', Icons.key_outlined, '/account'),
      ),
      appBar: (docked) => _topBar(
        title: title,
        subtitle: const Text(
          'Real-time management & analytics',
          style: TextStyle(fontSize: 12, color: _gray500),
        ),
        actions: [
          _DateChip(text: _today()),
          if (!user.isCompanyAdmin) ...[
            const NotificationBell(),
            const SizedBox(width: 8),
          ],
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _gray50,
              border: Border.all(color: _gray200),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person_outline, size: 16, color: _gray400),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ── Employee portal ─────────────────────────────────────────────────────────

class PortalShell extends StatelessWidget {
  const PortalShell({
    super.key,
    required this.location,
    required this.title,
    required this.child,
  });

  final String location;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthStore>().user ?? const <String, dynamic>{};
    const style = _NavStyle.portal;

    // "/" shows the portal home, so highlight its menu item there too.
    final navLocation = location == '/' ? (user.isTeamLead ? '/team/dashboard' : '/portal') : location;

    return _Frame(
      style: style,
      sidebar: _SideNav(
        style: style,
        companyName: user.companyName,
        sections: portalSections(user),
        location: navLocation,
      ),
      appBar: (docked) => _topBar(
        title: title,
        subtitle: Text.rich(
          TextSpan(
            text: 'Welcome back, ',
            style: const TextStyle(fontSize: 12, color: _gray500),
            children: [
              TextSpan(
                text: user.username,
                style: const TextStyle(fontWeight: FontWeight.w500, color: Color(0xFF059669)),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          _DateChip(text: _today(withYear: true)),
          const NotificationBell(),
          const SizedBox(width: 8),
          Tooltip(
            message: 'My profile',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.go('/portal/profile'),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_outline, size: 20, color: Color(0xFF059669)),
              ),
            ),
          ),
        ],
      ),
      child: child,
    );
  }
}