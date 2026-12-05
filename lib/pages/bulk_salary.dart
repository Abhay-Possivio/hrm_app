// Port of features/admin/employees/bulk/BulkSalaryPage.tsx
// (/admin/employees/bulk/salary): one card per employee with a field per
// salary component. Every changed employee gets a new salary from the date
// you choose; earlier salaries stay in their history.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/employees/bulk_excel_bar.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class BulkSalaryPage extends StatefulWidget {
  const BulkSalaryPage({super.key});

  @override
  State<BulkSalaryPage> createState() => _BulkSalaryPageState();
}

class _BulkSalaryPageState extends State<BulkSalaryPage> {
  List<SalaryRow> _rows = const [];
  List<PayComponent> _components = const [];
  final Map<int, Map<int, String>> _values = {};
  final Map<int, Map<int, String>> _original = {};
  String _currency = '';
  String _search = '';
  int? _branchId;
  List<Branch> _branches = const [];
  late String _from;
  final _note = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = dateKey(DateTime(now.year, now.month + 1, 1));
    branchService.fetchBranches().then((v) {
      if (mounted) setState(() => _branches = v);
    }).catchError((_) {});
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<PayComponent> get _fixed => [for (final c in _components) if (c.isActive && c.calc == 'FIXED') c];

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        payrollService.listAllSalaries(branchId: _branchId),
        payrollService.listComponents(),
      ]);
      if (!mounted) return;
      final (currency, rows) = results[0] as (String, List<SalaryRow>);
      setState(() {
        _components = results[1] as List<PayComponent>;
        _currency = currency;
        _rows = rows;
        _values
          ..clear()
          ..addAll({for (final r in rows) r.employeeId: Map.of(r.amounts)});
        _original
          ..clear()
          ..addAll({for (final r in rows) r.employeeId: Map.of(r.amounts)});
        _gen++;
      });
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load salaries'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Compares on the amounts of the fixed components only ("" and "0" count as the same).
  bool _isDirty(int id) {
    String norm(String? s) => amountOf(s).toStringAsFixed(2);
    final v = _values[id] ?? const {};
    final o = _original[id] ?? const {};
    return _fixed.any((c) => norm(v[c.id]) != norm(o[c.id]));
  }

  List<SalaryRow> get _dirty => [for (final r in _rows) if (_isDirty(r.employeeId)) r];

  double _monthly(int id) {
    final v = _values[id] ?? const {};
    final basic = _components.where((c) => c.isBasic).fold(0.0, (s, c) => s + amountOf(v[c.id]));
    return _components.where((c) => c.isActive).fold(0.0, (s, c) {
      final amt = c.calc == 'PERCENT_BASIC' ? basic * amountOf(c.percent) / 100 : amountOf(v[c.id]);
      return s + (c.kind == 'EARNING' ? amt : (c.kind == 'DEDUCTION' ? -amt : 0));
    });
  }

  Future<void> _save() async {
    final dirty = _dirty;
    final basicIds = [for (final c in _components) if (c.isBasic) c.id];
    for (final r in dirty) {
      final v = _values[r.employeeId] ?? const {};
      if (!basicIds.any((id) => amountOf(v[id]) > 0)) {
        showToast(context, '${r.employeeName}: enter a basic salary', error: true);
        return;
      }
    }
    final n = dirty.length;
    if (!await confirmDialog(
      context,
      'Save new salaries for $n employee${n == 1 ? '' : 's'} from ${fmtDay(_from)}? Earlier salaries stay in their history.',
      confirm: 'Save',
    )) {
      return;
    }
    setState(() => _saving = true);
    try {
      final (updated, pending) = await payrollService.bulkSalary(
        effectiveFrom: _from,
        note: _note.text.trim(),
        rows: [
          for (final r in dirty)
            (
              employeeId: r.employeeId,
              lines: [
                for (final c in _fixed)
                  (
                    componentId: c.id,
                    amount: (_values[r.employeeId]?[c.id] ?? '').trim().isEmpty ? '0' : _values[r.employeeId]![c.id]!.trim(),
                  ),
              ],
            ),
        ],
      );
      if (!mounted) return;
      showToast(
        context,
        pending
            ? '$updated salary change${updated == 1 ? '' : 's'} sent for approval'
            : 'Saved salaries for $updated employee${updated == 1 ? '' : 's'}',
      );
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save salaries'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dirtyCount = _dirty.length;
    final q = _search.toLowerCase();
    final shown = [
      for (final r in _rows)
        if (q.isEmpty || '${r.employeeName} ${r.employeeCode}'.toLowerCase().contains(q)) r,
    ];
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: LayoutBuilder(builder: (context, constraints) {
              final pad = pagePadding(constraints.maxWidth);
              final header = <Widget>[
                PayPageHeader(
                  icon: Icons.payments_outlined,
                  title: 'Bulk Salary',
                  subtitle: 'Change salaries below; all changed employees get a new salary from the date you choose.',
                  onBack: () => context.go('/admin/employees/bulk'),
                ),
                const SizedBox(height: 16),
                BulkExcelBar(kind: 'salary', onDone: _load),
                const SizedBox(height: 12),
                PayCard(
                  padding: const EdgeInsets.all(12),
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _search = v.trim()),
                      style: const TextStyle(fontSize: 14, color: PayColors.gray900),
                      decoration: fieldDecoration(
                        hint: 'Search name or code...',
                        prefixIcon: const Icon(Icons.search, size: 18, color: PayColors.gray400),
                      ),
                    ),
                    const SizedBox(height: 8),
                    LabeledSelect<int?>(
                      label: 'Branch',
                      value: _branchId,
                      hint: 'All branches',
                      options: [(null, 'All branches'), for (final b in _branches) (b.id, b.name)],
                      onChanged: (v) {
                        setState(() => _branchId = v);
                        _load();
                      },
                    ),
                    const SizedBox(height: 8),
                    DateField(
                      label: 'New salaries apply from',
                      value: _from,
                      clearable: false,
                      onChanged: (v) => setState(() => _from = v),
                    ),
                    const SizedBox(height: 8),
                    LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. 2027 increment'),
                  ],
                ),
                const SizedBox(height: 12),
                if (_loading) const LinearProgressIndicator(minHeight: 2),
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Text(_loading ? 'Loading...' : 'No employees.',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
                  ),
              ];
              final footer = <Widget>[
                if (_rows.isNotEmpty)
                  Text('${_rows.length} employees', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
              ];
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(pad),
                itemCount: header.length + shown.length + footer.length,
                itemBuilder: (context, i) {
                  if (i < header.length) return header[i];
                  final r = i - header.length;
                  if (r < shown.length) {
                    return Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(shown[r]));
                  }
                  return footer[r - shown.length];
                },
              );
            }),
          ),
        ),
        if (dirtyCount > 0)
          Material(
            color: Colors.white,
            elevation: 8,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('$dirtyCount employee${dirtyCount == 1 ? '' : 's'} changed',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray700)),
                    ),
                    payButton('Save changes ($dirtyCount)', icon: Icons.save_outlined, busy: _saving, onPressed: _save),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(SalaryRow r) {
    final dirty = _isDirty(r.employeeId);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dirty ? PayColors.amber50 : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: dirty ? PayColors.amber200 : PayColors.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.go('/admin/employees/${r.employeeId}?tab=salary'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.employeeName,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                      Text.rich(
                        TextSpan(
                          text: '#${r.employeeCode}',
                          style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500),
                          children: [
                            if (!r.hasSalary)
                              const TextSpan(
                                text: '  no salary yet',
                                style: TextStyle(fontWeight: FontWeight.w600, color: PayColors.amber700),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('MONTHLY${_currency.isEmpty ? '' : ' ($_currency)'}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.gray400)),
                  Text(fmtMoney(_monthly(r.employeeId)),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _fixed)
                SizedBox(
                  width: 130,
                  child: TextFormField(
                    key: ValueKey('${r.employeeId}-${c.id}-$_gen'),
                    initialValue: _values[r.employeeId]?[c.id] ?? '',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.right,
                    onChanged: (v) => setState(() => (_values[r.employeeId] ??= {})[c.id] = v),
                    style: const TextStyle(fontSize: 14, color: PayColors.gray900),
                    decoration: fieldDecoration(hint: '0.00').copyWith(labelText: c.name),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
