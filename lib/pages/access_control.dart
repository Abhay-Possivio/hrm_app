// Port of features/admin/users/UserManagementPage.tsx ("Access Control",
// company admins only): staff accounts with their role and branch scope,
// provisioning new staff, editing branch access, setting a staff password, and suspend / restore.
//
// Compact layout:
//   Header (one line): icon · Access Control · subtitle · Provision Staff
//   [error banner]
//   Staff card: title · counts (staff, admins, suspended)
//     wide: table (Account · Role · Status · Branch scope · Payroll · actions)
//     phones: compact rows (account + actions · status + scope · payroll switches)

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/auth/change_password.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/tenantuser_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _roles = [
  ('HR', 'HR Manager'),
  ('TEAM_LEAD', 'Team Lead'),
  ('BRANCH_MANAGER', 'Branch Manager'),
  ('VIEWER', 'IT Support / Viewer'),
];

// ── Design tokens ───────────────────────────────────────────────────────────

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const purple50 = Color(0xFFFAF5FF);
  static const purple200 = Color(0xFFE9D5FF);
  static const purple600 = Color(0xFF9333EA);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
}

/// A tinted color set: soft background, border, and foreground.
class _Tone {
  const _Tone(this.bg, this.border, this.fg);

  final Color bg;
  final Color border;
  final Color fg;
}

const _indigo = _Tone(_K.indigo50, _K.indigo100, _K.indigo700);
const _purple = _Tone(_K.purple50, _K.purple200, _K.purple600);
const _gray = _Tone(_K.gray100, _K.gray200, _K.gray600);
const _red = _Tone(_K.red50, _K.red200, _K.red600);

class _T {
  static const tabular = [FontFeature.tabularFigures()];

  static const title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900);
  static const subtitle = TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500);
  static const fieldLabel = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray700);
  static const sectionLabel = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: _K.gray500);
  static const columnHead = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);
}

const _cardRadius = 14.0;
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

String _roleName(TenantUser u) {
  if (u.isPrimaryAdmin) return 'Main admin';
  if (u.isCompanyAdmin) return 'Admin';
  if (u.role.isEmpty) return 'Staff';
  for (final (code, name) in _roles) {
    if (code == u.role) return name;
  }
  return u.role;
}

// ── Page ────────────────────────────────────────────────────────────────────

class AccessControlPage extends StatefulWidget {
  const AccessControlPage({super.key});

  @override
  State<AccessControlPage> createState() => _AccessControlPageState();
}

class _AccessControlPageState extends State<AccessControlPage> {
  List<TenantUser> _users = const [];
  List<BranchOption> _branches = const [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _refreshing = true);
    try {
      final results = await Future.wait([
        branchService.fetchBranchOptions(),
        tenantUserService.fetchUsers(),
      ]);
      if (!mounted) return;
      setState(() {
        _branches = results[0] as List<BranchOption>;
        _users = results[1] as List<TenantUser>;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to synchronize with server.');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _provision() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _ProvisionForm(branches: _branches),
    );
    if (created == true) {
      if (mounted) showToast(context, 'Staff account created');
      _load();
    }
  }

  Future<void> _toggleSuspend(TenantUser u) async {
    if (!u.isSuspended) {
      // The web suspends immediately; ask first, since it locks the person out.
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Suspend ${u.username}?',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900),
          ),
          content: const Text(
            'They will no longer be able to sign in until access is restored.',
            style: TextStyle(fontSize: 13, height: 1.45, color: _K.gray600),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _K.gray600),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _K.red600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Suspend'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await tenantUserService.toggleSuspension(u.id);
      if (!mounted) return;
      setState(() => _users = [for (final x in _users) x.id == u.id ? x.copyWith(isSuspended: !x.isSuspended) : x]);
      showToast(context, u.isSuspended ? 'Access restored for ${u.username}' : '${u.username} suspended');
    } catch (_) {
      if (mounted) showToast(context, 'Action failed.', error: true);
    }
  }

