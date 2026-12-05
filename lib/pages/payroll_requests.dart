// Port of features/admin/payroll/PayrollRequestsPage.tsx (/admin/payroll/requests):
// leave salary paid before the leave, and salaries held back from a payroll.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class PayrollRequestsPage extends StatefulWidget {
  const PayrollRequestsPage({super.key});

  @override
  State<PayrollRequestsPage> createState() => _PayrollRequestsPageState();
}

class _PayrollRequestsPageState extends State<PayrollRequestsPage> {
  String _tab = 'leave';

  @override
  Widget build(BuildContext context) {
    Widget tab(String key, String label) {
      final selected = _tab == key;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: selected
            ? payButton(label, color: PayColors.gray900, onPressed: () {})
            : payButton(label, outlined: true, onPressed: () => setState(() => _tab = key)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
        children: [
          const PayPageHeader(
            icon: Icons.inbox_outlined,
            title: 'Payroll requests',
            subtitle: 'Leave salary paid before the leave, and salaries held back from a payroll.',
          ),
          const SizedBox(height: 16),
          const PayrollNav(current: '/admin/payroll/requests'),
          const SizedBox(height: 16),
          Row(children: [tab('leave', 'Leave salary'), tab('holds', 'Withheld salaries')]),
          const SizedBox(height: 16),
          if (_tab == 'leave') const _LeaveSalaryTab() else const _HoldsTab(),
        ],
      ),
    );
  }
}

// ── Leave salary ────────────────────────────────────────────────────────────

class _LeaveSalaryTab extends StatefulWidget {
  const _LeaveSalaryTab();

  @override
  State<_LeaveSalaryTab> createState() => _LeaveSalaryTabState();
}

class _LeaveSalaryTabState extends State<_LeaveSalaryTab> {
  List<LeaveSalaryRequest> _rows = const [];
  String _status = 'PENDING';
  bool _loading = true;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final rows = await payrollService.listLeaveSalary(_status);
      if (mounted && id == _loadId) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load requests'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  Future<void> _act(LeaveSalaryRequest r, String action) async {
    final note = await promptText(
      context,
      action == 'reject' ? 'Reason for rejecting (shown to the employee)' : 'Reason for cancelling',
      confirm: action == 'reject' ? 'Reject' : 'Cancel request',
    );
    if (note == null) return;
    try {
      await payrollService.leaveSalaryAction(r.id, action, note: note);
      if (!mounted) return;
      showToast(context, action == 'reject' ? 'Rejected' : 'Cancelled');
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    }
  }

  Future<void> _approve(LeaveSalaryRequest r) async {
    final done = await showPaySheet<bool>(
      context,
      title: 'Approve leave salary · ${r.employeeName}',
      builder: (context) => _ApproveBody(req: r),
    );
    if (done == true) _load();
  }

  Future<void> _new() async {
    final done = await showPaySheet<bool>(context, title: 'New leave salary request', builder: (context) => const _NewRequestBody());
    if (done == true) {
      setState(() => _status = 'PENDING');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: LabeledSelect<String>(
                      label: 'Show',
                      value: _status,
                      options: const [('PENDING', 'Pending'), ('APPROVED', 'Approved, to be paid'), ('PAID', 'Paid'), ('', 'All')],
                      onChanged: (v) {
                        setState(() => _status = v ?? '');
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  payButton('New request', icon: Icons.add, onPressed: _new),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Approved leave salary is paid in the chosen month (monthly or off-cycle payroll) and taken back by the '
                'monthly payroll of the leave days, so the employee is never paid twice.',
                style: TextStyle(fontSize: 12, color: PayColors.gray500),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PayColors.gray100),
        if (_loading && _rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
        DividedList(empty: _loading ? 'Loading...' : 'No requests.', children: [for (final r in _rows) _row(r)]),
      ],
    );
  }

  Widget _row(LeaveSalaryRequest r) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                    Text(r.employeeName,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    Text('#${r.employeeCode}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                  ],
                ),
              ),
              statusBadge(r.status),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              text: '${fmtDay(r.leaveFrom)} – ${fmtDay(r.leaveTo)}',
              style: const TextStyle(fontSize: 13, color: PayColors.gray700),
              children: [TextSpan(text: ' (${r.days} days)', style: const TextStyle(color: PayColors.gray500))],
            ),
          ),
          if (r.leaveBalance != null)
            Text('Leave balance ${fmtDays(r.leaveBalance)} days', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
          if (r.note.isNotEmpty) Text('"${r.note}"', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
          const SizedBox(height: 4),
          Text(
            [
              r.amount.isNotEmpty ? fmtMoney(r.amount) : 'Amount set on approval',
              if (r.payYear != null && r.payMonth != null && r.status == 'APPROVED') 'in ${monthLabel(r.payYear!, r.payMonth!)}',
            ].join(' · '),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
          ),
          if (r.decisionNote.isNotEmpty) Text(r.decisionNote, style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
          if (r.paidRunId != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: PayColors.indigo600),
                onPressed: () => context.go('/admin/payroll/runs/${r.paidRunId}'),
                child: const Text('View payroll', style: TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
              ),
            ),
          if (r.status == 'PENDING') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                payButton('Approve', color: PayColors.emerald600, onPressed: () => _approve(r)),
                const SizedBox(width: 8),
                payButton('Reject', outlined: true, onPressed: () => _act(r, 'reject')),
              ],
            ),
          ],
          if (r.status == 'APPROVED') ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: payButton('Cancel', outlined: true, foreground: PayColors.red600, onPressed: () => _act(r, 'cancel')),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApproveBody extends StatefulWidget {
  const _ApproveBody({required this.req});

  final LeaveSalaryRequest req;

  @override
  State<_ApproveBody> createState() => _ApproveBodyState();
}

