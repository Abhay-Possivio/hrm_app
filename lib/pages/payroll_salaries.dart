// Port of features/admin/payroll/PayrollSalariesPage.tsx (/admin/payroll/salaries):
// everyone's current salary and payment details. Tap an employee to change
// them on the employee's Salary tab.
//
// Compact layout:
//   Header (one line): icon · Salaries · subtitle
//   Filter row (one row on wide screens): search · branch · department · status
//   List: monthly total and head count, then wide = table (Employee · Monthly · Basic · Since · Leave · Payment); phones = two-line rows

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/dept_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

InputDecoration _dense({String? hint, Widget? prefixIcon}) =>
    fieldDecoration(hint: hint, prefixIcon: prefixIcon).copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );

class PayrollSalariesPage extends StatefulWidget {
  const PayrollSalariesPage({super.key});

  @override
  State<PayrollSalariesPage> createState() => _PayrollSalariesPageState();
}

class _PayrollSalariesPageState extends State<PayrollSalariesPage> {
  List<SalaryRow> _rows = const [];
  String _currency = '';
  bool _loading = true;
  int _loadId = 0;

  String _query = '';
  int? _branchId;
  int? _departmentId;
  String _status = '';
  Timer? _debounce;

  List<Branch> _branches = const [];
  List<Department> _departments = const [];

