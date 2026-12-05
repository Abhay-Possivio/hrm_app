// Port of features/admin/payroll/PayrollSalariesPage.tsx (/admin/payroll/salaries):
// everyone's current salary and payment details. Tap an employee to change
// them on the employee's Salary tab.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/dept_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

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
          final wide = constraints.maxWidth >= 700;
          final fieldWidth = wide ? 220.0 : constraints.maxWidth - pad * 2 - 24;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              const PayPageHeader(
                icon: Icons.payments_outlined,
                title: 'Salaries',
                subtitle: 'Current salary and bank details of each employee. Tap an employee to change them.',
              ),
              const SizedBox(height: 16),
              PayCard(
                padding: const EdgeInsets.all(12),
                children: [
                  TextField(
                    onChanged: (text) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 350), () {
                        if (text.trim() != _query) _filter(() => _query = text.trim());
                      });
                    },
                    style: const TextStyle(fontSize: 14, color: PayColors.gray900),
                    decoration: fieldDecoration(
                      hint: 'Search name or code...',
                      prefixIcon: const Icon(Icons.search, size: 18, color: PayColors.gray400),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _select<int?>(fieldWidth, _branchId, 'All branches',
                          [(null, 'All branches'), for (final b in _branches) (b.id, b.name)], (v) => _filter(() => _branchId = v)),
                      _select<int?>(fieldWidth, _departmentId, 'All departments',
                          [(null, 'All departments'), for (final d in _departments) (d.id, d.name)],
                          (v) => _filter(() => _departmentId = v)),
                      _select<String>(
                        fieldWidth,
                        _status,
                        'Everyone',
                        const [('', 'Everyone'), ('no_salary', 'No salary set'), ('no_bank', 'Bank details missing or wrong')],
                        (v) => _filter(() => _status = v ?? ''),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      text: 'Monthly total ',
                      style: const TextStyle(fontSize: 13, color: PayColors.gray600),
                      children: [
                        TextSpan(
                          text: fmtMoney(total, _currency),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: PayColors.gray900),
                        ),
                        TextSpan(text: ' · ${_rows.length} employee${_rows.length == 1 ? '' : 's'}'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading && _rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  if (_rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(_loading ? 'Loading...' : 'No employees match.',
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
                    )
                  else
                    DividedList(children: [for (final r in _rows) _row(r)]),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _select<T>(double width, T value, String hint, List<(T, String)> options, ValueChanged<T?> onChanged) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<T>(
        value: value,
        isExpanded: true,
        decoration: fieldDecoration(hint: hint),
        style: const TextStyle(fontSize: 13.5, color: PayColors.gray900),
        items: [
          for (final (v, text) in options) DropdownMenuItem<T>(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      ),
    );
  }

  Widget _row(SalaryRow r) {
    final Widget payment;
    if (r.bankProblem.isNotEmpty) {
      payment = Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 14, color: PayColors.amber800),
          const SizedBox(width: 4),
          Expanded(child: Text(r.bankProblem, style: const TextStyle(fontSize: 12, color: PayColors.amber800))),
        ],
      );
    } else {
      payment = Text(
        r.paymentMethod == 'BANK'
            ? 'Bank ${r.ibanMasked}'
            : r.paymentMethod.isEmpty
                ? ''
                : '${r.paymentMethod.substring(0, 1)}${r.paymentMethod.substring(1).toLowerCase()}',
        style: const TextStyle(fontSize: 12, color: PayColors.gray700),
      );
    }
    return InkWell(
      onTap: () => context.go('/admin/employees/${r.employeeId}?tab=salary'),
      child: Padding(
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
                      Text('#${r.employeeCode} · ${r.departmentName} · ${r.branchName}',
                          style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                    ],
                  ),
                ),
                if (r.hasSalary)
                  Text(fmtMoney(r.monthly),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900))
                else
                  const Text('Not set',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.amber700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (r.hasSalary) 'Basic ${fmtMoney(r.basic)}',
                if (r.salaryFrom.isNotEmpty) 'since ${fmtDay(r.salaryFrom)}',
                if (r.leaveBalance != null) 'leave ${fmtDays(r.leaveBalance)} d',
              ].join(' · '),
              style: const TextStyle(fontSize: 12, color: PayColors.gray500),
            ),
            const SizedBox(height: 2),
            payment,
          ],
        ),
      ),
    );
  }
}
