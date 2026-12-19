// Ports of features/admin/payroll/PayrollReportsPage.tsx and PriorPayrollCard.tsx
// (/admin/payroll/reports): reports for one month's run, totals for the year
// (approved and paid payroll only), and pay processed before this system.
//
// Compact layout:
//   Header (one line) · Payroll nav
//   Month reports: title | month picker · 2×2 report tiles with Excel / CSV · preview table
//   Year to date: title | year · Excel · table (Month · Employees · Gross · Deductions · Employer social · Net)
//   Prior payroll: title + note | Import · compact list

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

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);
const _title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

InputDecoration _dense() => fieldDecoration().copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    );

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
      builder: (context, constraints) {
        final phone = constraints.maxWidth < 640;
        final wide = constraints.maxWidth >= 820;
        final pad = pagePadding(constraints.maxWidth);
        final inner = constraints.maxWidth - pad * 2;

        final runSelect = Semantics(
          label: 'Payroll month',
          child: DropdownButtonFormField<int>(
            value: _runId,
            isExpanded: true,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
            hint: const Text('No calculated payroll yet', style: TextStyle(fontSize: 13, color: PayColors.gray400)),
            decoration: _dense(),
            style: const TextStyle(fontSize: 13, color: PayColors.gray900),
            items: [
              for (final r in _runs)
                DropdownMenuItem(
                  value: r.id,
                  child: Text('${monthLabel(r.year, r.month)} · ${r.branchName} · ${r.status.toLowerCase()}',
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              setState(() => _runId = v);
              _loadPreview();
            },
          ),
        );

        Widget tile((String, String, String) rep) {
          final (kind, label, desc) = rep;
          final selected = _kind == kind;
          final shape = RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: selected ? PayColors.indigo200 : PayColors.gray100),
          );
          return Material(
            color: selected ? PayColors.indigo50 : Colors.white,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: () {
                setState(() => _kind = kind);
                _loadPreview();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 2, 7),
                child: Row(
                  children: [
                    Icon(Icons.table_chart_outlined, size: 16, color: selected ? PayColors.indigo600 : PayColors.indigo500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                          Text(desc,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: PayColors.indigo600,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: _runId == null || (kind == 'journal' && run?.status == 'CALCULATED')
                          ? null
                          : () => _download(kind),
                      icon: const Icon(Icons.download_outlined, size: 15),
                      label: Text(kind == 'journal' ? 'CSV' : 'Excel'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            Row(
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
                        child: Text('Payroll reports',
                            style: TextStyle(
                                fontSize: phone ? 17 : 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: PayColors.gray900)),
                      ),
                      const Text('Reports for one month, and totals for the year (approved and paid payroll only).',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const PayrollNav(current: '/admin/payroll/reports'),
            const SizedBox(height: 12),

            // Month reports
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: phone
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [const Text('Month reports', style: _title), const SizedBox(height: 8), runSelect],
                        )
                      : Row(
                          children: [
                            const Expanded(child: Text('Month reports', style: _title)),
                            SizedBox(width: 340, child: runSelect),
                          ],
                        ),
                ),
                _divider,
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final rep in _runReports)
                        SizedBox(width: wide ? (inner - 20 - 8) / 2 : inner - 20, child: tile(rep)),
                    ],
                  ),
                ),
                if (_kind == 'journal')
                  const Padding(
                    padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
                    child: Text(
                      'Account codes are set in Payroll › Settings. The journal is available once the month is approved.',
                      style: TextStyle(fontSize: 11.5, color: PayColors.gray500),
                    ),
                  ),
                if (_preview != null && _preview!.rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: _PreviewTable(table: _preview!),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _ytdCard(phone),
            const SizedBox(height: 12),
            _PriorPayrollCard(
              key: ValueKey('prior-$_year-$_priorKey'),
              year: _year,
              onChanged: () {
                setState(() => _priorKey++);
                _loadYtd();
              },
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  Widget _ytdCard(bool phone) {
    final y = _ytd;
    const num = TextStyle(fontSize: 12.5, color: PayColors.gray600, fontFeatures: _tabular);
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: Row(
            children: [
              const Expanded(child: Text('Year to date', style: _title)),
              SizedBox(
                width: 96,
                child: Semantics(
                  label: 'Year',
                  child: DropdownButtonFormField<int>(
                    value: _year,
                    isExpanded: true,
                    isDense: true,
                    borderRadius: BorderRadius.circular(10),
                    icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
                    decoration: _dense(),
                    style: const TextStyle(fontSize: 13, color: PayColors.gray900),
                    items: [
                      for (final yr in [_thisYear, _thisYear - 1, _thisYear - 2])
                        DropdownMenuItem(value: yr, child: Text('$yr'))
                    ],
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
              ),
              const SizedBox(width: 6),
              payButton('Excel', icon: Icons.download_outlined, outlined: true, onPressed: () async {
                try {
                  await payrollService.downloadYearToDate(_year);
                } catch (e) {
                  if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
                }
              }),
            ],
          ),
        ),
        if (y == null)
          const LinearProgressIndicator(minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
        else
          _divider,
        if (y == null)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('Loading...', style: TextStyle(fontSize: 12.5, color: PayColors.gray500)),
          )
        else if (y.months.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text('No approved payroll in $_year yet.',
                style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
          )
        else ...[
          if (!phone)
            Container(
              color: PayColors.gray50,
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: const Row(
                children: [
                  Expanded(child: Text('Month', style: _head)),
                  SizedBox(width: 80, child: Text('Employees', textAlign: TextAlign.right, style: _head)),
                  SizedBox(width: 110, child: Text('Gross', textAlign: TextAlign.right, style: _head)),
                  SizedBox(width: 110, child: Text('Deductions', textAlign: TextAlign.right, style: _head)),
                  SizedBox(width: 120, child: Text('Employer social ins.', textAlign: TextAlign.right, style: _head)),
                  SizedBox(width: 110, child: Text('Net', textAlign: TextAlign.right, style: _head)),
                ],
              ),
            ),
          DividedList(children: [
            for (final m in y.months)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
                child: phone
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(monthLabel(_year, m.month),
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                              ),
                              Text(fmtMoney(m.net),
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: PayColors.gray900,
                                      fontFeatures: _tabular)),
                            ],
                          ),
                          Text(
                            '${m.employees} employees · gross ${fmtMoney(m.gross)} · deductions ${fmtMoney(m.deductions)} · '
                            'employer social ins. ${fmtMoney(m.employer)}',
                            style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(monthLabel(_year, m.month),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                          ),
                          SizedBox(width: 80, child: Text('${m.employees}', textAlign: TextAlign.right, style: num)),
                          SizedBox(width: 110, child: Text(fmtMoney(m.gross), textAlign: TextAlign.right, style: num)),
                          SizedBox(width: 110, child: Text(fmtMoney(m.deductions), textAlign: TextAlign.right, style: num)),
                          SizedBox(width: 120, child: Text(fmtMoney(m.employer), textAlign: TextAlign.right, style: num)),
                          SizedBox(
                            width: 110,
                            child: Text(fmtMoney(m.net),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: PayColors.gray900,
                                    fontFeatures: _tabular)),
                          ),
                        ],
                      ),
              ),
          ]),
          _divider,
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: Text('${y.employeeRows} employees paid in $_year. Download Excel for the per-employee totals.',
                style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
          ),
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
      constraints: const BoxConstraints(maxHeight: 380),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 32,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 34,
              columnSpacing: 16,
              horizontalMargin: 12,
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
                                fontSize: 12.5,
                                fontFeatures: _tabular,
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
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.history, size: 15, color: PayColors.indigo500),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Prior payroll ${widget.year}', style: _title)),
                      ],
                    ),
                    const Text(
                      'Started using payroll here in the middle of the year? Import the months paid before, so year-to-date reports '
                      'and employee totals are complete.',
                      style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              payButton('Import from Excel', icon: Icons.upload_outlined, outlined: true, onPressed: _import),
            ],
          ),
        ),
        _divider,
        if (_rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text('Nothing imported for ${widget.year}.',
                style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
          )
        else ...[
          Container(
            color: PayColors.gray50,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Text('${_rows.length} employee-months imported · gross ${fmtMoney(total)}',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.gray600)),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _rows.length,
              separatorBuilder: (context, i) => _divider,
              itemBuilder: (context, i) {
                final r = _rows[i];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(14, 3, 6, 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: r.employeeName,
                            style: const TextStyle(fontSize: 12.5, color: PayColors.gray800),
                            children: [
                              TextSpan(
                                text: '  #${r.employeeCode}',
                                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500),
                              ),
                              TextSpan(text: ' · ${monthLabel(r.year, r.month)}'),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text('net ${fmtMoney(r.net)}',
                          style: const TextStyle(fontSize: 12.5, color: PayColors.gray700, fontFeatures: _tabular)),
                      IconButton(
                        tooltip: 'Delete',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _delete(r),
                        icon: const Icon(Icons.delete_outline, size: 17, color: PayColors.gray400),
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
