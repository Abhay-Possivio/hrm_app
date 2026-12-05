// Port of features/admin/payroll/PayrollRunsPage.tsx and PayrollDashboard.tsx
// (/admin/payroll): payroll home. Cost of the last months, what needs
// attention, and one card per payroll run with its status and totals.
// "New payroll run" creates a monthly run or an off-cycle payment.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class PayrollRunsPage extends StatefulWidget {
  const PayrollRunsPage({super.key});

  @override
  State<PayrollRunsPage> createState() => _PayrollRunsPageState();
}

class _PayrollRunsPageState extends State<PayrollRunsPage> {
  List<PayrollRun> _runs = const [];
  PayrollDashboardData? _dash;
  List<Branch> _branches = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    branchService.fetchBranches().then((b) {
      if (mounted) setState(() => _branches = b);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    payrollService.dashboard().then((d) {
      if (mounted) setState(() => _dash = d);
    }).catchError((_) {});
    try {
      final runs = await payrollService.listRuns();
      if (mounted) setState(() => _runs = runs);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load payroll runs'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newRun() async {
    final user = Provider.of<AuthStore>(context, listen: false).user ?? const <String, dynamic>{};
    final isAdmin = user['is_company_admin'] == true || user['role'] == 'COMPANY_ADMIN';
    final run = await showPaySheet<PayrollRun>(
      context,
      title: 'New payroll run',
      builder: (context) => _NewRunBody(isAdmin: isAdmin, branches: _branches),
    );
    if (run != null && mounted) context.go('/admin/payroll/runs/${run.id}');
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pad = pagePadding(constraints.maxWidth);
          final wide = constraints.maxWidth >= 900;
          final inner = constraints.maxWidth - pad * 2;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              PayPageHeader(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Payroll',
                subtitle: 'Run payroll each month: calculate, review, approve, pay and publish payslips.',
                action: payButton('New payroll run', icon: Icons.add, onPressed: _newRun),
              ),
              const SizedBox(height: 16),
              const PayrollNav(current: '/admin/payroll'),
              const SizedBox(height: 16),
              if (_dash != null) ...[
                _CostCard(d: _dash!),
                const SizedBox(height: 12),
                _AttentionCard(d: _dash!),
                const SizedBox(height: 16),
              ],
              if (_loading && _runs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('Loading payroll runs...',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: PayColors.gray400)),
                )
              else if (_runs.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: PayColors.gray200, width: 2),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.account_balance_wallet_outlined, size: 40, color: PayColors.gray300),
                      SizedBox(height: 10),
                      Text('No payroll runs yet',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                      SizedBox(height: 4),
                      Text('Set salaries under Payroll › Salaries, then create your first run.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: PayColors.gray500)),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    for (final r in _runs)
                      SizedBox(
                        width: wide ? (inner - 16) / 2 : inner,
                        child: _RunCard(run: r, onTap: () => context.go('/admin/payroll/runs/${r.id}')),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard({required this.run, required this.onTap});

  final PayrollRun run;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = run;
    Widget total(String label, String value, {Color color = PayColors.gray900, bool bold = false}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label.toUpperCase(),
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: PayColors.gray400)),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color)),
            ],
          ),
        );
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PayColors.gray100),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(monthLabel(r.year, r.month),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                        if (r.offCycle) ...[
                          const SizedBox(height: 4),
                          PayBadge('Off-cycle · ${r.name}', PayColors.violet100, PayColors.violet700),
                        ],
                        const SizedBox(height: 4),
                        Text('${r.branchName} · ${r.employeeCount} employees',
                            style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: PayColors.gray300),
                ],
              ),
              const SizedBox(height: 14),
              RunStepper(status: r.status, compact: true),
              const SizedBox(height: 14),
              Row(
                children: [
                  total('Gross', fmtMoney(r.totalGross)),
                  total('Net pay', fmtMoney(r.totalNet, r.currency), color: PayColors.indigo700, bold: true),
                  total('Employer cost', fmtMoney(r.totalEmployerCost)),
                ],
              ),
              if (r.warningCount > 0 && r.status != 'PAID') ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 14, color: PayColors.amber700),
                    const SizedBox(width: 4),
                    Text('${r.warningCount} payslip${r.warningCount == 1 ? '' : 's'} to check',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.amber700)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Employer cost of the last approved payrolls, as bars.