class _ApproveBodyState extends State<_ApproveBody> {
  final String _current = monthKey(DateTime.now());
  late String _month = _current;
  bool _saving = false;

  Future<void> _save() async {
    final parts = _month.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    setState(() => _saving = true);
    try {
      final r = await payrollService.leaveSalaryAction(widget.req.id, 'approve', payYear: y, payMonth: m);
      if (!mounted) return;
      showToast(context, 'Approved: ${fmtMoney(r.amount)} in ${monthLabel(y, m)}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not approve'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.req;
    final latest = r.leaveFrom.length >= 7 ? r.leaveFrom.substring(0, 7) : '';
    final tooLate = latest.isNotEmpty && _month.compareTo(latest) > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${fmtDay(r.leaveFrom)} – ${fmtDay(r.leaveTo)} (${r.days} days). The amount is the salary of those days.',
                  style: const TextStyle(fontSize: 13, color: PayColors.gray700)),
              const SizedBox(height: 12),
              MonthField(
                label: 'Pay it with the payroll of',
                value: _month,
                min: _current,
                clearable: false,
                onChanged: (v) => setState(() => _month = v),
              ),
              if (tooLate)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Choose a month up to the month the leave starts.',
                      style: TextStyle(fontSize: 12, color: PayColors.amber700)),
                ),
              const SizedBox(height: 8),
              const Text(
                'To pay before the monthly payroll, create an off-cycle payment for that month: approved leave salary is added to it.',
                style: TextStyle(fontSize: 12, color: PayColors.gray500),
              ),
            ],
          ),
        ),
        SheetActions(label: 'Approve', color: PayColors.emerald600, busy: _saving, onPressed: tooLate ? null : _save),
      ],
    );
  }
}

class _NewRequestBody extends StatefulWidget {
  const _NewRequestBody();

  @override
  State<_NewRequestBody> createState() => _NewRequestBodyState();
}

