// Port of features/admin/employees/bulk/BulkSalaryPage.tsx
// (/admin/employees/bulk/salary): one card per employee with a field per
// salary component. Every changed employee gets a new salary from the date
// you choose; earlier salaries stay in their history.
//
// Compact layout:
//   Header (one line): ← · icon · Bulk Salary · subtitle
//   Excel bar
//   Settings row: search · branch · apply from · note (one row on wide screens)
//   Grid: wide screens with room = table (Employee | one column per fixed component | Monthly);
//         otherwise compact cards with small amount fields
//   Pinned save bar while anything changed

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/employees/bulk_excel_bar.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _tabular = [FontFeature.tabularFigures()];
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

InputDecoration _dense({String? hint, Widget? prefixIcon}) =>
    fieldDecoration(hint: hint, prefixIcon: prefixIcon).copyWith(
      isDense: true,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );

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

  void _discard() => setState(() {
        _values
          ..clear()
          ..addAll({for (final e in _original.entries) e.key: Map.of(e.value)});
        _gen++;
      });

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

  Future<void> _pickFrom() async {
    final current = DateTime.tryParse(_from) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _from = dateKey(picked));
  }

  @override
  Widget build(BuildContext context) {
    final dirtyCount = _dirty.length;
    final q = _search.toLowerCase();
    final shown = [
      for (final r in _rows)
        if (q.isEmpty || '${r.employeeName} ${r.employeeCode}'.toLowerCase().contains(q)) r,
    ];
    final fixed = _fixed;

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: LayoutBuilder(builder: (context, constraints) {
              final pad = pagePadding(constraints.maxWidth);
              final inner = constraints.maxWidth - pad * 2;
              final phone = constraints.maxWidth < 640;
              final wideFilters = constraints.maxWidth >= 900;
              // Table when every component column fits next to a 220 px employee column.
              final table = !phone && inner >= 220 + fixed.length * 112 + 130 + 28;

              final header = <Widget>[
                _Header(phone: phone, onBack: () => context.go('/admin/employees/bulk')),
                const SizedBox(height: 10),
                BulkExcelBar(kind: 'salary', onDone: _load),
                const SizedBox(height: 10),
                _filters(wideFilters),
                const SizedBox(height: 10),
                if (_loading)
                  const LinearProgressIndicator(
                      minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        const Icon(Icons.payments_outlined, size: 16, color: PayColors.gray400),
                        const SizedBox(width: 8),
                        Text(_loading ? 'Loading...' : 'No employees.',
                            style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
                      ],
                    ),
                  )
                else if (table)
                  _tableHead(fixed),
              ];
              final footer = <Widget>[
                if (_rows.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: table ? 8 : 2),
                    child: Text(
                      '${shown.length == _rows.length ? '' : '${shown.length} of '}${_rows.length} employees',
                      style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
                    ),
                  ),
              ];
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(pad),
                itemCount: header.length + shown.length + footer.length,
                itemBuilder: (context, i) {
                  if (i < header.length) return header[i];
                  final r = i - header.length;
                  if (r < shown.length) {
                    if (table) return _tableRow(shown[r], fixed);
                    return Padding(padding: const EdgeInsets.only(bottom: 8), child: _card(shown[r], fixed));
                  }
                  return footer[r - shown.length];
                },
              );
            }),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.bottomCenter,
          child: dirtyCount == 0
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: PayColors.gray200)),
                    boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: PayColors.amber700, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('$dirtyCount employee${dirtyCount == 1 ? '' : 's'} changed',
                                style: const TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray700)),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: PayColors.gray600,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            onPressed: _saving ? null : _discard,
                            child: const Text('Discard'),
                          ),
                          const SizedBox(width: 4),
                          payButton('Save changes ($dirtyCount)',
                              icon: Icons.save_outlined, busy: _saving, onPressed: _save),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _filters(bool wide) {
    final from = DateTime.tryParse(_from);
    final search = TextField(
      onChanged: (v) => setState(() => _search = v.trim()),
      style: const TextStyle(fontSize: 13, color: PayColors.gray900),
      decoration: _dense(
        hint: 'Search name or code...',
        prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
      ),
    );
    final branch = Semantics(
      label: 'Branch',
      child: DropdownButtonFormField<int?>(
        value: _branchId,
        isExpanded: true,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
        decoration: _dense(hint: 'All branches'),
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        items: [
          for (final (v, t) in [(null, 'All branches'), for (final b in _branches) (b.id, b.name)])
            DropdownMenuItem<int?>(value: v, child: Text(t, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) {
          setState(() => _branchId = v);
          _load();
        },
      ),
    );
    final date = Semantics(
      button: true,
      label: 'New salaries apply from',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _pickFrom,
        child: InputDecorator(
          decoration: _dense().copyWith(
            prefixText: 'From  ',
            prefixStyle: const TextStyle(fontSize: 12, color: PayColors.gray500),
            suffixIcon: const Icon(Icons.event_outlined, size: 16, color: PayColors.gray500),
            suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 0),
          ),
          child: Text(
            from == null ? _from : '${from.day} ${_months[from.month - 1]} ${from.year}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
          ),
        ),
      ),
    );
    final note = Semantics(
      label: 'Note (optional)',
      textField: true,
      child: TextField(
        controller: _note,
        maxLength: 255,
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        decoration: _dense(hint: 'Note (optional), e.g. 2027 increment'),
      ),
    );

    if (wide) {
      return Row(
        children: [
          Expanded(flex: 3, child: search),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: branch),
          const SizedBox(width: 8),
          SizedBox(width: 180, child: date),
          const SizedBox(width: 8),
          Expanded(flex: 3, child: note),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: branch),
            const SizedBox(width: 8),
            Expanded(child: date),
          ],
        ),
        const SizedBox(height: 8),
        note,
      ],
    );
  }

  Widget _amountField(SalaryRow r, PayComponent c, {String? label}) {
    return Semantics(
      label: '${r.employeeName}, ${c.name}',
      textField: true,
      child: TextFormField(
        key: ValueKey('${r.employeeId}-${c.id}-$_gen'),
        initialValue: _values[r.employeeId]?[c.id] ?? '',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.right,
        onChanged: (v) => setState(() => (_values[r.employeeId] ??= {})[c.id] = v),
        style: const TextStyle(fontSize: 13, color: PayColors.gray900, fontFeatures: _tabular),
        decoration: _dense(hint: '0.00').copyWith(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 12, color: PayColors.gray500),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
    );
  }

  Widget _employee(SalaryRow r) => InkWell(
        onTap: () => context.go('/admin/employees/${r.employeeId}?tab=salary'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.employeeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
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
      );

  Widget _monthlyText(SalaryRow r) => Text(fmtMoney(_monthly(r.employeeId)),
      textAlign: TextAlign.right,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PayColors.gray900, fontFeatures: _tabular));

  Widget _tableHead(List<PayComponent> fixed) {
    return Container(
      decoration: const BoxDecoration(
        color: PayColors.gray50,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        border: Border.fromBorderSide(BorderSide(color: PayColors.gray100)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
      child: Row(
        children: [
          const Expanded(child: Text('Employee', style: _head)),
          for (final c in fixed)
            SizedBox(
              width: 112,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(c.name, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: _head),
              ),
            ),
          SizedBox(
            width: 130,
            child: Text('Monthly${_currency.isEmpty ? '' : ' ($_currency)'}', textAlign: TextAlign.right, style: _head),
          ),
        ],
      ),
    );
  }

  Widget _tableRow(SalaryRow r, List<PayComponent> fixed) {
    final dirty = _isDirty(r.employeeId);
    return Container(
      decoration: BoxDecoration(
        color: dirty ? PayColors.amber50 : Colors.white,
        border: const Border(
          left: BorderSide(color: PayColors.gray100),
          right: BorderSide(color: PayColors.gray100),
          bottom: BorderSide(color: PayColors.gray100),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(
        children: [
          Expanded(child: _employee(r)),
          for (final c in fixed)
            SizedBox(
              width: 112,
              child: Padding(padding: const EdgeInsets.only(left: 8), child: _amountField(r, c)),
            ),
          SizedBox(width: 130, child: _monthlyText(r)),
        ],
      ),
    );
  }

  Widget _card(SalaryRow r, List<PayComponent> fixed) {
    final dirty = _isDirty(r.employeeId);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      decoration: BoxDecoration(
        color: dirty ? PayColors.amber50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dirty ? PayColors.amber200 : PayColors.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _employee(r)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('MONTHLY${_currency.isEmpty ? '' : ' ($_currency)'}',
                      style: const TextStyle(
                          fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: PayColors.gray400)),
                  _monthlyText(r),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final c in fixed) SizedBox(width: 112, child: _amountField(r, c, label: c.name)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.phone, required this.onBack});

  final bool phone;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Back to bulk actions',
          onPressed: onBack,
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
          child: const Icon(Icons.payments_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Bulk Salary',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              const Text(
                'Change salaries below; all changed employees get a new salary from the date you choose.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
