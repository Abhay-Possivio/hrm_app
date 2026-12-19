// Port of features/admin/payroll/LoansPage.tsx (/admin/payroll/loans): loans
// (monthly instalments) and salary advances (one deduction). Payroll takes
// them automatically.
//
// Compact layout:
//   Header (one line): icon · Loans & advances · subtitle · New loan or advance
//   Payroll nav
//   Card: status tabs · wide = table (Employee · Type and amount · Repaid bar · Status · actions);
//         phones = three-line rows. New loan sheet unchanged in content, tighter spacing.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

class PayrollLoansPage extends StatefulWidget {
  const PayrollLoansPage({super.key});

  @override
  State<PayrollLoansPage> createState() => _PayrollLoansPageState();
}

class _PayrollLoansPageState extends State<PayrollLoansPage> {
  List<Loan> _loans = const [];
  String _status = 'ACTIVE';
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
      final loans = await payrollService.listLoans(_status);
      if (mounted && id == _loadId) setState(() => _loans = loans);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load loans'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  Future<void> _act(Loan loan, String action) async {
    var note = '';
    if (action == 'close') {
      final n = await promptText(
        context,
        'Close this ${switch (loan.kind) { 'LOAN' => 'loan', 'ASSET' => 'asset recovery', _ => 'advance' }} '
        'for ${loan.employeeName}? '
        'Remaining ${fmtMoney(loan.balance)} will no longer be deducted. Reason:',
        hint: 'Settled outside payroll',
        confirm: 'Close',
      );
      if (n == null) return;
      note = n.isEmpty ? 'Settled outside payroll' : n;
    }
    try {
      await payrollService.loanAction(loan.id, action, note);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not change the loan'), error: true);
    }
  }

  Future<void> _delete(Loan loan) async {
    if (!await confirmDialog(context, 'Delete this loan? Nothing has been deducted yet.', confirm: 'Delete', danger: true)) {
      return;
    }
    try {
      await payrollService.deleteLoan(loan.id);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  Future<void> _new() async {
    final saved = await showPaySheet<bool>(context, title: 'New loan or salary advance', builder: (context) => const _NewLoanBody());
    if (saved == true) {
      setState(() => _status = 'ACTIVE');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final wide = constraints.maxWidth >= 900;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              _Header(
                phone: phone,
                action: payButton(phone ? 'New' : 'New loan or advance', icon: Icons.add, onPressed: _new),
              ),
              const SizedBox(height: 10),
              const PayrollNav(current: '/admin/payroll/loans'),
              const SizedBox(height: 10),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      children: [
                        for (final (v, label) in const [('ACTIVE', 'Active'), ('PAUSED', 'Paused'), ('CLOSED', 'Closed'), ('', 'All')]) ...[
                          _Tab(
                            label: label,
                            count: _status == v && !_loading ? _loans.length : null,
                            selected: _status == v,
                            onTap: () {
                              if (_status == v) return;
                              setState(() => _status = v);
                              _load();
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    _divider,
                  if (wide && _loans.isNotEmpty) ...[
                    Container(
                      color: PayColors.gray50,
                      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                      child: const Row(
                        children: [
                          Expanded(flex: 3, child: Text('Employee', style: _head)),
                          SizedBox(width: 8),
                          Expanded(flex: 3, child: Text('Type and amount', style: _head)),
                          SizedBox(width: 12),
                          Expanded(flex: 4, child: Text('Repaid', style: _head)),
                          SizedBox(width: 12),
                          SizedBox(width: 72, child: Text('Status', style: _head)),
                          SizedBox(width: 128),
                        ],
                      ),
                    ),
                    _divider,
                  ],
                  DividedList(
                    empty: _loading ? 'Loading...' : 'No loans here.',
                    children: [for (final l in _loans) _row(l, wide)],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(Loan l, bool wide) {
    final amount = amountOf(l.amount);
    final pct = amount > 0 ? (amountOf(l.repaid) / amount).clamp(0.0, 1.0) : 0.0;
    final kindLabel = switch (l.kind) { 'LOAN' => 'Loan', 'ASSET' => 'Asset recovery', _ => 'Advance' };
    final oneTime = l.kind == 'ADVANCE';

    Widget action(String tip, IconData icon, VoidCallback onTap, {Color color = PayColors.gray500}) => IconButton(
          tooltip: tip,
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
          icon: Icon(icon, size: 18, color: color),
        );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (l.status == 'ACTIVE') action('Pause deductions', Icons.pause_circle_outline, () => _act(l, 'pause')),
        if (l.status == 'PAUSED') action('Resume deductions', Icons.play_circle_outline, () => _act(l, 'resume')),
        if (l.status != 'CLOSED') action('Close', Icons.cancel_outlined, () => _act(l, 'close')),
        if (amountOf(l.repaid) == 0 && amountOf(l.pending) == 0)
          action('Delete', Icons.delete_outline, () => _delete(l), color: PayColors.gray400),
      ],
    );

    final employee = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.employeeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        Text('#${l.employeeCode}${l.note.isNotEmpty ? ' · ${l.note}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
      ],
    );

    final terms = Text(
      '$kindLabel ${fmtMoney(l.amount)} · '
      '${oneTime ? 'one time' : '${fmtMoney(l.installment)} a month'} · from ${monthLabel(l.startYear, l.startMonth)}',
      style: const TextStyle(fontSize: 12, color: PayColors.gray700, fontFeatures: _tabular),
    );

    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 5,
            backgroundColor: PayColors.gray100,
            color: PayColors.emerald500,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${fmtMoney(l.repaid)} paid · ${fmtMoney(l.balance)} left'
          '${amountOf(l.pending) > 0 ? ' (${fmtMoney(l.pending)} in a run awaiting approval)' : ''}',
          style: const TextStyle(fontSize: 11, color: PayColors.gray500, fontFeatures: _tabular),
        ),
        if (l.closedNote.isNotEmpty)
          Text(l.closedNote, style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
      ],
    );

    final badge = statusBadge(l.status, label: l.status.toLowerCase());

    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(
          children: [
            Expanded(flex: 3, child: employee),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: terms),
            const SizedBox(width: 12),
            Expanded(flex: 4, child: progress),
            const SizedBox(width: 12),
            SizedBox(width: 72, child: Align(alignment: Alignment.centerLeft, child: badge)),
            SizedBox(width: 128, child: Align(alignment: Alignment.centerRight, child: actions)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 6, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: employee),
              badge,
              actions,
            ],
          ),
          const SizedBox(height: 3),
          terms,
          const SizedBox(height: 6),
          Padding(padding: const EdgeInsets.only(right: 8), child: progress),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? PayColors.gray900 : PayColors.gray200),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? PayColors.gray900 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: Text(
                count == null ? label : '$label  $count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : PayColors.gray600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.phone, required this.action});

  final bool phone;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: PayColors.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PayColors.indigo100),
          ),
          child: const Icon(Icons.account_balance_wallet_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Loans & advances',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              const Text('Loans are repaid in monthly instalments; advances are taken back in one payroll.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        action,
      ],
    );
  }
}

