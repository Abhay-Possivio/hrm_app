// Port of features/admin/payroll/PayrollRunPage.tsx (/admin/payroll/runs/:id):
// one payroll run. Totals, the next step (recalculate, approve, reopen, mark
// as paid, publish), exports and reports, one row per employee, and the
// payslip sheet to add bonuses or deductions and withhold a salary.
//
// Compact layout: one-line header with back · action buttons · summary card (stepper, 5 totals in one
// row on tablets, notes, pay-from account, reports inline) · payslips card with title, "to check" filter
// and search in one row, then a table on wide screens (Employee · Paid days · Overtime · Gross ·
// Deductions · Net · Payment and checks) or compact rows on phones.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _confirm = {
  'approve': 'Approve this payroll? Payslips are locked after approval.',
  'reopen': 'Reopen this payroll for changes? It will need approval again.',
  'publish': 'Publish payslips? Employees see them in their portal and get a notification and an email '
      '(no amounts in the email). Withheld salaries stay hidden.',
};

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);
const _title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

const _done = {
  'calculate': 'Recalculated',
  'approve': 'Payroll approved',
  'reopen': 'Payroll reopened',
  'mark_paid': 'Marked as paid',
  'publish': 'Payslips published',
};

class PayrollRunPage extends StatefulWidget {
  const PayrollRunPage({super.key, required this.runId});

  final int runId;

  @override
  State<PayrollRunPage> createState() => _PayrollRunPageState();
}

class _PayrollRunPageState extends State<PayrollRunPage> {
  PayrollRun? _run;
  List<Payslip> _slips = const [];
  List<CompanyBankAccount> _accounts = const [];
  bool _loading = true;
  String? _busy;
  String _search = '';
  bool _onlyWarnings = false;

  int get _id => widget.runId;