  /// Password reset by email is off: the company admin sets a new password for a staff login.
  Future<void> _setPassword(TenantUser u) async {
    final ok = await showSetPasswordSheet(
      context,
      who: u.username,
      onSave: (pw) => tenantUserService.setPassword(u.id, pw),
    );
    if (ok && mounted) showToast(context, 'Password updated.');
  }

  /// Payroll access switches on an HR user's row.
  Future<void> _setPayroll(TenantUser u, {bool? payroll, bool? settings}) async {
    final on = payroll ?? settings ?? false;
    try {
      final (p, s) = await tenantUserService.setPayrollAccess(u.id, payroll: payroll, settings: settings);
      if (!mounted) return;
      setState(() => _users = [
            for (final x in _users) x.id == u.id ? x.copyWith(canManagePayroll: p, canManagePayrollSettings: s) : x,
          ]);
      showToast(context, on ? 'Access given' : 'Access removed');
    } catch (_) {
      if (mounted) showToast(context, 'Could not change payroll access', error: true);
    }
  }

  Future<void> _editBranches(TenantUser u) async {
    final ids = await showDialog<List<int>>(
      context: context,
      builder: (_) => _BranchAccessDialog(user: u, branches: _branches),
    );
    if (ids == null || !mounted) return;
    setState(() {
      _users = [
        for (final x in _users)
          x.id == u.id
              ? x.copyWith(branches: [
                  for (final b in _branches)
                    if (ids.contains(b.id)) TenantUserBranch(id: b.id, name: b.name),
                ])
              : x,
      ];
    });
    showToast(context, 'Branch access updated for ${u.username}');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _PageSkeleton();

    return RefreshIndicator(
      color: _K.indigo600,
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final sm = width >= 640;
          final table = width >= 960;
          final gap = sm ? 14.0 : 12.0;

          final sections = <Widget>[
            _header(wide: sm),
            if (_error != null) _Banner(message: _error!, onRetry: _load),
            _staffCard(table: table),
          ];

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(sm ? 20 : 12),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) SizedBox(height: gap),
                        sections[i],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Header ──

  Widget _header({required bool wide}) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _K.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.indigo200),
          ),
          child: const Icon(Icons.admin_panel_settings_outlined, size: 18, color: _K.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Access Control',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: wide ? 19 : 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.25,
                    color: _K.gray900,
                  ),
                ),
              ),
              const Text(
                'Delegate authority and manage organization staff',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.subtitle,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _K.indigo600,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          onPressed: _provision,
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
          label: Text(wide ? 'Provision Staff' : 'Provision'),
        ),
      ],
    );
  }

  // ── Staff list ──

  Widget _staffCard({required bool table}) {
    final me = context.watch<AuthStore>().user ?? const <String, dynamic>{};
    final admins = _users.where((u) => u.isCompanyAdmin).length;
    final suspended = _users.where((u) => u.isSuspended).length;

    Widget body;
    if (_users.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(12),
        child: _EmptyState(
          icon: Icons.gpp_maybe_outlined,
          title: 'No subordinate users identified.',
          message: 'Provision HR, team lead or branch staff accounts to delegate access.',
          action: _LinkButton(label: 'Provision Staff', onTap: _provision),
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _users.length; i++) ...[
            if (i > 0) _divider,
            _UserRow(
              user: _users[i],
              me: me,
              table: table,
              onEditBranches: () => _editBranches(_users[i]),
              onToggleSuspend: () => _toggleSuspend(_users[i]),
              onSetPassword: () => _setPassword(_users[i]),
              onPayroll: (v) => _setPayroll(_users[i], payroll: v),
              onPayrollSettings: (v) => _setPayroll(_users[i], settings: v),
            ),
          ],
        ],
      );
    }

    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _K.indigo50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _K.indigo200),
                  ),
                  child: const Icon(Icons.badge_outlined, size: 15, color: _K.indigo600),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Staff accounts', style: _T.title),
                        TextSpan(
                          text: '  ${_users.length}',
                          style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _T.tabular),
                        ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (admins > 0) ...[
                  _Chip(text: '$admins admin${admins == 1 ? '' : 's'}', tone: _purple),
                  const SizedBox(width: 4),
                ],
                if (suspended > 0) ...[
                  _Chip(text: '$suspended suspended', tone: _red),
                  const SizedBox(width: 4),
                ],
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  onPressed: _refreshing ? null : _load,
                  icon: _refreshing
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded, size: 18, color: _K.gray500),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 2,
            child: _refreshing
                ? const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50)
                : const ColoredBox(color: _K.gray100),
          ),
          if (table && _users.isNotEmpty)
            Container(
              color: _K.gray50,
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: _tableRow(
                account: const Text('Account', style: _T.columnHead),
                role: const Text('Role', style: _T.columnHead),
                status: const Text('Status', style: _T.columnHead),
                scope: const Text('Branch scope', style: _T.columnHead),
                payroll: me.payrollModule ? const Text('Payroll', style: _T.columnHead) : const SizedBox.shrink(),
                actions: const SizedBox.shrink(),
              ),
            ),
          AnimatedOpacity(
            opacity: _refreshing ? 0.6 : 1,
            duration: const Duration(milliseconds: 150),
            child: body,
          ),
        ],
      ),
    );
  }
}

