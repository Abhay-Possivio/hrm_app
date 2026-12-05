// Port of features/employee/payslips/MySalaryPage.tsx (/portal/salary): the
// employee's current salary, what they were paid this year and their social
// insurance contributions.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray800 = Color(0xFF1F2937);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo700 = Color(0xFF4338CA);
  static const indigo900 = Color(0xFF312E81);
  static const red600 = Color(0xFFDC2626);
  static const violet600 = Color(0xFF7C3AED);
}

class MySalaryPage extends StatefulWidget {
  const MySalaryPage({super.key});

  @override
  State<MySalaryPage> createState() => _MySalaryPageState();
}

class _MySalaryPageState extends State<MySalaryPage> {
  MySalary? _d;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await payrollService.mySalary();
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (!mounted) return;
      final message = apiError(e, 'Could not load your salary');
      setState(() => _error = message);
      showToast(context, message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 24 : 16),
          children: [
            const Row(
              children: [
                Icon(Icons.payments_outlined, size: 26, color: _K.indigo500),
                SizedBox(width: 10),
                Expanded(
                  child: Text('My Salary',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: _K.gray900)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              d == null
                  ? 'Your current salary and what you were paid this year.'
                  : 'Your current salary and what you were paid in ${d.year}.',
              style: const TextStyle(fontSize: 13, color: _K.gray500),
            ),
            const SizedBox(height: 20),
            if (d == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Text(_error ?? 'Loading...',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: _K.gray400)),
              )
            else ...[
              _structureCard(d),
              const SizedBox(height: 16),
              _yearCard(d),
              const SizedBox(height: 16),
              _monthsCard(d),
            ],
          ],
        ),
      ),
    );
  }

  bool _hasSocial(MySalary d) =>
      amountOf(d.totals['social_employee']) > 0 || amountOf(d.totals['social_employer']) > 0;

  Widget _structureCard(MySalary d) {
    const titles = {
      'EARNING': 'Earnings',
      'DEDUCTION': 'Monthly deductions',
      'BENEFIT': 'Paid by your employer for you',
    };
    return _Card(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Salary structure',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
            ),
            if (d.effectiveFrom != null)
              Text('Since ${fmtDay(d.effectiveFrom)}', style: const TextStyle(fontSize: 12, color: _K.gray500)),
          ],
        ),
        const SizedBox(height: 12),
        if (d.lines.isEmpty)
          const Text('No salary is set yet.', style: TextStyle(fontSize: 14, color: _K.gray400))
        else ...[
          for (final kind in titles.keys)
            if (d.lines.any((l) => l.kind == kind)) ...[
              Text(titles[kind]!.toUpperCase(),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.gray400)),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _K.gray100),
                ),
                child: Column(
                  children: [
                    for (final (i, l) in d.lines.where((l) => l.kind == kind).indexed) ...[
                      if (i > 0) const Divider(height: 1, color: _K.gray100),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(child: Text(l.name, style: const TextStyle(fontSize: 14, color: _K.gray800))),
                            Text(
                              '${kind == 'DEDUCTION' ? '−' : ''}${fmtMoney(l.amount, d.currency)}',
                              style: TextStyle(fontSize: 14, color: kind == 'DEDUCTION' ? _K.red600 : _K.gray900),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: _K.indigo50, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Monthly salary',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.indigo900)),
                ),
                Text(fmtMoney(d.monthlyNet, d.currency),
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: _K.indigo700)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Each month's payslip can differ: unpaid days, overtime, bonuses and social insurance are worked out by payroll.",
            style: TextStyle(fontSize: 12, color: _K.gray500),
          ),
        ],
      ],
    );
  }

  Widget _yearCard(MySalary d) {
    Widget line(String label, String? value) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: _K.gray600))),
              Text(fmtMoney(value, d.currency),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
            ],
          ),
        );
    return _Card(
      children: [
        Text('${d.year} so far', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
        const SizedBox(height: 12),
        line('Earned (gross)', d.totals['gross']),
        line('Deductions', d.totals['deductions']),
        line('Paid to you (net)', d.totals['net']),
        if (_hasSocial(d)) ...[
          const Divider(height: 16, color: _K.gray100),
          const Text('SOCIAL INSURANCE / PENSION',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.gray400)),
          const SizedBox(height: 8),
          line('Your share', d.totals['social_employee']),
          line("Employer's share", d.totals['social_employer']),
        ],
        if (d.leaveBalance != null) ...[
          const Divider(height: 16, color: _K.gray100),
          Row(
            children: [
              const Expanded(child: Text('Annual leave balance', style: TextStyle(fontSize: 14, color: _K.gray600))),
              Text('${fmtDays(d.leaveBalance)} days',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _monthsCard(MySalary d) {
    final social = _hasSocial(d);
    return _Card(
      padding: EdgeInsets.zero,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('Month by month', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
        ),
        if (d.months.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text('No payslips this year yet.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: _K.gray400)),
          )
        else
          for (final (i, m) in d.months.indexed) ...[
            if (i > 0) const Divider(height: 1, color: _K.gray100),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: monthLabel(d.year, m.month),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.gray900),
                            children: [
                              if (m.offCycle)
                                const TextSpan(
                                  text: '  EXTRA PAYMENT',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _K.violet600),
                                ),
                              if (m.prior)
                                const TextSpan(
                                  text: '  EARLIER SYSTEM',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _K.gray500),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Text(fmtMoney(m.net),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      'Gross ${fmtMoney(m.gross)}',
                      amountOf(m.deductions) != 0 ? 'Deductions −${fmtMoney(m.deductions)}' : 'No deductions',
                      if (social) 'Social ${fmtMoney(m.socialEmployee)} / ${fmtMoney(m.socialEmployer)}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: _K.gray500),
                  ),
                ],
              ),
            ),
          ],
        const SizedBox(height: 6),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding = const EdgeInsets.all(16)});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
