// Ports of features/admin/payroll/PayrollReportsPage.tsx and PriorPayrollCard.tsx
// (/admin/payroll/reports): reports for one month's run, totals for the year
// (approved and paid payroll only), and pay processed before this system.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _runReports = [
  ('register', 'Payroll register', 'Every employee with each salary part, deductions and net pay'),
  ('department', 'Cost by department', 'Headcount, gross, net and employer cost per department'),
  ('social', 'Social insurance', 'Employee and employer shares per employee'),
  ('journal', 'Accounting journal', 'Balanced journal entry (CSV) for your accounting system'),
];

final _money = RegExp(r'^-?\d+\.\d{2}$');

class PayrollReportsPage extends StatefulWidget {
  const PayrollReportsPage({super.key});

  @override
  State<PayrollReportsPage> createState() => _PayrollReportsPageState();
}

class _PayrollReportsPageState extends State<PayrollReportsPage> {
  final int _thisYear = DateTime.now().year;
  late int _year = _thisYear;
  YearToDate? _ytd;
  List<PayrollRun> _runs = const [];
  int? _runId;
  ReportTable? _preview;
  String _kind = 'register';
  int _priorKey = 0;

  @override
  void initState() {
    super.initState();
    payrollService.listRuns().then((r) {
      final usable = [for (final x in r) if (x.status != 'DRAFT') x];
      if (!mounted) return;
      setState(() {
        _runs = usable;
        _runId = usable.isEmpty ? null : usable.first.id;
      });
      _loadPreview();
    }).catchError((_) {});
    _loadYtd();
  }

  Future<void> _loadYtd() async {
    try {
      final y = await payrollService.yearToDate(_year);
      if (mounted) setState(() => _ytd = y);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load the year report'), error: true);
    }
  }

  Future<void> _loadPreview() async {
    final id = _runId;
    if (id == null || _kind == 'journal') {
      setState(() => _preview = null);
      return;
    }
    final kind = _kind;
    try {
      final t = await payrollService.runReport(id, kind);
      if (mounted && id == _runId && kind == _kind) setState(() => _preview = t);
    } catch (_) {
      if (mounted) setState(() => _preview = null);
    }
  }