  @override
  void initState() {
    super.initState();
    _load();
    payrollService.listAccounts().then((a) {
      if (mounted) setState(() => _accounts = [for (final x in a) if (x.isActive) x]);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final (run, slips) = await payrollService.getRun(_id);
      if (!mounted) return;
      setState(() {
        _run = run;
        _slips = slips;
      });
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load the payroll run'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _act(String action) async {
    final question = _confirm[action];
    if (question != null && !await confirmDialog(context, question, confirm: 'Yes')) return;
    setState(() => _busy = action);
    try {
      await payrollService.runAction(_id, action, action == 'publish' ? {'email': true} : const {});
      if (!mounted) return;
      showToast(context, _done[action] ?? 'Done');
      await _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _export(String kind) async {
    setState(() => _busy = kind);
    try {
      await payrollService.exportRun(_id, kind);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Export failed — check WPS details in Payroll settings'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Delete this payroll run? Adjustments in it are deleted too.',
        confirm: 'Delete', danger: true)) {
      return;
    }
    try {
      await payrollService.deleteRun(_id);
      if (mounted) context.go('/admin/payroll');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  Future<void> _setAccount(int? id) async {
    try {
      final run = await payrollService.runAction(_id, 'bank_account', {'bank_account_id': id});
      if (mounted) setState(() => _run = run);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not change the account'), error: true);
    }
  }

  Future<void> _download(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
    }
  }

  Future<void> _compare() async {
    try {
      final table = await payrollService.runReport(_id, 'compare');
      if (!mounted) return;
      await showPaySheet<void>(
        context,
        title: 'Compare with last month',
        builder: (context) => _CompareBody(table: table, onDownload: () => _download(() => payrollService.downloadRunReport(_id, 'compare'))),
      );
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not compare'), error: true);
    }
  }

  Future<void> _markPaid(PayrollRun run) async {
    final done = await showPaySheet<bool>(context, title: 'Record payment', builder: (context) => _MarkPaidBody(run: run));
    if (done == true) _load();
  }

  Future<void> _addPeople() async {
    await showPaySheet<void>(
      context,
      title: 'Add people to this payment',
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmployeePicker(
              value: null,
              keepSearching: true,
              onChanged: (e) async {
                if (e == null) return;
                try {
                  await payrollService.addRunEmployees(_id, [e.id]);
                  if (!context.mounted) return;
                  showToast(context, '${e.name} added');
                  Navigator.pop(context);
                  _load();
                } catch (err) {
                  if (context.mounted) showToast(context, apiError(err, 'Could not add'), error: true);
                }
              },
            ),
            const SizedBox(height: 10),
            const Text('Then open their payslip to add the amount to pay.',
                style: TextStyle(fontSize: 12, color: PayColors.gray500)),
          ],
        ),
      ),
    );
  }

  Future<void> _import() async {
    await showImportSheet(
      context,
      title: 'Import bonuses, deductions and holds',
      help: const [
        'One row per item: Employee code, Type (Earning, Deduction or Withhold), Name or reason and Amount (not needed for Withhold).',
        'The template lists everyone in this run.',
      ],
      onTemplate: () => payrollService.downloadRunTemplate(_id),
      onUpload: (path, name) async {
        final (items, holds) = await payrollService.importRunItems(_id, path, name);
        await _load();
        return '$items items and $holds holds added';
      },
    );
  }

  Future<void> _openSlip(PayrollRun run, Payslip s) async {
    await showPaySheet<void>(
      context,
      title: 'Payslip · ${monthLabel(run.year, run.month)}',
      builder: (context) => _PayslipBody(
        run: run,
        slipId: s.id,
        onChanged: (r) {
          if (!mounted) return;
          setState(() {
            _run = r.run;
            _slips = [for (final x in _slips) x.employeeId == r.payslip.employeeId ? r.payslip : x];
          });
        },
        onRemoved: () {
          Navigator.pop(context);
          _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    if (run == null) {
      if (_loading) {
        return const Align(
          alignment: Alignment.topCenter,
          child: LinearProgressIndicator(minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
        );
      }
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Payroll run not found.', style: TextStyle(fontSize: 12.5, color: PayColors.gray500)),
      );
    }
    final q = _search.toLowerCase();
    final rows = [
      for (final s in _slips)
        if ((!_onlyWarnings || s.warnings.isNotEmpty) &&
            (q.isEmpty || '${s.employeeName} ${s.employeeCode}'.toLowerCase().contains(q)))
          s,
    ];
    final toCheck = _slips.where((s) => s.warnings.isNotEmpty).length;

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final wide = constraints.maxWidth >= 960;
          final search = SizedBox(
            width: phone ? double.infinity : 260,
            child: TextField(
              onChanged: (v) => setState(() => _search = v.trim()),
              style: const TextStyle(fontSize: 13, color: PayColors.gray900),
              decoration: fieldDecoration(
                hint: 'Search employee...',
                prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
              ).copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
            ),
          );
          final checkFilter = InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _onlyWarnings = !_onlyWarnings),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 30,
                  height: 30,
                  child: Checkbox(
                    value: _onlyWarnings,
                    onChanged: (v) => setState(() => _onlyWarnings = v ?? false),
                    activeColor: PayColors.indigo600,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                Text('Only payslips to check ($toCheck)',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: toCheck > 0 ? PayColors.amber800 : PayColors.gray600)),
                const SizedBox(width: 6),
              ],
            ),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back to payroll',
                    onPressed: () => context.go('/admin/payroll'),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20, color: PayColors.gray600),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 32, height: 36),
                  ),
                  const SizedBox(width: 4),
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
                          child: Text(
                            '${run.offCycle ? '${run.name.isNotEmpty ? run.name : 'Off-cycle payment'} · ' : 'Payroll · '}'
                            '${monthLabel(run.year, run.month)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: phone ? 17 : 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: PayColors.gray900),
                          ),
                        ),
                        Text('${run.branchName} · ${fmtDay(run.periodStart)} to ${fmtDay(run.periodEnd)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _actions(run),
              const SizedBox(height: 12),
              _summary(run),
              const SizedBox(height: 12),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    child: phone
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text.rich(TextSpan(
                                text: 'Payslips',
                                style: _title,
                                children: [
                                  TextSpan(
                                      text: '  ${rows.length}',
                                      style: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray400)),
                                ],
                              )),
                              const SizedBox(height: 6),
                              search,
                              Align(alignment: Alignment.centerLeft, child: checkFilter),
                            ],
                          )
                        : Row(
                            children: [
                              Text.rich(TextSpan(
                                text: 'Payslips',
                                style: _title,
                                children: [
                                  TextSpan(
                                      text: '  ${rows.length}',
                                      style: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray400)),
                                ],
                              )),
                              const SizedBox(width: 12),
                              checkFilter,
                              const Spacer(),
                              search,
                            ],
                          ),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    _divider,
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Row(
                        children: [
                          Text(_slips.isNotEmpty ? 'No payslips match.' : 'Nobody to pay.',
                              style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
                          if (_slips.isEmpty)
                            TextButton(
                              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: () => context.go('/admin/payroll/salaries'),
                              child: const Text('Set salaries first'),
                            ),
                        ],
                      ),
                    )
                  else ...[
                    if (wide)
                      Container(
                        color: PayColors.gray50,
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                        child: const Row(
                          children: [
                            Expanded(flex: 4, child: Text('Employee', style: _head)),
                            SizedBox(width: 80, child: Text('Paid days', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 64, child: Text('Overtime', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 110, child: Text('Gross', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 110, child: Text('Deductions', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 120, child: Text('Net', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 16),
                            Expanded(flex: 4, child: Text('Payment · checks', style: _head)),
                          ],
                        ),
                      ),
                    DividedList(children: [for (final s in rows) _slipRow(run, s, wide)]),
                  ],
                ],
              ),
              const SizedBox(height: 16),
            ],
          );
        },
      ),
    );
  }

  Widget _actions(PayrollRun run) {
    final busy = _busy != null;
    final paidOrApproved = run.status == 'APPROVED' || run.status == 'PAID';
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (run.editable)
          payButton('Import items', icon: Icons.upload_outlined, outlined: true, onPressed: busy ? null : _import),
        if (run.editable && run.offCycle)
          payButton('Add people', icon: Icons.person_add_alt_1_outlined, outlined: true, onPressed: busy ? null : _addPeople),
        if (run.editable) ...[
          payButton('Recalculate',
              icon: Icons.refresh, outlined: true, busy: _busy == 'calculate', onPressed: busy ? null : () => _act('calculate')),
          Tooltip(
            message: run.approveBlocked ? 'You prepared this payroll; another payroll user must approve it' : 'Approve',
            child: payButton('Approve',
                icon: Icons.check_circle_outline,
                busy: _busy == 'approve',
                onPressed: busy || run.employeeCount == 0 || run.approveBlocked ? null : () => _act('approve')),
          ),
        ],
        if (run.status == 'APPROVED') ...[
          payButton('Reopen', icon: Icons.undo, outlined: true, busy: _busy == 'reopen', onPressed: busy ? null : () => _act('reopen')),
          payButton('Mark as paid',
              icon: Icons.payments_outlined, color: PayColors.emerald600, onPressed: busy ? null : () => _markPaid(run)),
        ],
        if (paidOrApproved) ...[
          payButton('WPS file', icon: Icons.download_outlined, outlined: true, busy: _busy == 'wps', onPressed: busy ? null : () => _export('wps')),
          payButton('Bank CSV', icon: Icons.download_outlined, outlined: true, busy: _busy == 'bank', onPressed: busy ? null : () => _export('bank')),
          if (run.publishedAt.isEmpty)
            payButton('Publish payslips', icon: Icons.send_outlined, busy: _busy == 'publish', onPressed: busy ? null : () => _act('publish')),
        ],
      ],
    );
  }

  Widget _summary(PayrollRun run) {
    final totals = [
      ('Employees', '${run.employeeCount}'),
      ('Gross pay', fmtMoney(run.totalGross, run.currency)),
      ('Deductions', fmtMoney(run.totalDeductions, run.currency)),
      ('Net pay', fmtMoney(run.totalNet, run.currency)),
      ('Employer cost', fmtMoney(run.totalEmployerCost, run.currency)),
    ];
    final note = StringBuffer();
    if (amountOf(run.totalBenefits) > 0) {
      note.write('Employer cost includes ${fmtMoney(run.totalBenefits, run.currency)} of employer-paid benefits. ');
    }
    if (run.status == 'PAID') {
      final on = run.paidOn.isNotEmpty ? run.paidOn : (run.paidAt.length >= 10 ? run.paidAt.substring(0, 10) : run.paidAt);
      note.write('Paid on ${fmtDay(on)}${run.paidFrom.isNotEmpty ? ' from ${run.paidFrom}' : ''}.');
    } else if (run.status == 'APPROVED') {
      note.write('Approved by ${run.approvedBy}. Export the WPS / bank file, pay, then mark as paid.');
    } else {
      note.write('Check the rows marked in amber, add bonuses or deductions from the payslip, then approve.');
    }
    if (run.preparedBy.isNotEmpty && run.status != 'PAID') note.write(' Prepared by ${run.preparedBy}.');
    if (run.publishedAt.isNotEmpty) note.write(' Payslips are published to employees.');

    return PayCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      children: [
        RunStepper(status: run.status),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 700 ? 5 : (c.maxWidth >= 420 ? 3 : 2);
          final w = (c.maxWidth - 8 * (cols - 1)) / cols;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, (label, value)) in totals.indexed)
                Container(
                  width: w,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: i == 3 ? PayColors.indigo50 : PayColors.gray50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: i == 3 ? PayColors.indigo100 : PayColors.gray100),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.7, color: PayColors.gray400)),
                      const SizedBox(height: 1),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(value,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: i == 3 ? PayColors.indigo700 : PayColors.gray900,
                                fontFeatures: _tabular)),
                      ),
                    ],
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: 10),
        if (amountOf(run.totalWithheld) > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '${fmtMoney(run.totalWithheld, run.currency)} is withheld and left out of the bank and WPS files.',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.amber800),
            ),
          ),
        Text(note.toString(), style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
        if (run.approveBlocked)
          const Text('Another payroll user must approve it.',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.amber700)),
        if (_accounts.isNotEmpty || run.editable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (_accounts.isNotEmpty)
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: IgnorePointer(
                        ignoring: run.status == 'PAID',
                        child: LabeledSelect<int?>(
                          label: 'Pay from',
                          value: run.bankAccountId,
                          hint: 'Company WPS settings',
                          options: [
                            (null, 'Company WPS settings'),
                            for (final a in _accounts) (a.id, '${a.name}${a.isDefault ? ' (default)' : ''}'),
                          ],
                          onChanged: (v) {
                            if (v != run.bankAccountId) _setAccount(v);
                          },
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (run.editable)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: PayColors.red600,
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Delete run'),
                  ),
              ],
            ),
          ),
        if (run.status != 'DRAFT') ...[
          const Divider(height: 20, color: PayColors.gray100),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 8, right: 10),
                child: Text('REPORTS',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1, color: PayColors.gray500)),
              ),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (!run.offCycle)
                      _ReportChip(
                        label: 'Compare with last month',
                        icon: Icons.compare_arrows,
                        highlight: true,
                        onTap: _compare,
                      ),
                    for (final (kind, label) in [
                      ('register', 'Payroll register'),
                      ('department', 'By department'),
                      ('social', 'Social insurance'),
                      if (run.status == 'APPROVED' || run.status == 'PAID') ('journal', 'Accounting journal'),
                    ])
                      _ReportChip(
                        label: label,
                        icon: Icons.download_outlined,
                        onTap: () => _download(() => payrollService.downloadRunReport(_id, kind)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _slipRow(PayrollRun run, Payslip s, bool wide) {
    final ot = s.overtimeMinutes;
    final warn = s.warnings.isNotEmpty;
    final paidDays = run.offCycle ? '—' : '${fmtDays(s.day('paid'))} / ${fmtDays(s.day('calendar'))}';
    final otText = ot > 0 ? '${(ot / 6).round() / 10} h' : '—';
    final deductions = amountOf(s.deductions) != 0 ? '−${fmtMoney(s.deductions)}' : '—';
    final payment = s.paymentMethod == 'BANK' ? 'Bank ${s.ibanMasked}' : s.paymentMethod.toLowerCase();

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(s.employeeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
            ),
            if (s.withheld) ...[
              const SizedBox(width: 6),
              const PayBadge('WITHHELD', PayColors.amber100, PayColors.amber800),
            ],
          ],
        ),
        Text('#${s.employeeCode} · ${s.departmentName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
      ],
    );
    final checks = warn
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.warning_amber_rounded, size: 13, color: PayColors.amber800),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(s.warnings.join(' · '), style: const TextStyle(fontSize: 11.5, color: PayColors.amber800)),
              ),
            ],
          )
        : const Text('OK', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.emerald600));

    if (wide) {
      const num = TextStyle(fontSize: 12.5, color: PayColors.gray700, fontFeatures: _tabular);
      return Material(
        color: warn ? PayColors.amber50 : Colors.white,
        child: InkWell(
          onTap: () => _openSlip(run, s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
            child: Row(
              children: [
                Expanded(flex: 4, child: who),
                SizedBox(width: 80, child: Text(paidDays, textAlign: TextAlign.right, style: num)),
                SizedBox(width: 64, child: Text(otText, textAlign: TextAlign.right, style: num)),
                SizedBox(width: 110, child: Text(fmtMoney(s.gross), textAlign: TextAlign.right, style: num)),
                SizedBox(
                  width: 110,
                  child: Text(deductions,
                      textAlign: TextAlign.right, style: num.copyWith(color: PayColors.red600)),
                ),
                SizedBox(
                  width: 120,
                  child: Text(fmtMoney(s.net),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700, color: PayColors.gray900, fontFeatures: _tabular)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(payment,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: PayColors.gray600)),
                      checks,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget fig(String label, String value, {Color color = PayColors.gray900, bool bold = false}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: PayColors.gray400)),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                      fontFeatures: _tabular)),
            ],
          ),
        );
    return Material(
      color: warn ? PayColors.amber50 : Colors.white,
      child: InkWell(
        onTap: () => _openSlip(run, s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: who),
                  Text(fmtMoney(s.net),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900, fontFeatures: _tabular)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  fig('Paid days', paidDays),
                  fig('Overtime', otText),
                  fig('Gross', fmtMoney(s.gross)),
                  fig('Deductions', deductions, color: PayColors.red600),
                ],
              ),
              const SizedBox(height: 4),
              Text(payment, style: const TextStyle(fontSize: 11, color: PayColors.gray600)),
              checks,
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportChip extends StatelessWidget {
  const _ReportChip({required this.label, required this.icon, required this.onTap, this.highlight = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: highlight ? PayColors.indigo200 : PayColors.gray200),
    );
    return Material(
      color: highlight ? PayColors.indigo50 : Colors.white,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: highlight ? PayColors.indigo700 : PayColors.gray700),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.w600, color: highlight ? PayColors.indigo700 : PayColors.gray700)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Compare with last month ─────────────────────────────────────────────────