class _NewLoanBody extends StatefulWidget {
  const _NewLoanBody();

  @override
  State<_NewLoanBody> createState() => _NewLoanBodyState();
}

class _NewLoanBodyState extends State<_NewLoanBody> {
  Employee? _employee;
  String _kind = 'LOAN';
  final _amount = TextEditingController();
  final _months = TextEditingController(text: '6');
  String _start = monthKey(DateTime.now());
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_amount, _months, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final emp = _employee;
    if (emp == null || !(amountOf(_amount.text) > 0)) {
      showToast(context, 'Choose an employee and an amount', error: true);
      return;
    }
    final parts = _start.split('-');
    setState(() => _saving = true);
    try {
      await payrollService.createLoan(
        employeeId: emp.id,
        kind: _kind,
        amount: _amount.text.trim(),
        months: _kind == 'LOAN' ? int.tryParse(_months.text.trim()) : null,
        startYear: int.parse(parts[0]),
        startMonth: int.parse(parts[1]),
        note: _note.text.trim(),
      );
      if (!mounted) return;
      showToast(context, _kind == 'LOAN' ? 'Loan added' : 'Advance added');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _kindCard(String value, String title, String text) {
    final selected = _kind == value;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: selected ? PayColors.indigo500 : PayColors.gray200, width: selected ? 1.5 : 1),
    );
    return Expanded(
      child: Material(
        color: selected ? PayColors.indigo50 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => setState(() => _kind = value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                Text(text, style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final months = int.tryParse(_months.text.trim()) ?? 0;
    final amount = amountOf(_amount.text);
    final monthly = _kind == 'LOAN' && amount > 0 && months > 0 ? amount / months : 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            children: [
              FieldLabel(
                label: 'Employee',
                child: EmployeePicker(value: _employee, onChanged: (e) => setState(() => _employee = e)),
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _kindCard('LOAN', 'Loan', 'Repaid in monthly instalments'),
                    const SizedBox(width: 8),
                    _kindCard('ADVANCE', 'Salary advance', 'Taken back in one payroll'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LabeledTextField(
                      label: 'Amount',
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (_kind == 'LOAN') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: LabeledTextField(
                        label: 'Number of months',
                        controller: _months,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              MonthField(label: 'First deduction in', value: _start, clearable: false, onChanged: (v) => setState(() => _start = v)),
              if (monthly > 0) ...[
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    text: 'About ',
                    style: const TextStyle(fontSize: 13, color: PayColors.gray700),
                    children: [
                      TextSpan(text: fmtMoney(monthly), style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextSpan(text: ' per month for $months months.'),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. Car repair'),
            ],
          ),
        ),
        SheetActions(label: 'Save', busy: _saving, onPressed: _save),
      ],
    );
  }
}