  Future<void> _download(String kind) async {
    final id = _runId;
    if (id == null) return;
    try {
      await payrollService.downloadRunReport(id, kind);
    } catch (e) {
      if (mounted) {
        showToast(context, apiError(e, kind == 'journal' ? 'Approve the run to export the journal' : 'Download failed'),
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _runs.where((r) => r.id == _runId).firstOrNull;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
        children: [
          const PayPageHeader(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Payroll reports',
            subtitle: 'Reports for one month, and totals for the year (approved and paid payroll only).',
          ),
          const SizedBox(height: 16),
          const PayrollNav(current: '/admin/payroll/reports'),
          const SizedBox(height: 16),
          PayCard(
            children: [
              const Text('Month reports', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
              const SizedBox(height: 10),
              LabeledSelect<int>(
                label: 'Payroll month',
                value: _runId,
                hint: 'No calculated payroll yet',
                options: [
                  for (final r in _runs) (r.id, '${monthLabel(r.year, r.month)} · ${r.branchName} · ${r.status.toLowerCase()}'),
                ],
                onChanged: (v) {
                  setState(() => _runId = v);
                  _loadPreview();
                },
              ),
              const SizedBox(height: 12),
              for (final (kind, label, desc) in _runReports)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: _kind == kind ? PayColors.indigo50 : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: _kind == kind ? PayColors.indigo200 : PayColors.gray100),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() => _kind = kind);
                        _loadPreview();
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(
                          children: [
                            const Icon(Icons.table_chart_outlined, size: 18, color: PayColors.indigo500),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label,
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                                  Text(desc, style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(foregroundColor: PayColors.indigo600),
                              onPressed: _runId == null || (kind == 'journal' && run?.status == 'CALCULATED')
                                  ? null
                                  : () => _download(kind),
                              icon: const Icon(Icons.download_outlined, size: 16),
                              label: Text(kind == 'journal' ? 'CSV' : 'Excel',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_preview != null && _preview!.rows.isNotEmpty) ...[
                const SizedBox(height: 4),
                _PreviewTable(table: _preview!),
              ],
              if (_kind == 'journal')
                const Text(
                  'Account codes are set in Payroll › Settings. The journal is available once the month is approved.',
                  style: TextStyle(fontSize: 12, color: PayColors.gray500),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _ytdCard(),
          const SizedBox(height: 16),
          _PriorPayrollCard(
            key: ValueKey('prior-$_year-$_priorKey'),
            year: _year,
            onChanged: () {
              setState(() => _priorKey++);
              _loadYtd();
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _ytdCard() {
    final y = _ytd;
    return PayCard(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Year to date', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
            ),
            SizedBox(
              width: 110,
              child: DropdownButtonFormField<int>(
                value: _year,
                isExpanded: true,
                decoration: fieldDecoration(),
                items: [for (final yr in [_thisYear, _thisYear - 1, _thisYear - 2]) DropdownMenuItem(value: yr, child: Text('$yr'))],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _year = v;
                    _ytd = null;
                  });
                  _loadYtd();
                },
              ),
            ),
            const SizedBox(width: 8),
            payButton('Excel', icon: Icons.download_outlined, outlined: true, onPressed: () async {
              try {
                await payrollService.downloadYearToDate(_year);
              } catch (e) {
                if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
              }
            }),
          ],
        ),
        const SizedBox(height: 12),
        if (y == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Loading...', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: PayColors.gray400)),
          )
        else if (y.months.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text('No approved payroll in $_year yet.',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
          )
        else ...[
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
            child: DividedList(children: [
              for (final m in y.months)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(monthLabel(_year, m.month),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                          ),
                          Text(fmtMoney(m.net),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                        ],
                      ),
                      Text(
                        '${m.employees} employees · gross ${fmtMoney(m.gross)} · deductions ${fmtMoney(m.deductions)} · '
                        'employer social ins. ${fmtMoney(m.employer)}',
                        style: const TextStyle(fontSize: 12, color: PayColors.gray500),
                      ),
                    ],
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('${y.employeeRows} employees paid in $_year. Download Excel for the per-employee totals.',
              style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
        ],
      ],
    );
  }
}

/// A report table that scrolls sideways; money columns are right-aligned.
class _PreviewTable extends StatelessWidget {
  const _PreviewTable({required this.table});

  final ReportTable table;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 420),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 40,
              columnSpacing: 18,
              headingRowColor: const WidgetStatePropertyAll(PayColors.gray50),
              headingTextStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: PayColors.gray500),
              columns: [for (final h in table.headers) DataColumn(label: Text(h.toUpperCase()))],
              rows: [
                for (final row in table.rows)
                  DataRow(
                    color: row.contains('TOTAL') ? const WidgetStatePropertyAll(PayColors.gray50) : null,
                    cells: [
                      for (var j = 0; j < table.headers.length; j++)
                        DataCell(
                          Align(
                            alignment: j < row.length && _money.hasMatch(row[j]) ? Alignment.centerRight : Alignment.centerLeft,
                            child: Text(
                              j >= row.length ? '' : (_money.hasMatch(row[j]) ? fmtMoney(row[j]) : row[j]),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: row.contains('TOTAL') ? FontWeight.w700 : FontWeight.w400,
                                color: PayColors.gray800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Prior payroll ───────────────────────────────────────────────────────────

class _PriorPayrollCard extends StatefulWidget {
  const _PriorPayrollCard({super.key, required this.year, required this.onChanged});

  final int year;
  final VoidCallback onChanged;

  @override
  State<_PriorPayrollCard> createState() => _PriorPayrollCardState();
}

class _PriorPayrollCardState extends State<_PriorPayrollCard> {
  List<PriorPayrollRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await payrollService.listPrior(widget.year);
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  Future<void> _import() async {
    await showImportSheet(
      context,
      title: 'Import prior payroll',
      help: const [
        'One row per employee and month: Month (YYYY-MM), Gross, Deductions, Net and the social insurance shares. '
            'Net must equal gross minus deductions.',
        'Months already paid by a payroll here are refused. Uploading the same month again replaces it.',
      ],
      onTemplate: payrollService.downloadPriorTemplate,
      onUpload: (path, name) async {
        final saved = await payrollService.importPrior(path, name);
        widget.onChanged();
        return '$saved months imported';
      },
    );
  }

  Future<void> _delete(PriorPayrollRow r) async {
    if (!await confirmDialog(context, 'Delete this imported month?', confirm: 'Delete', danger: true)) return;
    try {
      await payrollService.deletePrior(r.id);
      widget.onChanged();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<double>(0, (s, r) => s + amountOf(r.gross));
    return PayCard(
      children: [
        Row(
          children: [
            const Icon(Icons.history, size: 16, color: PayColors.indigo500),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Prior payroll ${widget.year}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        const Text(
          'Started using payroll here in the middle of the year? Import the months paid before, so year-to-date reports '
          'and employee totals are complete.',
          style: TextStyle(fontSize: 12, color: PayColors.gray500),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: payButton('Import from Excel', icon: Icons.upload_outlined, outlined: true, onPressed: _import),
        ),
        const SizedBox(height: 10),
        if (_rows.isEmpty)
          Text('Nothing imported for ${widget.year}.', style: const TextStyle(fontSize: 14, color: PayColors.gray400))
        else ...[
          Text('${_rows.length} employee-months imported · gross ${fmtMoney(total)}',
              style: const TextStyle(fontSize: 13, color: PayColors.gray600)),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 280),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _rows.length,
              separatorBuilder: (context, i) => const Divider(height: 1, color: PayColors.gray100),
              itemBuilder: (context, i) {
                final r = _rows[i];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: r.employeeName,
                            style: const TextStyle(fontSize: 13.5, color: PayColors.gray800),
                            children: [
                              TextSpan(
                                text: '  #${r.employeeCode}',
                                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500),
                              ),
                              TextSpan(text: ' · ${monthLabel(r.year, r.month)}'),
                            ],
                          ),
                        ),
                      ),
                      Text('net ${fmtMoney(r.net)}', style: const TextStyle(fontSize: 13, color: PayColors.gray700)),
                      IconButton(
                        tooltip: 'Delete',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _delete(r),
                        icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