class _NewRequestBodyState extends State<_NewRequestBody> {
  Employee? _emp;
  String _from = '';
  String _to = '';
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final emp = _emp;
    if (emp == null || _from.isEmpty || _to.isEmpty) {
      showToast(context, 'Choose the employee and the leave dates', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await payrollService.createLeaveSalary(employeeId: emp.id, leaveFrom: _from, leaveTo: _to, note: _note.text.trim());
      if (!mounted) return;
      showToast(context, 'Request added');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not add the request'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            children: [
              FieldLabel(
                label: 'Employee',
                child: EmployeePicker(value: _emp, onChanged: (e) => setState(() => _emp = e)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DateField(
                      label: 'First day of leave',
                      value: _from,
                      onChanged: (v) => setState(() {
                        _from = v;
                        if (_to.isNotEmpty && v.isNotEmpty && _to.compareTo(v) < 0) _to = '';
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DateField(
                      label: 'Last day of leave',
                      value: _to,
                      min: _from.isEmpty ? null : _from,
                      onChanged: (v) => setState(() => _to = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255),
            ],
          ),
        ),
        SheetActions(label: 'Add request', busy: _saving, onPressed: _save),
      ],
    );
  }
}

// ── Withheld salaries ───────────────────────────────────────────────────────

class _HoldsTab extends StatefulWidget {
  const _HoldsTab();

  @override
  State<_HoldsTab> createState() => _HoldsTabState();
}

class _HoldsTabState extends State<_HoldsTab> {
  List<SalaryHold> _rows = const [];
  String _status = 'HELD';
  bool _loading = true;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final rows = await payrollService.listHolds(_status);
      if (mounted && id == _loadId) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  Future<void> _act(SalaryHold h, String action) async {
    try {
      await payrollService.holdAction(h.id, action);
      if (!mounted) return;
      showToast(context, action == 'release' ? 'Will be paid in the next payroll or off-cycle payment' : 'Kept on hold');
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledSelect<String>(
                label: 'Show',
                value: _status,
                options: const [('HELD', 'Held'), ('RELEASE_PENDING', 'To be released'), ('RELEASED', 'Released'), ('', 'All')],
                onChanged: (v) {
                  setState(() => _status = v ?? '');
                  _load();
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'Withhold a salary from its payslip in a payroll run. Released salaries are paid in the next payroll or '
                'off-cycle payment of that employee.',
                style: TextStyle(fontSize: 12, color: PayColors.gray500),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PayColors.gray100),
        if (_loading && _rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
        DividedList(empty: _loading ? 'Loading...' : 'Nothing here.', children: [for (final h in _rows) _row(h)]),
      ],
    );
  }

  Widget _row(SalaryHold h) {
    final canRelease = h.status == 'HELD' && (h.runStatus == 'APPROVED' || h.runStatus == 'PAID');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                    Text(h.employeeName,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    Text('#${h.employeeCode}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                  ],
                ),
              ),
              statusBadge(h.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(h.reason, style: const TextStyle(fontSize: 13, color: PayColors.gray700)),
          const SizedBox(height: 2),
          Text(h.amount.isNotEmpty ? fmtMoney(h.amount) : 'Amount set on approval',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: h.amount.isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                  color: h.amount.isNotEmpty ? PayColors.gray900 : PayColors.gray500)),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: PayColors.indigo600),
                onPressed: () => context.go('/admin/payroll/runs/${h.runId}'),
                child: Text('Held from ${h.runLabel}',
                    style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
              ),
              if (h.releaseRunId != null)
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: PayColors.indigo600),
                  onPressed: () => context.go('/admin/payroll/runs/${h.releaseRunId}'),
                  child: const Text('Paid in', style: TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
                ),
            ],
          ),
          if (canRelease)
            Align(
              alignment: Alignment.centerLeft,
              child: payButton('Release', color: PayColors.emerald600, onPressed: () => _act(h, 'release')),
            ),
          if (h.status == 'RELEASE_PENDING')
            Align(
              alignment: Alignment.centerLeft,
              child: payButton('Keep on hold', outlined: true, onPressed: () => _act(h, 'keep')),
            ),
        ],
      ),
    );
  }
}