class _CostCard extends StatelessWidget {
  const _CostCard({required this.d});

  final PayrollDashboardData d;

  @override
  Widget build(BuildContext context) {
    final maxCost = math.max(1.0, d.months.fold<double>(0, (m, x) => math.max(m, amountOf(x.employer))));
    return PayCard(
      children: [
        Row(
          children: [
            const Icon(Icons.trending_up, size: 16, color: PayColors.indigo500),
            const SizedBox(width: 6),
            const Expanded(
              child: Text('Payroll cost',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PayColors.gray900)),
            ),
            Flexible(
              child: Text.rich(
                TextSpan(
                  text: '${d.ytdYear} so far: ',
                  style: const TextStyle(fontSize: 12, color: PayColors.gray500),
                  children: [
                    TextSpan(
                      text: fmtMoney(d.ytdGross, d.currency),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: PayColors.gray900),
                    ),
                    const TextSpan(text: ' gross'),
                  ],
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (d.months.isEmpty)
          const Text('Approved payrolls will show here.', style: TextStyle(fontSize: 14, color: PayColors.gray400))
        else
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final m in d.months)
                  Expanded(
                    child: Tooltip(
                      message: '${monthLabel(m.year, m.month)}: net ${fmtMoney(m.net, d.currency)}, '
                          'employer cost ${fmtMoney(m.employer, d.currency)}',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: LayoutBuilder(builder: (context, c) {
                          final barMax = c.maxHeight - 34;
                          final h = math.max(4.0, amountOf(m.employer) / maxCost * barMax);
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text('${(amountOf(m.employer) / 1000).round()}k',
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: PayColors.gray600)),
                              const SizedBox(height: 3),
                              Container(
                                height: h,
                                constraints: const BoxConstraints(maxWidth: 56),
                                decoration: const BoxDecoration(
                                  color: PayColors.indigo500,
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(monthLabel(m.year, m.month).substring(0, 3),
                                  style: const TextStyle(fontSize: 10, color: PayColors.gray500)),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        const Text('Employer cost of approved payrolls (salaries, employer social insurance and benefits).',
            style: TextStyle(fontSize: 11, color: PayColors.gray500)),
      ],
    );
  }
}

class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.d});

  final PayrollDashboardData d;

  @override
  Widget build(BuildContext context) {
    final todo = [
      (d.pending['revisions'] ?? 0, 'salary changes to approve', '/admin/payroll/revisions'),
      (d.pending['leave_salary'] ?? 0, 'leave salary requests', '/admin/payroll/requests'),
      (d.pending['holds'] ?? 0, 'withheld salaries', '/admin/payroll/requests'),
      (d.noSalary, 'employees without a salary', '/admin/payroll/salaries'),
      (d.bankProblems, 'missing or wrong bank details', '/admin/payroll/salaries'),
      (d.pending['documents'] ?? 0, 'documents expired or expiring in 30 days', '/admin/documents'),
    ].where((t) => t.$1 > 0).toList();
    return PayCard(
      children: [
        const Row(
          children: [
            Icon(Icons.inbox_outlined, size: 16, color: PayColors.indigo500),
            SizedBox(width: 6),
            Text('Needs attention', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PayColors.gray900)),
          ],
        ),
        const SizedBox(height: 6),
        Text('${d.employees} active employees', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
        const SizedBox(height: 8),
        if (todo.isEmpty)
          const Text('All clear.',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.emerald700))
        else
          for (final (n, label, path) in todo)
            InkWell(
              onTap: () => context.go(path),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 15, color: PayColors.amber600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: '$n ',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray800),
                          children: [
                            TextSpan(text: label, style: const TextStyle(fontWeight: FontWeight.w400)),
                          ],
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 18, color: PayColors.gray300),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

// ── New payroll run ─────────────────────────────────────────────────────────

class _NewRunBody extends StatefulWidget {
  const _NewRunBody({required this.isAdmin, required this.branches});

  final bool isAdmin;
  final List<Branch> branches;

  @override
  State<_NewRunBody> createState() => _NewRunBodyState();
}

class _NewRunBodyState extends State<_NewRunBody> {
  bool _offCycle = false;
  final _name = TextEditingController();
  late String _month;
  int? _branchId;
  final List<Employee> _picked = [];
  bool _includePending = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = monthKey(DateTime(now.year, now.month - 1));
    _branchId = widget.isAdmin || widget.branches.isEmpty ? null : widget.branches.first.id;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final parts = _month.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    setState(() => _creating = true);
    try {
      final run = await payrollService.createRun(
        year: y,
        month: m,
        branchId: _branchId,
        offCycle: _offCycle,
        name: _name.text.trim(),
        employeeIds: [for (final e in _picked) e.id],
        includePending: _includePending,
      );
      if (!mounted) return;
      showToast(context, _offCycle ? 'Off-cycle payment created' : 'Payroll for ${monthLabel(y, m)} calculated');
      Navigator.pop(context, run);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not create the payroll run'), error: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = (widget.isAdmin || _branchId != null) && (!_offCycle || _picked.isNotEmpty || _includePending);
    Widget typeCard(bool value, String title, String text) {
      final selected = _offCycle == value;
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? PayColors.indigo500 : PayColors.gray200, width: selected ? 1.5 : 1),
      );
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? PayColors.indigo50 : Colors.white,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: () => setState(() => _offCycle = value),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    const SizedBox(height: 2),
                    Text(text, style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    typeCard(false, 'Monthly payroll', "Everyone's salary for the month"),
                    const SizedBox(width: 8),
                    typeCard(true, 'Off-cycle payment', 'Bonus, released salary or leave salary outside the monthly run'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_offCycle) ...[
                LabeledTextField(
                  label: 'Name',
                  controller: _name,
                  maxLength: 80,
                  hint: 'e.g. Eid bonus, Released salaries',
                ),
                const SizedBox(height: 12),
              ],
              MonthField(label: 'Month', value: _month, clearable: false, onChanged: (v) => setState(() => _month = v)),
              const SizedBox(height: 12),
              LabeledSelect<int?>(
                label: 'Employees',
                value: _branchId,
                hint: widget.isAdmin ? 'All branches' : 'Choose a branch',
                options: [
                  if (widget.isAdmin) (null, 'All branches'),
                  for (final b in widget.branches) (b.id, b.name),
                ],
                onChanged: (v) => setState(() => _branchId = v),
              ),
              const SizedBox(height: 12),
              if (_offCycle) ...[
                const Text('People to pay',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray600)),
                const SizedBox(height: 4),
                EmployeePicker(
                  value: null,
                  keepSearching: true,
                  onChanged: (e) {
                    if (e != null && !_picked.any((x) => x.id == e.id)) setState(() => _picked.add(e));
                  },
                ),
                if (_picked.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in _picked)
                        InputChip(
                          label: Text(e.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          backgroundColor: PayColors.indigo50,
                          side: BorderSide.none,
                          deleteButtonTooltipMessage: 'Remove ${e.name}',
                          onDeleted: () => setState(() => _picked.removeWhere((x) => x.id == e.id)),
                        ),
                    ],
                  ),
                ],
                CheckboxListTile(
                  value: _includePending,
                  onChanged: (v) => setState(() => _includePending = v ?? true),
                  activeColor: PayColors.indigo600,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Also add everyone with an approved leave salary or a salary waiting to be released',
                    style: TextStyle(fontSize: 13, color: PayColors.gray700),
                  ),
                ),
                const Text(
                  'No monthly salary, attendance or social insurance is calculated. Add bonuses or other amounts from each payslip.',
                  style: TextStyle(fontSize: 12, color: PayColors.gray500),
                ),
              ] else
                const Text(
                  'Everyone with a salary is calculated from attendance, approved overtime and leave. '
                  'You can review and adjust before approving.',
                  style: TextStyle(fontSize: 12, color: PayColors.gray500),
                ),
            ],
          ),
        ),
        SheetActions(
          label: _offCycle ? 'Create payment' : 'Calculate payroll',
          busy: _creating,
          onPressed: canCreate ? _create : null,
        ),
      ],
    );
  }
}