class _CompareBody extends StatelessWidget {
  const _CompareBody({required this.table, required this.onDownload});

  final ReportTable table;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    String cell(List<String> r, int i) => i < r.length ? r[i] : '';
    final changed = [
      for (final r in table.rows)
        if (amountOf(cell(r, 6)) != 0 || cell(r, 7).isNotEmpty) r,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text('${changed.length} of ${table.rows.length} employees changed. Biggest changes first.',
                    style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
              ),
              payButton('Excel', icon: Icons.download_outlined, outlined: true, onPressed: onDownload),
            ],
          ),
        ),
        const Divider(height: 1, color: PayColors.gray100),
        Flexible(
          child: changed.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('No changes from last month.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: PayColors.gray400)),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: changed.length,
                  separatorBuilder: (context, i) => const Divider(height: 1, color: PayColors.gray100),
                  itemBuilder: (context, i) {
                    final r = changed[i];
                    final diff = amountOf(cell(r, 6));
                    final why = cell(r, 7).split('; ').where((x) => x.isNotEmpty).toList();
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: cell(r, 1),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900),
                                    children: [
                                      TextSpan(
                                        text: '  #${cell(r, 0)}',
                                        style: const TextStyle(
                                            fontSize: 11, fontWeight: FontWeight.w400, fontFamily: 'monospace', color: PayColors.gray500),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Text(
                                '${diff > 0 ? '+' : ''}${fmtMoney(diff)}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: diff > 0 ? PayColors.emerald700 : (diff < 0 ? PayColors.red600 : PayColors.gray500),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text('Net ${fmtMoney(cell(r, 4))} → ${fmtMoney(cell(r, 5))}',
                              style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
                          for (final w in why) Text(w, style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ── Record payment ──────────────────────────────────────────────────────────

class _MarkPaidBody extends StatefulWidget {
  const _MarkPaidBody({required this.run});

  final PayrollRun run;

  @override
  State<_MarkPaidBody> createState() => _MarkPaidBodyState();
}

class _MarkPaidBodyState extends State<_MarkPaidBody> {
  String _paidOn = dateKey(DateTime.now());
  final _paidFrom = TextEditingController();
  late bool _notify = widget.run.publishedAt.isEmpty;
  bool _saving = false;

  @override
  void dispose() {
    _paidFrom.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await payrollService.runAction(widget.run.id, 'mark_paid', {
        'paid_on': _paidOn,
        'paid_from': _paidFrom.text.trim(),
        'notify': _notify,
      });
      if (!mounted) return;
      showToast(context, _notify ? 'Recorded as paid and payslips sent' : 'Recorded as paid');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not record the payment'), error: true);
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
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            children: [
              DateField(label: 'Payment date', value: _paidOn, clearable: false, onChanged: (v) => setState(() => _paidOn = v)),
              const SizedBox(height: 12),
              LabeledTextField(
                label: 'Paid from (company account)',
                controller: _paidFrom,
                maxLength: 100,
                hint: 'e.g. Emirates NBD current account',
              ),
              if (widget.run.publishedAt.isEmpty)
                CheckboxListTile(
                  value: _notify,
                  onChanged: (v) => setState(() => _notify = v ?? false),
                  activeColor: PayColors.indigo600,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Publish payslips and tell employees (portal notification and email, no amounts in the email)',
                    style: TextStyle(fontSize: 13, color: PayColors.gray700),
                  ),
                ),
              const SizedBox(height: 4),
              const Text('This cannot be undone.', style: TextStyle(fontSize: 12, color: PayColors.gray500)),
            ],
          ),
        ),
        SheetActions(label: 'Mark as paid', color: PayColors.emerald600, busy: _saving, onPressed: _save),
      ],
    );
  }
}

// ── Payslip ─────────────────────────────────────────────────────────────────

class _PayslipBody extends StatefulWidget {
  const _PayslipBody({required this.run, required this.slipId, required this.onChanged, required this.onRemoved});

  final PayrollRun run;
  final int slipId;
  final ValueChanged<RunAndPayslip> onChanged;
  final VoidCallback onRemoved;

  @override
  State<_PayslipBody> createState() => _PayslipBodyState();
}

class _PayslipBodyState extends State<_PayslipBody> {
  Payslip? _slip;
  late PayrollRun _run = widget.run;
  String _kind = 'EARNING';
  final _label = TextEditingController();
  final _amount = TextEditingController();
  final _holdReason = TextEditingController();
  bool _saving = false;

  bool get _editable => _run.editable;

  @override
  void initState() {
    super.initState();
    payrollService.getPayslip(widget.slipId).then((d) {
      if (mounted) setState(() => _slip = d.payslip);
    }).catchError((Object e) {
      if (mounted) showToast(context, apiError(e, 'Could not load payslip'), error: true);
    });
  }

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _holdReason.dispose();
    super.dispose();
  }

  void _changed(RunAndPayslip d) {
    setState(() {
      _slip = d.payslip;
      _run = d.run;
    });
    widget.onChanged(d);
  }

  Future<void> _add() async {
    final slip = _slip;
    if (slip == null || _label.text.trim().isEmpty || !(amountOf(_amount.text) > 0)) {
      showToast(context, 'Enter a name and an amount above 0', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      _changed(await payrollService.addAdjustment(
        _run.id,
        employeeId: slip.employeeId,
        kind: _kind,
        label: _label.text.trim(),
        amount: _amount.text.trim(),
      ));
      _label.clear();
      _amount.clear();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not add'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _hold(bool on) async {
    final slip = _slip;
    if (slip == null) return;
    if (on && _holdReason.text.trim().isEmpty) {
      showToast(context, 'Give a reason', error: true);
      return;
    }
    try {
      _changed(on
          ? await payrollService.holdSalary(_run.id, slip.employeeId, _holdReason.text.trim())
          : await payrollService.unholdSalary(_run.id, slip.employeeId));
      _holdReason.clear();
      if (mounted) showToast(context, on ? 'Salary withheld' : 'Hold removed');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not change the hold'), error: true);
    }
  }

  Future<void> _removeFromRun() async {
    final slip = _slip;
    if (slip == null || !await confirmDialog(context, 'Remove ${slip.employeeName} from this payment?', confirm: 'Remove', danger: true)) {
      return;
    }
    try {
      await payrollService.removeRunEmployee(_run.id, slip.employeeId);
      widget.onRemoved();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not remove'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slip = _slip;
    if (slip == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Text('Loading...', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: PayColors.gray400)),
      );
    }
    List<PayslipLine> section(String k) => [for (final l in slip.lines) if (l.kind == k) l];
    const titles = {
      'EARNING': 'Earnings',
      'DEDUCTION': 'Deductions',
      'BENEFIT': 'Paid by the employer (not in net pay)',
    };

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text(slip.employeeName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        Text('#${slip.employeeCode} · ${slip.designation.isNotEmpty ? slip.designation : slip.departmentName}',
            style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
        const SizedBox(height: 14),
        if (slip.warnings.isNotEmpty) ...[
          _Note(
            children: [
              for (final w in slip.warnings)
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
          const SizedBox(height: 12),
        ],
        if (slip.withheld) ...[
          _Note(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Salary withheld', style: TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(
                      text: '${slip.holdReason.isNotEmpty ? ': ${slip.holdReason}' : ''}. It is left out of the bank and WPS '
                          'files and can be released later from Payroll › Requests.',
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 13, color: PayColors.amber900),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (!_run.offCycle) ...[
          Row(
            children: [
              for (final (i, (label, value)) in [
                ('Paid days', '${fmtDays(slip.day('paid'))}/${fmtDays(slip.day('calendar'))}'),
                ('Absent', fmtDays(slip.day('absent') + slip.day('half') / 2)),
                ('Unpaid leave', fmtDays(slip.day('unpaid_leave'))),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: PayColors.gray50, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      children: [
                        Text(label.toUpperCase(),
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.gray400)),
                        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
        ],
        for (final k in titles.keys)
          if (k != 'BENEFIT' || section(k).isNotEmpty) ...[
            Text(titles[k]!.toUpperCase(),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: PayColors.gray400)),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
              child: section(k).isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('None', style: TextStyle(fontSize: 14, color: PayColors.gray400)),
                    )
                  : DividedList(children: [for (final l in section(k)) _line(k, l)]),
            ),
            const SizedBox(height: 14),
          ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: PayColors.indigo50, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              const Expanded(
                child: Text('Net pay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: PayColors.indigo900)),
              ),
              Text(fmtMoney(slip.net, _run.currency),
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: PayColors.indigo700)),
            ],
          ),
        ),
        if (amountOf(slip.employerContribution) > 0) ...[
          const SizedBox(height: 6),
          Text(
            'Employer social insurance: ${fmtMoney(slip.employerContribution, _run.currency)} (not deducted from the employee).',
            style: const TextStyle(fontSize: 12, color: PayColors.gray500),
          ),
        ],
        if (_editable) ...[
          const SizedBox(height: 14),
          _Box(
            children: [
              const Text('Add bonus or deduction for this month',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LabeledSelect<String>(
                      label: 'Type',
                      value: _kind,
                      options: const [('EARNING', 'Earning'), ('DEDUCTION', 'Deduction')],
                      onChanged: (v) => setState(() => _kind = v ?? _kind),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LabeledTextField(
                      label: 'Amount',
                      controller: _amount,
                      hint: '0.00',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LabeledTextField(label: 'Name', controller: _label, hint: 'e.g. Bonus, Commission, Fine'),
              const SizedBox(height: 10),
              payButton(_saving ? 'Adding...' : 'Add and recalculate', busy: _saving, onPressed: _add),
            ],
          ),
          const SizedBox(height: 12),
          _Box(
            children: [
              if (slip.withheld)
                payButton('Remove the hold (pay this month)',
                    icon: Icons.play_circle_outline, outlined: true, onPressed: () => _hold(false))
              else ...[
                const Text('Withhold this salary',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                const SizedBox(height: 8),
                TextField(
                  controller: _holdReason,
                  maxLength: 255,
                  style: const TextStyle(fontSize: 14),
                  decoration: fieldDecoration(hint: 'Reason, e.g. visa pending, clearance').copyWith(counterText: ''),
                ),
                const SizedBox(height: 8),
                payButton('Withhold', icon: Icons.pause_circle_outline, color: PayColors.amber600, onPressed: () => _hold(true)),
              ],
              if (_run.offCycle) ...[
                const SizedBox(height: 6),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: PayColors.red600),
                  onPressed: _removeFromRun,
                  child: const Text('Remove from this payment', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: payButton('Download PDF', icon: Icons.description_outlined, outlined: true, onPressed: () async {
                try {
                  await payrollService.downloadPayslip(slip);
                } catch (e) {
                  if (context.mounted) showToast(context, apiError(e, 'Download failed'), error: true);
                }
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: payButton('Salary & bank', icon: Icons.person_outline, outlined: true, onPressed: () {
                Navigator.pop(context);
                context.go('/admin/employees/${slip.employeeId}?tab=salary');
              }),
            ),
          ],
        ),
      ],
    );
  }

  Widget _line(String kind, PayslipLine l) {
    final tag = payslipLineTag[l.source];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: l.name,
                style: const TextStyle(fontSize: 14, color: PayColors.gray800),
                children: [
                  if (tag != null)
                    TextSpan(
                      text: '  ${tag.toUpperCase()}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.indigo600),
                    ),
                ],
              ),
            ),
          ),
          Text(
            '${kind == 'DEDUCTION' ? '−' : ''}${fmtMoney(l.amount)}',
            style: TextStyle(
              fontSize: 14,
              color: kind == 'DEDUCTION' ? PayColors.red600 : (kind == 'BENEFIT' ? PayColors.gray500 : PayColors.gray900),
            ),
          ),
          if (_editable && l.adjustmentId != null)
            IconButton(
              tooltip: 'Remove ${l.name}',
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                try {
                  _changed(await payrollService.removeAdjustment(_run.id, l.adjustmentId!));
                } catch (e) {
                  if (mounted) showToast(context, apiError(e, 'Could not remove'), error: true);
                }
              },
              icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PayColors.amber50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PayColors.amber200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: children),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray200)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
