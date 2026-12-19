// Port of features/employee/payslips/MySalaryPage.tsx (/portal/salary): the
// employee's current salary, what they were paid this year and their social
// insurance contributions.
//
// Compact layout:
//   Header (one line): icon · My Salary · subtitle
//   Wide: [Salary structure | Year so far] side by side; phones: stacked
//   Month by month: table on wide screens (Month · Gross · Deductions · [Social] · Net), two-line rows on phones

import 'package:flutter/material.dart';

import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray800 = Color(0xFF1F2937);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const indigo900 = Color(0xFF312E81);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const violet50 = Color(0xFFF5F3FF);
  static const violet600 = Color(0xFF7C3AED);
}

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);
const _title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900);
const _group = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: _K.gray400);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);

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
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final twoCol = constraints.maxWidth >= 860;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(phone ? 12 : 20),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(d, phone),
                      const SizedBox(height: 12),
                      if (d == null)
                        _error != null
                            ? Container(
                                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                                decoration: BoxDecoration(
                                  color: _K.red50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _K.red200),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.error_outline_rounded, size: 16, color: _K.red700),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(_error!,
                                            style: const TextStyle(fontSize: 12.5, color: _K.red700))),
                                    TextButton(
                                      style: TextButton.styleFrom(foregroundColor: _K.red700),
                                      onPressed: () {
                                        setState(() => _error = null);
                                        _load();
                                      },
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              )
                            : const LinearProgressIndicator(
                                minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
                      else ...[
                        if (twoCol)
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 3, child: _structureCard(d)),
                                const SizedBox(width: 12),
                                Expanded(flex: 2, child: _yearCard(d)),
                              ],
                            ),
                          )
                        else ...[
                          _structureCard(d),
                          const SizedBox(height: 12),
                          _yearCard(d),
                        ],
                        const SizedBox(height: 12),
                        _monthsCard(d, wide: !phone),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _header(MySalary? d, bool phone) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _K.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.indigo100),
          ),
          child: const Icon(Icons.payments_outlined, size: 18, color: _K.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('My Salary',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: _K.gray900)),
              ),
              Text(
                d == null
                    ? 'Your current salary and what you were paid this year.'
                    : 'Your current salary and what you were paid in ${d.year}.',
                style: const TextStyle(fontSize: 11.5, color: _K.gray500),
              ),
            ],
          ),
        ),
      ],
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
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              const Expanded(child: Text('Salary structure', style: _title)),
              if (d.effectiveFrom != null)
                Text('Since ${fmtDay(d.effectiveFrom)}', style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
            ],
          ),
        ),
        if (d.lines.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Text('No salary is set yet.', style: TextStyle(fontSize: 12.5, color: _K.gray500)),
          )
        else ...[
          for (final kind in titles.keys)
            if (d.lines.any((l) => l.kind == kind)) ...[
              Container(
                width: double.infinity,
                color: _K.gray50,
                padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
                child: Text(titles[kind]!.toUpperCase(), style: _group),
              ),
              for (final (i, l) in d.lines.where((l) => l.kind == kind).indexed) ...[
                if (i > 0) _divider,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.name, style: const TextStyle(fontSize: 13, color: _K.gray800))),
                      Text(
                        '${kind == 'DEDUCTION' ? '−' : ''}${fmtMoney(l.amount, d.currency)}',
                        style: TextStyle(
                            fontSize: 13,
                            color: kind == 'DEDUCTION' ? _K.red600 : _K.gray900,
                            fontFeatures: _tabular),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              color: _K.indigo50,
              border: Border(top: BorderSide(color: _K.indigo100)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Monthly salary',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.indigo900)),
                ),
                Text(fmtMoney(d.monthlyNet, d.currency),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: _K.indigo700, fontFeatures: _tabular)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: Text(
              "Each month's payslip can differ: unpaid days, overtime, bonuses and social insurance are worked out by payroll.",
              style: TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500),
            ),
          ),
        ],
      ],
    );
  }

  Widget _yearCard(MySalary d) {
    Widget line(String label, String? value, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: _K.gray600))),
              Text(fmtMoney(value, d.currency),
                  style: TextStyle(
                      fontSize: strong ? 14 : 13,
                      fontWeight: FontWeight.w700,
                      color: strong ? _K.indigo700 : _K.gray900,
                      fontFeatures: _tabular)),
            ],
          ),
        );
    Widget group(String t) => Container(
          width: double.infinity,
          color: _K.gray50,
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
          child: Text(t, style: _group),
        );
    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Text('${d.year} so far', style: _title),
        ),
        line('Earned (gross)', d.totals['gross']),
        line('Deductions', d.totals['deductions']),
        line('Paid to you (net)', d.totals['net'], strong: true),
        if (_hasSocial(d)) ...[
          group('SOCIAL INSURANCE / PENSION'),
          line('Your share', d.totals['social_employee']),
          line("Employer's share", d.totals['social_employer']),
        ],
        if (d.leaveBalance != null) ...[
          group('LEAVE'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                const Expanded(
                    child: Text('Annual leave balance', style: TextStyle(fontSize: 13, color: _K.gray600))),
                Text('${fmtDays(d.leaveBalance)} days',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: _K.gray900, fontFeatures: _tabular)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _monthsCard(MySalary d, {required bool wide}) {
    final social = _hasSocial(d);
    const num = TextStyle(fontSize: 12.5, color: _K.gray600, fontFeatures: _tabular);

    Widget tags(bool offCycle, bool prior) => Wrap(
          spacing: 4,
          children: [
            if (offCycle) const _Tag('EXTRA PAYMENT', _K.violet50, _K.violet600),
            if (prior) const _Tag('EARLIER SYSTEM', _K.gray100, _K.gray500),
          ],
        );

    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Text.rich(TextSpan(
            text: 'Month by month',
            style: _title,
            children: [
              if (d.months.isNotEmpty)
                TextSpan(
                    text: '  ${d.months.length}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray400)),
            ],
          )),
        ),
        if (d.months.isEmpty) ...[
          _divider,
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('No payslips this year yet.', style: TextStyle(fontSize: 12.5, color: _K.gray500)),
          ),
        ] else ...[
          if (wide)
            Container(
              color: _K.gray50,
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Row(
                children: [
                  const Expanded(child: Text('Month', style: _head)),
                  const SizedBox(width: 110, child: Text('Gross', textAlign: TextAlign.right, style: _head)),
                  const SizedBox(width: 110, child: Text('Deductions', textAlign: TextAlign.right, style: _head)),
                  if (social)
                    const SizedBox(
                        width: 150, child: Text('Social (you / employer)', textAlign: TextAlign.right, style: _head)),
                  const SizedBox(width: 120, child: Text('Net', textAlign: TextAlign.right, style: _head)),
                ],
              ),
            )
          else
            _divider,
          for (final (i, m) in d.months.indexed) ...[
            if (i > 0) _divider,
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: wide
                  ? Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Text(monthLabel(d.year, m.month),
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
                              const SizedBox(width: 6),
                              Flexible(child: tags(m.offCycle, m.prior)),
                            ],
                          ),
                        ),
                        SizedBox(width: 110, child: Text(fmtMoney(m.gross), textAlign: TextAlign.right, style: num)),
                        SizedBox(
                          width: 110,
                          child: Text(
                            amountOf(m.deductions) != 0 ? '−${fmtMoney(m.deductions)}' : '—',
                            textAlign: TextAlign.right,
                            style: num,
                          ),
                        ),
                        if (social)
                          SizedBox(
                            width: 150,
                            child: Text('${fmtMoney(m.socialEmployee)} / ${fmtMoney(m.socialEmployer)}',
                                textAlign: TextAlign.right, style: num),
                          ),
                        SizedBox(
                          width: 120,
                          child: Text(fmtMoney(m.net),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _K.gray900,
                                  fontFeatures: _tabular)),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(monthLabel(d.year, m.month),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
                            const SizedBox(width: 6),
                            Expanded(child: tags(m.offCycle, m.prior)),
                            Text(fmtMoney(m.net),
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _K.gray900,
                                    fontFeatures: _tabular)),
                          ],
                        ),
                        Text(
                          [
                            'Gross ${fmtMoney(m.gross)}',
                            amountOf(m.deductions) != 0 ? 'Deductions −${fmtMoney(m.deductions)}' : 'No deductions',
                            if (social) 'Social ${fmtMoney(m.socialEmployee)} / ${fmtMoney(m.socialEmployer)}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _tabular),
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.bg, this.fg);

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(text, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: fg)),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
