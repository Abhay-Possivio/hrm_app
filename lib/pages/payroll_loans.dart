// Port of features/admin/payroll/LoansPage.tsx (/admin/payroll/loans): loans
// (monthly instalments) and salary advances (one deduction). Payroll takes
// them automatically.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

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
        'Close this ${loan.kind == 'LOAN' ? 'loan' : 'advance'} for ${loan.employeeName}? '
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
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
          children: [
            PayPageHeader(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Loans & advances',
              subtitle: 'Loans are repaid in monthly instalments; advances are taken back in one payroll.',
              action: payButton('New loan or advance', icon: Icons.add, onPressed: _new),
            ),
            const SizedBox(height: 16),
            const PayrollNav(current: '/admin/payroll/loans'),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (v, label) in const [('ACTIVE', 'Active'), ('PAUSED', 'Paused'), ('CLOSED', 'Closed'), ('', 'All')])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: _status == v,
                        showCheckmark: false,
                        selectedColor: PayColors.gray900,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _status == v ? Colors.white : PayColors.gray600,
                        ),
                        side: BorderSide(color: _status == v ? PayColors.gray900 : PayColors.gray200),
                        backgroundColor: Colors.white,
                        onSelected: (_) {
                          setState(() => _status = v);
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_loading && _loans.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                DividedList(
                  empty: _loading ? 'Loading...' : 'No loans here.',
                  children: [for (final l in _loans) _row(l)],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Loan l) {
    final amount = amountOf(l.amount);
    final pct = amount > 0 ? (amountOf(l.repaid) / amount).clamp(0.0, 1.0) : 0.0;
    final loan = l.kind == 'LOAN';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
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
                    Text(l.employeeName,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    Text('#${l.employeeCode}${l.note.isNotEmpty ? ' · ${l.note}' : ''}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                  ],
                ),
              ),
              statusBadge(l.status, label: l.status.toLowerCase()),
              if (l.status == 'ACTIVE')
                IconButton(
                  tooltip: 'Pause deductions',
                  onPressed: () => _act(l, 'pause'),
                  icon: const Icon(Icons.pause_circle_outline, size: 20, color: PayColors.gray500),
                ),
              if (l.status == 'PAUSED')
                IconButton(
                  tooltip: 'Resume deductions',
                  onPressed: () => _act(l, 'resume'),
                  icon: const Icon(Icons.play_circle_outline, size: 20, color: PayColors.gray500),
                ),
              if (l.status != 'CLOSED')
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => _act(l, 'close'),
                  icon: const Icon(Icons.cancel_outlined, size: 20, color: PayColors.gray500),
                ),
              if (amountOf(l.repaid) == 0 && amountOf(l.pending) == 0)
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _delete(l),
                  icon: const Icon(Icons.delete_outline, size: 20, color: PayColors.gray400),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${loan ? 'Loan' : 'Advance'} ${fmtMoney(l.amount)} · '
            '${loan ? '${fmtMoney(l.installment)} a month' : 'one time'} · from ${monthLabel(l.startYear, l.startMonth)}',
            style: const TextStyle(fontSize: 13, color: PayColors.gray700),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 6,
                backgroundColor: PayColors.gray100,
                color: PayColors.emerald500,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${fmtMoney(l.repaid)} paid · ${fmtMoney(l.balance)} left'
            '${amountOf(l.pending) > 0 ? ' (${fmtMoney(l.pending)} in a run awaiting approval)' : ''}',
            style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
          ),
          if (l.closedNote.isNotEmpty) Text(l.closedNote, style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
        ],
      ),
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
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                Text(text, style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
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
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            children: [
              FieldLabel(
                label: 'Employee',
                child: EmployeePicker(value: _employee, onChanged: (e) => setState(() => _employee = e)),
              ),
              const SizedBox(height: 12),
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
              const SizedBox(height: 12),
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
              const SizedBox(height: 12),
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
              const SizedBox(height: 12),
              LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. Car repair'),
            ],
          ),
        ),
        SheetActions(label: 'Save', busy: _saving, onPressed: _save),
      ],
    );
  }
}