// ── One staff account ───────────────────────────────────────────────────────

Widget _tableRow({
  required Widget account,
  required Widget role,
  required Widget status,
  required Widget scope,
  required Widget payroll,
  required Widget actions,
}) {
  return Row(
    children: [
      Expanded(flex: 4, child: account),
      const SizedBox(width: 10),
      Expanded(flex: 2, child: role),
      const SizedBox(width: 10),
      Expanded(flex: 2, child: status),
      const SizedBox(width: 10),
      Expanded(flex: 4, child: scope),
      const SizedBox(width: 10),
      Expanded(flex: 3, child: payroll),
      const SizedBox(width: 6),
      SizedBox(width: 156, child: Align(alignment: Alignment.centerRight, child: actions)),
    ],
  );
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.me,
    required this.table,
    required this.onEditBranches,
    required this.onToggleSuspend,
    required this.onSetPassword,
    required this.onPayroll,
    required this.onPayrollSettings,
  });

  final TenantUser user;

  /// The signed-in admin (main admin rules, payroll plan).
  final Map<String, dynamic> me;
  final bool table;
  final VoidCallback onEditBranches;
  final VoidCallback onToggleSuspend;
  final VoidCallback onSetPassword;
  final ValueChanged<bool> onPayroll;
  final ValueChanged<bool> onPayrollSettings;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final admin = u.isCompanyAdmin;
    // Payroll access: HR users only (company admins always have it), and only with the payroll plan.
    final showPayroll = me.payrollModule && u.role == 'HR' && !admin;
    final isMe = '${me['id']}' == '${u.id}';
    // The main admin cannot be suspended; only the main admin can suspend another admin.
    final canSuspend = !u.isPrimaryAdmin && !isMe && (!admin || me.isPrimaryAdmin);
    // Admin passwords are reset by support; your own under My Account.
    final canSetPassword = !admin && !isMe;

    final avatar = Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: admin ? _K.purple50 : _K.indigo50,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: admin ? _K.purple200 : _K.indigo200),
      ),
      child: Text(
        u.username.isEmpty ? '?' : u.username.characters.first.toUpperCase(),
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: admin ? _K.purple600 : _K.indigo600),
      ),
    );

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          u.username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900),
        ),
        if (u.email.isNotEmpty)
          Text(
            u.email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, height: 1.3, color: _K.gray500),
          ),
      ],
    );

    final roleBadge = _Chip(text: _roleName(u), tone: admin ? _purple : _gray);

    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: u.isSuspended ? _K.red500 : _K.emerald500, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            u.isSuspended ? 'Access revoked' : 'Verified active',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: u.isSuspended ? _K.red500 : _K.emerald600,
            ),
          ),
        ),
      ],
    );

    final scope = _ScopePills(user: u, maxShown: table ? 3 : 6);

    final payrollTable = showPayroll
        ? Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              _SwitchLabel(
                label: 'Payroll',
                tooltip: 'Payroll access (salaries, payroll runs)',
                value: u.canManagePayroll,
                onChanged: onPayroll,
              ),
              if (u.canManagePayroll)
                _SwitchLabel(
                  label: 'Settings',
                  tooltip: 'Payroll settings (pay rules, rates)',
                  value: u.canManagePayrollSettings,
                  onChanged: onPayrollSettings,
                ),
            ],
          )
        : !me.payrollModule
            ? const SizedBox.shrink()
            : Text(
            admin ? 'Full access' : '—',
            style: TextStyle(fontSize: 11.5, color: admin ? _K.purple600 : _K.gray300),
          );

    final editButton = admin
        ? null
        : IconButton(
            tooltip: 'Edit branches',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: onEditBranches,
            icon: const Icon(Icons.edit_outlined, size: 16, color: _K.gray400),
          );

    final suspendButton = Tooltip(
      message: u.isSuspended ? 'Restore sign-in access' : 'Suspend sign-in access',
      child: TextButton.icon(
        style: TextButton.styleFrom(
          backgroundColor: u.isSuspended ? _K.emerald500.withValues(alpha: 0.1) : _K.red50,
          foregroundColor: u.isSuspended ? _K.emerald600 : _K.red600,
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
        onPressed: onToggleSuspend,
        icon: Icon(u.isSuspended ? Icons.lock_open : Icons.lock_outline, size: 13),
        label: Text(u.isSuspended ? 'Restore' : 'Suspend'),
      ),
    );

    final passwordButton = canSetPassword
        ? IconButton(
            tooltip: 'Set a new password for ${u.username}',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: onSetPassword,
            icon: const Icon(Icons.key_outlined, size: 16, color: _K.gray400),
          )
        : null;

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (editButton != null) ...[editButton, const SizedBox(width: 2)],
        if (passwordButton != null) ...[passwordButton, const SizedBox(width: 4)],
        if (canSuspend) suspendButton,
      ],
    );

    final bg = u.isSuspended ? _K.red50.withValues(alpha: 0.35) : Colors.white;

    if (table) {
      return Opacity(
        opacity: u.isSuspended ? 0.75 : 1,
        child: Container(
          color: bg,
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          child: _tableRow(
            account: Row(children: [avatar, const SizedBox(width: 10), Expanded(child: identity)]),
            role: Align(alignment: Alignment.centerLeft, child: roleBadge),
            status: status,
            scope: scope,
            payroll: payrollTable,
            actions: actions,
          ),
        ),
      );
    }

    // Phone: account + actions · status + scope · payroll switches.
    return Opacity(
      opacity: u.isSuspended ? 0.75 : 1,
      child: Container(
        color: bg,
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                avatar,
                const SizedBox(width: 10),
                Expanded(child: identity),
                const SizedBox(width: 6),
                roleBadge,
                const SizedBox(width: 2),
                actions,
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [status, scope],
              ),
            ),
            if (showPayroll) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 42),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _K.gray200),
                  ),
                  child: Column(
                    children: [
                      _AccessSwitch(
                        label: 'Payroll access (salaries, payroll runs)',
                        value: u.canManagePayroll,
                        onChanged: onPayroll,
                      ),
                      if (u.canManagePayroll) ...[
                        _divider,
                        _AccessSwitch(
                          label: 'Payroll settings (pay rules, rates)',
                          value: u.canManagePayrollSettings,
                          onChanged: onPayrollSettings,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Global scope, no branches, or the branch pills (extra ones in a tooltip).
class _ScopePills extends StatelessWidget {
  const _ScopePills({required this.user, required this.maxShown});

  final TenantUser user;
  final int maxShown;

  @override
  Widget build(BuildContext context) {
    final u = user;
    if (u.isCompanyAdmin) return const _Chip(text: 'Global Scope', tone: _purple, icon: Icons.public_rounded);
    if (u.branches.isEmpty) {
      return const _Chip(
        text: 'No Branches Assigned',
        tone: _Tone(_K.gray50, _K.gray200, _K.gray400),
        icon: Icons.place_outlined,
        italic: true,
      );
    }
    final shown = u.branches.take(maxShown).toList();
    final more = u.branches.length - shown.length;
    return Wrap(
      spacing: 4,
      runSpacing: 3,
      children: [
        for (final b in shown) _Chip(text: b.name, tone: _indigo, icon: Icons.place_outlined),
        if (more > 0)
          Tooltip(
            message: u.branches.skip(maxShown).map((b) => b.name).join('\n'),
            child: _Chip(text: '+$more', tone: _indigo),
          ),
      ],
    );
  }
}

/// Short label + small switch, with the full description in a tooltip.
class _SwitchLabel extends StatelessWidget {
  const _SwitchLabel({required this.label, required this.tooltip, required this.value, required this.onChanged});

  final String label;
  final String tooltip;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.gray600)),
          const SizedBox(width: 3),
          _MiniSwitch(value: value, onChanged: onChanged, label: tooltip),
        ],
      ),
    );
  }
}