  @override
  void initState() {
    super.initState();
    branchService.fetchBranches().then((v) {
      if (mounted) setState(() => _branches = v);
    }).catchError((_) {});
    departmentService.fetchDepartments().then((v) {
      if (mounted) setState(() => _departments = v);
    }).catchError((_) {});
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final (currency, rows) = await payrollService.listAllSalaries(
        q: _query,
        branchId: _branchId,
        departmentId: _departmentId,
        status: _status,
      );
      if (!mounted || id != _loadId) return;
      setState(() {
        _currency = currency;
        _rows = rows;
      });
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load salaries'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(change);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.fold<double>(0, (s, r) => s + amountOf(r.monthly));
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pad = pagePadding(constraints.maxWidth);
          final wide = constraints.maxWidth >= 900;
          final phone = constraints.maxWidth < 640;

          final search = TextField(
            onChanged: (text) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), () {
                if (text.trim() != _query) _filter(() => _query = text.trim());
              });
            },
            style: const TextStyle(fontSize: 13, color: PayColors.gray900),
            decoration: _dense(
              hint: 'Search name or code...',
              prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
            ),
          );
          final branch = _select<int?>(_branchId, 'All branches',
              [(null, 'All branches'), for (final b in _branches) (b.id, b.name)], (v) => _filter(() => _branchId = v));
          final dept = _select<int?>(_departmentId, 'All departments',
              [(null, 'All departments'), for (final d in _departments) (d.id, d.name)],
              (v) => _filter(() => _departmentId = v));
          final status = _select<String>(
            _status,
            'Everyone',
            const [('', 'Everyone'), ('no_salary', 'No salary set'), ('no_bank', 'Bank details missing or wrong')],
            (v) => _filter(() => _status = v ?? ''),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              _Header(
                wide: !phone,
                summary: const Text(
                  'Current salary and bank details of each employee. Tap an employee to change them.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
                ),
              ),
              const SizedBox(height: 12),

              // Filters
              if (wide)
                Row(
                  children: [
                    Expanded(flex: 3, child: search),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: branch),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: dept),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: status),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    search,
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: branch),
                        const SizedBox(width: 8),
                        Expanded(child: dept),
                      ],
                    ),
                    const SizedBox(height: 8),
                    status,
                  ],
                ),
              const SizedBox(height: 12),

              // List
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                    child: Text.rich(
                      TextSpan(
                        text: 'Monthly total ',
                        style: const TextStyle(fontSize: 12.5, color: PayColors.gray600),
                        children: [
                          TextSpan(
                            text: fmtMoney(total, _currency),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, color: PayColors.gray900, fontFeatures: _tabular),
                          ),
                          TextSpan(text: ' · ${_rows.length} employee${_rows.length == 1 ? '' : 's'}'),
                        ],
                      ),
                    ),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    _divider,
                  if (_rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(Icons.payments_outlined, size: 16, color: PayColors.gray400),
                          const SizedBox(width: 8),
                          Text(_loading ? 'Loading...' : 'No employees match.',
                              style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
                        ],
                      ),
                    )
                  else ...[
                    if (wide) ...[
                      Container(
                        color: PayColors.gray50,
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                        child: const Row(
                          children: [
                            Expanded(flex: 4, child: Text('Employee', style: _head)),
                            SizedBox(width: 120, child: Text('Monthly', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 110, child: Text('Basic', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 16),
                            SizedBox(width: 96, child: Text('Since', style: _head)),
                            SizedBox(width: 64, child: Text('Leave', textAlign: TextAlign.right, style: _head)),
                            SizedBox(width: 16),
                            Expanded(flex: 3, child: Text('Payment', style: _head)),
                          ],
                        ),
                      ),
                      _divider,
                    ],
                    DividedList(children: [for (final r in _rows) wide ? _tableRow(r) : _row(r)]),
                  ],
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _select<T>(T value, String hint, List<(T, String)> options, ValueChanged<T?> onChanged) {
    return Semantics(
      label: hint,
      child: DropdownButtonFormField<T>(
        value: value,
        isExpanded: true,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
        decoration: _dense(hint: hint),
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        items: [
          for (final (v, text) in options)
            DropdownMenuItem<T>(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      ),
    );
  }

  Widget _payment(SalaryRow r) {
    if (r.bankProblem.isNotEmpty) {
      return Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 13, color: PayColors.amber800),
          const SizedBox(width: 4),
          Expanded(
            child: Text(r.bankProblem,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: PayColors.amber800)),
          ),
        ],
      );
    }
    return Text(
      r.paymentMethod == 'BANK'
          ? 'Bank ${r.ibanMasked}'
          : r.paymentMethod.isEmpty
              ? ''
              : '${r.paymentMethod.substring(0, 1)}${r.paymentMethod.substring(1).toLowerCase()}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11.5, color: PayColors.gray700, fontFeatures: _tabular),
    );
  }

  Widget _employee(SalaryRow r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.employeeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
          Text('#${r.employeeCode} · ${r.departmentName} · ${r.branchName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
        ],
      );

  Widget _monthly(SalaryRow r) => r.hasSalary
      ? Text(fmtMoney(r.monthly),
          textAlign: TextAlign.right,
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: PayColors.gray900, fontFeatures: _tabular))
      : const Text('Not set',
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.amber700));

  void _open(SalaryRow r) => context.go('/admin/employees/${r.employeeId}?tab=salary');

  Widget _tableRow(SalaryRow r) {
    const num = TextStyle(fontSize: 12.5, color: PayColors.gray700, fontFeatures: _tabular);
    return InkWell(
      onTap: () => _open(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(
          children: [
            Expanded(flex: 4, child: _employee(r)),
            SizedBox(width: 120, child: _monthly(r)),
            SizedBox(
                width: 110,
                child: Text(r.hasSalary ? fmtMoney(r.basic) : '—', textAlign: TextAlign.right, style: num)),
            const SizedBox(width: 16),
            SizedBox(width: 96, child: Text(r.salaryFrom.isNotEmpty ? fmtDay(r.salaryFrom) : '—', style: num)),
            SizedBox(
              width: 64,
              child: Text(r.leaveBalance != null ? '${fmtDays(r.leaveBalance)} d' : '—',
                  textAlign: TextAlign.right, style: num),
            ),
            const SizedBox(width: 16),
            Expanded(flex: 3, child: _payment(r)),
          ],
        ),
      ),
    );
  }

  Widget _row(SalaryRow r) {
    final details = [
      if (r.hasSalary) 'Basic ${fmtMoney(r.basic)}',
      if (r.salaryFrom.isNotEmpty) 'since ${fmtDay(r.salaryFrom)}',
      if (r.leaveBalance != null) 'leave ${fmtDays(r.leaveBalance)} d',
    ].join(' · ');
    return InkWell(
      onTap: () => _open(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _employee(r)),
                const SizedBox(width: 8),
                _monthly(r),
              ],
            ),
            const SizedBox(height: 3),
            if (details.isNotEmpty)
              Text(details,
                  style: const TextStyle(fontSize: 11.5, color: PayColors.gray500, fontFeatures: _tabular)),
            _payment(r),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.wide, required this.summary});

  final bool wide;
  final Widget summary;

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
          child: const Icon(Icons.payments_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Salaries',
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              summary,
            ],
          ),
        ),
      ],
    );
  }
}
