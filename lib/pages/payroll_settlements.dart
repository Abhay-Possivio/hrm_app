// Ports of features/admin/payroll/SettlementsPage.tsx (/admin/payroll/settlements)
// and SettlementPage.tsx (/admin/payroll/settlements/:id): final settlements
// for employees who are leaving. Last salary, leave encashment, gratuity and
// loans, then approve and pay.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

Widget _statusBadge(String status) => statusBadge(status, label: status.toLowerCase());

// ── List ────────────────────────────────────────────────────────────────────

class PayrollSettlementsPage extends StatefulWidget {
  const PayrollSettlementsPage({super.key});

  @override
  State<PayrollSettlementsPage> createState() => _PayrollSettlementsPageState();
}

class _PayrollSettlementsPageState extends State<PayrollSettlementsPage> {
  List<Settlement> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await payrollService.listSettlements();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load settlements'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _new() async {
    final id = await showPaySheet<int>(context, title: 'New final settlement', builder: (context) => const _NewSettlementBody());
    if (id != null && mounted) context.go('/admin/payroll/settlements/$id');
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
          children: [
            PayPageHeader(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Final settlements',
              subtitle: 'Last salary, leave encashment, gratuity and loans for employees who are leaving.',
              action: payButton('New final settlement', icon: Icons.add, onPressed: _new),
            ),
            const SizedBox(height: 16),
            const PayrollNav(current: '/admin/payroll/settlements'),
            const SizedBox(height: 16),
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                DividedList(
                  empty: _loading ? 'Loading...' : 'No settlements yet.',
                  children: [
                    for (final s in _items)
                      InkWell(
                        onTap: () => context.go('/admin/payroll/settlements/${s.id}'),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.employeeName,
                                        style: const TextStyle(
                                            fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                                    Text('#${s.employeeCode} · ${s.departmentName}',
                                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                                    const SizedBox(height: 4),
                                    Text('Last day ${fmtDay(s.lastWorkingDay)} · ${settlementReasonLabel(s.reason)}',
                                        style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(fmtMoney(s.net, s.currency),
                                      style: const TextStyle(
                                          fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                                  const SizedBox(height: 4),
                                  _statusBadge(s.status),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NewSettlementBody extends StatefulWidget {
  const _NewSettlementBody();

  @override
  State<_NewSettlementBody> createState() => _NewSettlementBodyState();
}

class _NewSettlementBodyState extends State<_NewSettlementBody> {
  Employee? _employee;
  String _lwd = dateKey(DateTime.now());
  String _reason = 'RESIGNATION';
  final _leave = TextEditingController(text: '0');
  bool _saving = false;

  @override
  void dispose() {
    _leave.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final emp = _employee;
    if (emp == null) {
      showToast(context, 'Choose the employee', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final s = await payrollService.createSettlement(
        employeeId: emp.id,
        lastWorkingDay: _lwd,
        reason: _reason,
        leaveDays: _leave.text.trim().isEmpty ? '0' : _leave.text.trim(),
      );
      if (mounted) Navigator.pop(context, s.id);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not create the settlement'), error: true);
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
                child: EmployeePicker(value: _employee, onChanged: (e) => setState(() => _employee = e)),
              ),
              const SizedBox(height: 12),
              DateField(label: 'Last working day', value: _lwd, clearable: false, onChanged: (v) => setState(() => _lwd = v)),
              const SizedBox(height: 12),
              LabeledSelect<String>(
                label: 'Reason',
                value: _reason,
                options: settlementReasons,
                onChanged: (v) => setState(() => _reason = v ?? _reason),
              ),
              const SizedBox(height: 12),
              LabeledTextField(
                label: 'Unused leave days',
                controller: _leave,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 8),
              const Text(
                "The last month's salary, gratuity and outstanding loans are added for you. You can add other items on the next screen.",
                style: TextStyle(fontSize: 12, color: PayColors.gray500),
              ),
            ],
          ),
        ),
        SheetActions(label: 'Calculate settlement', busy: _saving, onPressed: _create),
      ],
    );
  }
}

// ── One settlement ──────────────────────────────────────────────────────────

class PayrollSettlementPage extends StatefulWidget {
  const PayrollSettlementPage({super.key, required this.settlementId});

  final int settlementId;

  @override
  State<PayrollSettlementPage> createState() => _PayrollSettlementPageState();
}

class _PayrollSettlementPageState extends State<PayrollSettlementPage> {
  Settlement? _st;
  String? _error;
  String? _busy;

  // Details form
  String _lwd = '';
  String _reason = 'RESIGNATION';
  final _leaveDays = TextEditingController();
  bool _includeSalary = false;

  // New other item
  final _extraName = TextEditingController();
  final _extraAmount = TextEditingController();
  String _extraKind = 'DEDUCTION';

  int get _id => widget.settlementId;

  @override
  void initState() {
    super.initState();
    payrollService.getSettlement(_id).then((s) {
      if (mounted) setState(() => _apply(s));
    }).catchError((Object e) {
      if (!mounted) return;
      final message = apiError(e, 'Could not load');
      setState(() => _error = message);
      showToast(context, message, error: true);
    });
  }

  @override
  void dispose() {
    for (final c in [_leaveDays, _extraName, _extraAmount]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(Settlement s) {
    _st = s;
    _lwd = s.lastWorkingDay;
    _reason = s.reason.isEmpty ? 'RESIGNATION' : s.reason;
    _leaveDays.text = s.leaveDays;
    _includeSalary = s.includeSalary;
  }

  Map<String, dynamic> get _form => {
        'last_working_day': _lwd,
        'reason': _reason,
        'leave_days': _leaveDays.text.trim().isEmpty ? null : _leaveDays.text.trim(),
        'include_salary': _includeSalary,
        'note': _st?.note ?? '',
      };

  Future<void> _save(Map<String, dynamic> body, [String ok = 'Recalculated']) async {
    setState(() => _busy = 'save');
    try {
      final s = await payrollService.updateSettlement(_id, body);
      if (!mounted) return;
      setState(() => _apply(s));
      showToast(context, ok);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _act(String action) async {
    bool? deactivate;
    if (action == 'approve') {
      if (!await confirmDialog(context, "Approve this settlement? It locks, and the employee's last working day is saved.",
          confirm: 'Approve')) {
        return;
      }
      if (!mounted) return;
      final answer = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mark the employee as inactive now?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep active')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PayColors.indigo600),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Make inactive'),
            ),
          ],
        ),
      );
      if (answer == null) return;
      deactivate = answer;
    } else if (action == 'mark_paid' &&
        !await confirmDialog(context, 'Mark as paid? Outstanding loans are closed as repaid.', confirm: 'Mark as paid')) {
      return;
    }
    setState(() => _busy = action);
    try {
      final s = await payrollService.settlementAction(_id, action, deactivate: deactivate);
      if (mounted) setState(() => _apply(s));
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Delete this draft settlement?', confirm: 'Delete', danger: true)) return;
    try {
      await payrollService.deleteSettlement(_id);
      if (mounted) context.go('/admin/payroll/settlements');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  List<Map<String, String>> _extraJson(List<({String name, String kind, String amount})> lines) =>
      [for (final l in lines) {'name': l.name, 'kind': l.kind, 'amount': l.amount}];

  @override
  Widget build(BuildContext context) {
    final st = _st;
    if (st == null) {
      return Center(
        child: Text(_error ?? 'Loading settlement...', style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
      );
    }
    final draft = st.status == 'DRAFT';
    final busy = _busy != null;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
        children: [
          PayPageHeader(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Final settlement · ${st.employeeName}',
            subtitle: '#${st.employeeCode} · joined ${st.dateOfJoining.isEmpty ? 'date not set' : fmtDay(st.dateOfJoining)}',
            onBack: () => context.go('/admin/payroll/settlements'),
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: _statusBadge(st.status)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              payButton('Statement PDF', icon: Icons.description_outlined, outlined: true, onPressed: () async {
                try {
                  await payrollService.downloadSettlement(_id);
                } catch (e) {
                  if (context.mounted) showToast(context, apiError(e, 'Download failed'), error: true);
                }
              }),
              if (draft)
                Tooltip(
                  message: st.approveBlocked ? 'You prepared this settlement; another payroll user must approve it' : 'Approve',
                  child: payButton('Approve',
                      icon: Icons.check_circle_outline,
                      busy: _busy == 'approve',
                      onPressed: busy || st.approveBlocked ? null : () => _act('approve')),
                ),
              if (st.status == 'APPROVED') ...[
                payButton('Reopen', icon: Icons.undo, outlined: true, onPressed: busy ? null : () => _act('reopen')),
                payButton('Mark as paid',
                    icon: Icons.payments_outlined,
                    color: PayColors.emerald600,
                    busy: _busy == 'mark_paid',
                    onPressed: busy ? null : () => _act('mark_paid')),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _details(st, draft),
          const SizedBox(height: 16),
          _statement(st, draft),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _details(Settlement st, bool draft) {
    final balance = st.leaveBalance;
    final extras = st.extraLines;
    return PayCard(
      children: [
        const Text('Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        const SizedBox(height: 12),
        IgnorePointer(
          ignoring: !draft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DateField(label: 'Last working day', value: _lwd, clearable: false, onChanged: (v) => setState(() => _lwd = v)),
              const SizedBox(height: 12),
              LabeledSelect<String>(
                label: 'Reason',
                value: _reason,
                options: settlementReasons,
                onChanged: (v) => setState(() => _reason = v ?? _reason),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FieldLabel(
          label: 'Unused leave days to pay',
          help: 'Leave blank to pay the leave balance'
              '${balance != null ? ' (${fmtDays(balance.balance)} days on the last working day)' : ''}.',
          child: TextField(
            controller: _leaveDays,
            enabled: draft,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 14),
            decoration: fieldDecoration(
              hint: balance != null ? 'Leave balance: ${fmtDays(balance.balance)} days' : 'No joining date',
            ),
          ),
        ),
        CheckboxListTile(
          value: _includeSalary,
          onChanged: draft ? (v) => setState(() => _includeSalary = v ?? false) : null,
          activeColor: PayColors.indigo600,
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text("Pay the last month's working days in this settlement",
              style: TextStyle(fontSize: 13.5, color: PayColors.gray700)),
        ),
        if (draft)
          payButton(_busy == 'save' ? 'Calculating...' : 'Recalculate',
              color: PayColors.gray900, busy: _busy == 'save', onPressed: () => _save(_form)),
        const Divider(height: 28, color: PayColors.gray100),
        const Text('Other items', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        const SizedBox(height: 6),
        for (final (i, x) in extras.indexed)
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: x.name,
                    style: const TextStyle(fontSize: 14, color: PayColors.gray800),
                    children: [
                      TextSpan(
                        text: '  ${x.kind == 'EARNING' ? 'EARNING' : 'DEDUCTION'}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.gray400),
                      ),
                    ],
                  ),
                ),
              ),
              Text(fmtMoney(x.amount), style: const TextStyle(fontSize: 14, color: PayColors.gray900)),
              if (draft)
                IconButton(
                  tooltip: 'Remove ${x.name}',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _save({
                    'extra_lines': _extraJson([for (final (j, y) in extras.indexed) if (j != i) y]),
                  }, 'Removed'),
                  icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                ),
            ],
          ),
        if (extras.isEmpty && !draft) const Text('None.', style: TextStyle(fontSize: 13, color: PayColors.gray400)),
        if (draft) ...[
          const SizedBox(height: 8),
          LabeledTextField(
            label: 'Item name',
            controller: _extraName,
            hint: 'e.g. Notice pay, Air ticket, Damages',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledSelect<String>(
                  label: 'Type',
                  value: _extraKind,
                  options: const [('EARNING', 'Earning'), ('DEDUCTION', 'Deduction')],
                  onChanged: (v) => setState(() => _extraKind = v ?? _extraKind),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LabeledTextField(
                  label: 'Amount',
                  controller: _extraAmount,
                  hint: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: payButton(
              'Add item',
              icon: Icons.add,
              onPressed: _extraName.text.trim().isEmpty || !(amountOf(_extraAmount.text) > 0)
                  ? null
                  : () async {
                      await _save({
                        'extra_lines': [
                          ..._extraJson(extras),
                          {'name': _extraName.text.trim(), 'kind': _extraKind, 'amount': _extraAmount.text.trim()},
                        ],
                      }, 'Item added');
                      if (!mounted) return;
                      setState(() {
                        _extraName.clear();
                        _extraAmount.clear();
                        _extraKind = 'DEDUCTION';
                      });
                    },
            ),
          ),
        ],
      ],
    );
  }

  Widget _statement(Settlement st, bool draft) {
    final sv = st.service;
    final warnings = [for (final w in (sv?['warnings'] is List ? sv!['warnings'] as List : const [])) '$w'];
    final share = sv == null ? 1.0 : amountOf(sv['share'] ?? 1);
    final lines = st.lines;
    return PayCard(
      children: [
        const Text('Statement', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        const SizedBox(height: 12),
        if (warnings.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PayColors.amber50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PayColors.amber200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final w in warnings)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 16, color: PayColors.amber900),
                      const SizedBox(width: 6),
                      Expanded(child: Text(w, style: const TextStyle(fontSize: 13, color: PayColors.amber900))),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (sv != null) ...[
          Row(
            children: [
              for (final (i, (label, value)) in [
                ('Service', '${fmtDays(amountOf(sv['years']))} yrs'),
                ('Gratuity base', fmtMoney(sv['base'])),
                ('Gratuity days', fmtDays(amountOf(sv['days']))),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: PayColors.gray50, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Text(label.toUpperCase(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.gray400)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(value,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
        ],
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
          child: DividedList(
            empty: 'Nothing to pay.',
            children: [
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.name, style: const TextStyle(fontSize: 14, color: PayColors.gray800))),
                      Text(
                        '${l.kind == 'DEDUCTION' ? '−' : ''}${fmtMoney(l.amount)}',
                        style: TextStyle(fontSize: 14, color: l.kind == 'DEDUCTION' ? PayColors.red600 : PayColors.gray900),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: PayColors.indigo50, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const Expanded(
                child: Text('Net payable', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: PayColors.indigo900)),
              ),
              Text(fmtMoney(st.net, st.currency),
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: PayColors.indigo700)),
            ],
          ),
        ),
        if (sv != null && share < 1) ...[
          const SizedBox(height: 6),
          Text('Gratuity reduced to ${(share * 100).round()}% because the employee resigned.',
              style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
        ],
        if (draft)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: PayColors.red600, padding: EdgeInsets.zero),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Delete draft', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ),
        if (draft && st.approveBlocked)
          const Text('You prepared this settlement, so another payroll user must approve it.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.amber700)),
        if (!draft) ...[
          const SizedBox(height: 8),
          Text(
            '${st.status == 'PAID' ? 'Paid on ${fmtDay(st.paidAt)}.' : 'Approved by ${st.approvedBy}. Pay it, then mark as paid.'} '
            'UAE law requires payment within 14 days of the last working day.',
            style: const TextStyle(fontSize: 12, color: PayColors.gray500),
          ),
        ],
      ],
    );
  }
}