class _AccessSwitch extends StatelessWidget {
  const _AccessSwitch({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.gray700)),
          ),
          _MiniSwitch(value: value, onChanged: onChanged, label: label),
        ],
      ),
    );
  }
}

/// A switch scaled down to 24 px high, with a screen-reader label.
class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: SizedBox(
        height: 24,
        child: FittedBox(
          fit: BoxFit.contain,
          child: Switch(value: value, onChanged: onChanged, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
        ),
      ),
    );
  }
}

// ── Edit branch access ──────────────────────────────────────────────────────

class _BranchAccessDialog extends StatefulWidget {
  const _BranchAccessDialog({required this.user, required this.branches});

  final TenantUser user;
  final List<BranchOption> branches;

  @override
  State<_BranchAccessDialog> createState() => _BranchAccessDialogState();
}

class _BranchAccessDialogState extends State<_BranchAccessDialog> {
  late final Set<int> _ids = {for (final b in widget.user.branches) b.id};
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await tenantUserService.assignBranches(widget.user.id, _ids.toList());
      if (mounted) Navigator.of(context).pop(_ids.toList());
    } catch (_) {
      if (mounted) showToast(context, 'Failed to update branches.', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.branches.isNotEmpty && widget.branches.every((b) => _ids.contains(b.id));

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _K.indigo50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _K.indigo200),
                    ),
                    child: const Icon(Icons.edit_outlined, size: 17, color: _K.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Edit Branch Access',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: _K.gray900),
                        ),
                        Text.rich(
                          TextSpan(
                            text: 'Reassign branches for ',
                            style: _T.subtitle,
                            children: [
                              TextSpan(
                                text: widget.user.username,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: _K.gray700),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20, color: _K.gray400),
                  ),
                ],
              ),
            ),
            _divider,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 2),
              child: Row(
                children: [
                  const Text('BRANCH SCOPE', style: _T.sectionLabel),
                  const SizedBox(width: 6),
                  Text(
                    '${_ids.length} of ${widget.branches.length}',
                    style: const TextStyle(fontSize: 11, color: _K.gray400, fontFeatures: _T.tabular),
                  ),
                  const Spacer(),
                  if (widget.branches.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: _K.indigo600,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      onPressed: () => setState(() {
                        if (all) {
                          _ids.clear();
                        } else {
                          _ids.addAll(widget.branches.map((b) => b.id));
                        }
                      }),
                      child: Text(all ? 'Select none' : 'Select all'),
                    ),
                ],
              ),
            ),
            Flexible(
              child: widget.branches.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Text('No branches configured.', style: TextStyle(fontSize: 12.5, color: _K.gray400)),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(4, 0, 8, 8),
                      children: [
                        for (final b in widget.branches)
                          CheckboxListTile(
                            value: _ids.contains(b.id),
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            activeColor: _K.indigo600,
                            controlAffinity: ListTileControlAffinity.leading,
                            secondary: const Icon(Icons.place_outlined, size: 15, color: _K.gray400),
                            title: Text(b.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            onChanged: _saving
                                ? null
                                : (v) => setState(() => v == true ? _ids.add(b.id) : _ids.remove(b.id)),
                          ),
                      ],
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: _K.gray600,
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _K.indigo600,
                      disabledBackgroundColor: _K.indigo200,
                      disabledForegroundColor: Colors.white,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check, size: 16),
                    label: Text(_saving ? 'Saving...' : 'Save Changes'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Provision a staff account ───────────────────────────────────────────────

class _ProvisionForm extends StatefulWidget {
  const _ProvisionForm({required this.branches});

  final List<BranchOption> branches;

  @override
  State<_ProvisionForm> createState() => _ProvisionFormState();
}

class _ProvisionFormState extends State<_ProvisionForm> {
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _admin = false;
  String _role = 'HR';
  final Set<int> _branchIds = {};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_username.text.trim().isEmpty || _email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Username, email and initial password are required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await tenantUserService.createUser(
        username: _username.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        role: _role,
        isCompanyAdmin: _admin,
        branches: _branchIds.toList(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      // Field errors as on the web: "USERNAME: already exists | PASSWORD: too short"
      String message = 'Creation failed. Please try again.';
      if (err is DioException && err.response?.data is Map) {
        final data = err.response!.data as Map;
        message = data.entries
            .map((e) => '${'${e.key}'.toUpperCase()}: ${e.value is List ? (e.value as List).join(', ') : e.value}')
            .join(' | ');
      }
      setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration({String? hint, Widget? suffix, IconData? icon}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13.5, color: _K.gray400),
      prefixIcon: icon == null ? null : Icon(icon, size: 16, color: _K.gray400),
      prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 20),
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 20),
      filled: true,
      fillColor: _K.gray50,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: border(_K.gray200),
      enabledBorder: border(_K.gray200),
      focusedBorder: border(_K.indigo500, 1.5),
    );
  }

  Widget _field(String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Text(label, style: _T.fieldLabel), const SizedBox(height: 5), child],
      );

  @override
  Widget build(BuildContext context) {
    final twoColumns = MediaQuery.sizeOf(context).width >= 480;

    final username = _field(
      'Username',
      TextField(
        controller: _username,
        autocorrect: false,
        enabled: !_saving,
        textInputAction: TextInputAction.next,
        style: const TextStyle(fontSize: 13.5),
        decoration: _decoration(hint: 'john.hr', icon: Icons.person_outline_rounded),
      ),
    );
    final email = _field(
      'Email address',
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        enabled: !_saving,
        textInputAction: TextInputAction.next,
        style: const TextStyle(fontSize: 13.5),
        decoration: _decoration(hint: 'hr@company.com', icon: Icons.mail_outline_rounded),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _K.indigo50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _K.indigo200),
                  ),
                  child: const Icon(Icons.verified_user_outlined, size: 18, color: _K.indigo600),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Provision Staff Access',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                      Text('Configure credentials, role, and branch scope.', style: _T.subtitle),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _K.gray400),
                ),
              ],
            ),
          ),
          _divider,

          // Form
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (twoColumns)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: username), const SizedBox(width: 10), Expanded(child: email)],
                    )
                  else ...[
                    username,
                    const SizedBox(height: 12),
                    email,
                  ],
                  const SizedBox(height: 12),
                  _field(
                    'Initial password',
                    TextField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      enabled: !_saving,
                      onSubmitted: (_) => _saving ? null : _submit(),
                      style: const TextStyle(fontSize: 13.5),
                      decoration: _decoration(
                        icon: Icons.key_outlined,
                        suffix: IconButton(
                          tooltip: _showPassword ? 'Hide password' : 'Show password',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _showPassword = !_showPassword),
                          icon: Icon(
                            _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            size: 17,
                            color: _K.gray400,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Admin toggle
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                    decoration: BoxDecoration(
                      color: _admin ? _K.purple50 : _K.gray50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _admin ? _K.purple200 : _K.gray200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 17, color: _admin ? _K.purple600 : _K.gray400),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Admin Privileges',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.gray900),
                              ),
                              Text('Grants global, company-wide access', style: _T.subtitle),
                            ],
                          ),
                        ),
                        Switch(
                          value: _admin,
                          activeTrackColor: _K.purple600,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          onChanged: _saving ? null : (v) => setState(() => _admin = v),
                        ),
                      ],
                    ),
                  ),

                  if (!_admin) ...[
                    const SizedBox(height: 12),
                    _field(
                      'Designated role',
                      DropdownButtonFormField<String>(
                        value: _role,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(10),
                        icon: const Icon(Icons.expand_more_rounded, size: 20, color: _K.gray500),
                        style: const TextStyle(fontSize: 13.5, color: _K.gray900),
                        decoration: _decoration(icon: Icons.work_outline_rounded),
                        items: [for (final (v, name) in _roles) DropdownMenuItem(value: v, child: Text(name))],
                        onChanged: _saving ? null : (v) => setState(() => _role = v ?? 'HR'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('Branch scope', style: _T.fieldLabel),
                        const SizedBox(width: 6),
                        if (widget.branches.isNotEmpty)
                          Text(
                            '${_branchIds.length} selected',
                            style: const TextStyle(fontSize: 11, color: _K.gray400, fontFeatures: _T.tabular),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (widget.branches.isEmpty)
                      const Text('No branches configured.', style: TextStyle(fontSize: 12.5, color: _K.gray400))
                    else
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: _K.gray50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _K.gray200),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < widget.branches.length; i++) ...[
                              if (i > 0) _divider,
                              CheckboxListTile(
                                value: _branchIds.contains(widget.branches[i].id),
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                activeColor: _K.indigo600,
                                controlAffinity: ListTileControlAffinity.leading,
                                title: Text(widget.branches[i].name, style: const TextStyle(fontSize: 13)),
                                onChanged: _saving
                                    ? null
                                    : (v) => setState(() => v == true
                                        ? _branchIds.add(widget.branches[i].id)
                                        : _branchIds.remove(widget.branches[i].id)),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _K.red50,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: _K.red200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 15, color: _K.red600),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.red600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _K.gray600,
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _K.indigo600,
                          disabledBackgroundColor: _K.indigo200,
                          disabledForegroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        onPressed: _saving ? null : _submit,
                        icon: _saving
                            ? const SizedBox(
                                width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.person_add_alt_1_outlined, size: 16),
                        label: Text(_saving ? 'Provisioning...' : 'Provision'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Loading skeleton ────────────────────────────────────────────────────────

class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bone(double h, {double? w, double r = _cardRadius}) => Container(
          width: w ?? double.infinity,
          height: h,
          decoration: BoxDecoration(color: _K.gray100, borderRadius: BorderRadius.circular(r)),
        );

    return Semantics(
      label: 'Loading staff accounts',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.all(c.maxWidth >= 640 ? 20 : 12),
                children: [
                  Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 160, r: 6)]),
                  const SizedBox(height: 14),
                  bone(380),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Small shared pieces ─────────────────────────────────────────────────────

/// White card with a hairline border.
class _Surface extends StatelessWidget {
  const _Surface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: _K.gray100),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: child,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.tone, this.icon, this.italic = false});

  final String text;
  final _Tone tone;
  final IconData? icon;
  final bool italic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tone.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: tone.fg), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                color: tone.fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Single-row empty state: icon, title, message and an optional action.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      decoration: BoxDecoration(
        color: _K.gray50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _K.gray200),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: _K.gray100, shape: BoxShape.circle),
            child: Icon(icon, size: 16, color: _K.gray400),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray700)),
                if (message != null)
                  Text(message!, style: const TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500)),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        decoration: BoxDecoration(
          color: _K.red50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _K.red200),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, size: 16, color: _K.red600),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.red600)),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: _K.red600,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.indigo600)),
        ),
      ),
    );
  }
}
