// Port of features/admin/payroll/GratuityPage.tsx (/admin/payroll/gratuity):
// the end-of-service gratuity each employee has earned, if the employer ended
// the contract on the chosen date.
//
// Compact layout:
//   Header (one line): icon · Gratuity · subtitle
//   Payroll nav
//   Summary card: total liability | rule in use (one line each)
//   Filter row: search · As of date
//   List: wide = table (Employee · Joined · Years · Base · Days · Gratuity); phones = two-line rows

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class PayrollGratuityPage extends StatefulWidget {
  const PayrollGratuityPage({super.key});

  @override
  State<PayrollGratuityPage> createState() => _PayrollGratuityPageState();
}

class _PayrollGratuityPageState extends State<PayrollGratuityPage> {
  String _asOf = dateKey(DateTime.now());
  GratuityReport? _data;
  String _search = '';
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
      final d = await payrollService.gratuity(_asOf);
      if (mounted && id == _loadId) setState(() => _data = d);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load gratuity'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  String _ruleText(GratuityRule rule) {
    final parts = [
      for (final t in rule.tiers)
        '${fmtDays(t.days)} days per year${t.upToYears != null ? ' up to ${fmtDays(t.upToYears)} years' : ' after that'}',
    ];
    return '${parts.join(' · ')} · from ${fmtDays(rule.minYears)} year(s) of service'
        '${rule.capMonths != null ? ' · capped at ${fmtDays(rule.capMonths)} months of pay' : ''}';
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_asOf) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() => _asOf = dateKey(picked));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final q = _search.toLowerCase();
    final rows = [
      for (final r in d?.rows ?? const <GratuityRow>[])
        if (q.isEmpty || '${r.employeeName} ${r.employeeCode}'.toLowerCase().contains(q)) r,
    ];
    final asOf = DateTime.tryParse(_asOf);

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          final phone = constraints.maxWidth < 640;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              _Header(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Gratuity',
                subtitle: 'End-of-service gratuity each employee has earned, if the employer ended the contract on this date.',
                wide: !phone,
              ),
              const SizedBox(height: 10),
              const PayrollNav(current: '/admin/payroll/gratuity'),
              const SizedBox(height: 12),

              // Summary
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: phone ? 160 : 220,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          color: PayColors.indigo50,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('TOTAL GRATUITY LIABILITY',
                                  style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1,
                                      color: PayColors.indigo500)),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(d == null ? '–' : fmtMoney(d.total, d.currency),
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: PayColors.indigo700,
                                        fontFeatures: _tabular)),
                              ),
                              Text('${d?.rows.length ?? 0} employees',
                                  style: const TextStyle(fontSize: 11, color: PayColors.indigo500)),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('Rule in use',
                                    style: TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                                Text(
                                  d?.rule != null ? _ruleText(d!.rule!) : '—',
                                  style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray600),
                                ),
                                const Text('Change it in Payroll › Settings. Unpaid leave is not counted as service.',
                                    style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Filters
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v.trim()),
                        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
                        decoration: fieldDecoration(
                          hint: 'Search employee...',
                          prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
                        ).copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'As of date',
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PayColors.gray800,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: PayColors.gray200),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: _pickDate,
                      icon: const Icon(Icons.event_outlined, size: 16, color: PayColors.gray500),
                      label: Text(asOf == null
                          ? 'As of'
                          : 'As of ${asOf.day} ${_months[asOf.month - 1]}${phone ? '' : ' ${asOf.year}'}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // List
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
                  if (wide && rows.isNotEmpty) ...[
                    Container(
                      color: PayColors.gray50,
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: const Row(
                        children: [
                          Expanded(flex: 4, child: Text('Employee', style: _head)),
                          Expanded(flex: 2, child: Text('Joined', style: _head)),
                          SizedBox(width: 64, child: Text('Years', textAlign: TextAlign.right, style: _head)),
                          SizedBox(width: 110, child: Text('Base', textAlign: TextAlign.right, style: _head)),
                          SizedBox(width: 64, child: Text('Days', textAlign: TextAlign.right, style: _head)),
                          SizedBox(width: 140, child: Text('Gratuity', textAlign: TextAlign.right, style: _head)),
                        ],
                      ),
                    ),
                    _divider,
                  ],
                  DividedList(
                    empty: _loading ? 'Loading...' : 'No employees.',
                    children: [for (final r in rows) wide ? _tableRow(r) : _row(r)],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _employee(GratuityRow r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.employeeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
          Text('#${r.employeeCode} · ${r.departmentName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
        ],
      );

  Widget _amount(GratuityRow r) {
    final has = amountOf(r.amount) != 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(has ? fmtMoney(r.amount) : (r.note.isNotEmpty ? r.note : '—'),
            textAlign: TextAlign.right,
            style: TextStyle(
                fontSize: has ? 13.5 : 11.5,
                fontWeight: has ? FontWeight.w700 : FontWeight.w400,
                color: has ? PayColors.gray900 : PayColors.gray500,
                fontFeatures: _tabular)),
        if (r.capped) const Text('capped', style: TextStyle(fontSize: 10, color: PayColors.amber700)),
        if (r.unpaidDays > 0)
          Text('${r.unpaidDays} unpaid days excluded',
              style: const TextStyle(fontSize: 10.5, color: PayColors.gray500)),
      ],
    );
  }

  Widget _tableRow(GratuityRow r) {
    const num = TextStyle(fontSize: 12.5, color: PayColors.gray700, fontFeatures: _tabular);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Row(
        children: [
          Expanded(flex: 4, child: _employee(r)),
          Expanded(
            flex: 2,
            child: r.dateOfJoining.isEmpty
                ? const Text('not set', style: TextStyle(fontSize: 12.5, color: PayColors.amber700))
                : Text(fmtDay(r.dateOfJoining), style: num),
          ),
          SizedBox(width: 64, child: Text(fmtDays(r.years), textAlign: TextAlign.right, style: num)),
          SizedBox(width: 110, child: Text(fmtMoney(r.base), textAlign: TextAlign.right, style: num)),
          SizedBox(
              width: 64,
              child: Text(r.days != 0 ? fmtDays(r.days) : '—', textAlign: TextAlign.right, style: num)),
          SizedBox(width: 140, child: _amount(r)),
        ],
      ),
    );
  }

  Widget _row(GratuityRow r) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _employee(r),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 11.5, color: PayColors.gray600),
                    children: [
                      const TextSpan(text: 'Joined '),
                      r.dateOfJoining.isEmpty
                          ? const TextSpan(text: 'not set', style: TextStyle(color: PayColors.amber700))
                          : TextSpan(text: fmtDay(r.dateOfJoining)),
                      TextSpan(
                          text:
                              ' · ${fmtDays(r.years)} yrs · base ${fmtMoney(r.base)} · ${r.days != 0 ? fmtDays(r.days) : '—'} days'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _amount(r),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.icon, required this.title, required this.subtitle, required this.wide});

  final IconData icon;
  final String title;
  final String subtitle;
  final bool wide;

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
          child: Icon(icon, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title,
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              Text(subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
            ],
          ),
        ),
      ],
    );
  }
}
