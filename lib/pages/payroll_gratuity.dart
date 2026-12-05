// Port of features/admin/payroll/GratuityPage.tsx (/admin/payroll/gratuity):
// the end-of-service gratuity each employee has earned, if the employer ended
// the contract on the chosen date.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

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

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final q = _search.toLowerCase();
    final rows = [
      for (final r in d?.rows ?? const <GratuityRow>[])
        if (q.isEmpty || '${r.employeeName} ${r.employeeCode}'.toLowerCase().contains(q)) r,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
          children: [
            const PayPageHeader(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Gratuity',
              subtitle: 'End-of-service gratuity each employee has earned, if the employer ended the contract on this date.',
            ),
            const SizedBox(height: 16),
            const PayrollNav(current: '/admin/payroll/gratuity'),
            const SizedBox(height: 16),
            PayCard(
              color: PayColors.indigo50,
              children: [
                const Text('TOTAL GRATUITY LIABILITY',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1, color: PayColors.indigo500)),
                const SizedBox(height: 2),
                Text(d == null ? '–' : fmtMoney(d.total, d.currency),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: PayColors.indigo700)),
              ],
            ),
            if (d?.rule != null) ...[
              const SizedBox(height: 12),
              PayCard(
                children: [
                  const Text('Rule in use', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                  const SizedBox(height: 4),
                  Text(_ruleText(d!.rule!), style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
                  const SizedBox(height: 4),
                  const Text('Change it in Payroll › Settings. Unpaid leave is not counted as service.',
                      style: TextStyle(fontSize: 12, color: PayColors.gray600)),
                ],
              ),
            ],
            const SizedBox(height: 12),
            PayCard(
              padding: const EdgeInsets.all(12),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _search = v.trim()),
                  style: const TextStyle(fontSize: 14, color: PayColors.gray900),
                  decoration: fieldDecoration(
                    hint: 'Search employee...',
                    prefixIcon: const Icon(Icons.search, size: 18, color: PayColors.gray400),
                  ),
                ),
                const SizedBox(height: 8),
                DateField(
                  label: 'As of',
                  value: _asOf,
                  clearable: false,
                  onChanged: (v) {
                    setState(() => _asOf = v);
                    _load();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading && rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                DividedList(
                  empty: _loading ? 'Loading...' : 'No employees.',
                  children: [for (final r in rows) _row(r)],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(GratuityRow r) {
    final has = amountOf(r.amount) != 0;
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
                    Text('#${r.employeeCode} · ${r.departmentName}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(has ? fmtMoney(r.amount) : (r.note.isNotEmpty ? r.note : '—'),
                      style: TextStyle(
                          fontSize: has ? 14 : 12,
                          fontWeight: has ? FontWeight.w700 : FontWeight.w400,
                          color: has ? PayColors.gray900 : PayColors.gray500)),
                  if (r.capped)
                    const Text('capped', style: TextStyle(fontSize: 10, color: PayColors.amber700)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12, color: PayColors.gray600),
              children: [
                const TextSpan(text: 'Joined '),
                r.dateOfJoining.isEmpty
                    ? const TextSpan(text: 'not set', style: TextStyle(color: PayColors.amber700))
                    : TextSpan(text: fmtDay(r.dateOfJoining)),
                TextSpan(text: ' · ${fmtDays(r.years)} yrs · base ${fmtMoney(r.base)} · ${r.days != 0 ? fmtDays(r.days) : '—'} days'),
              ],
            ),
          ),
          if (r.unpaidDays > 0)
            Text('${r.unpaidDays} unpaid days excluded', style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
        ],
      ),
    );
  }
}
