// Port of features/admin/employees/bulk/BulkShiftAssignPage.tsx
// (/admin/employees/bulk/shifts): select employees, choose a shift template
// and the date it starts. Attendance is recalculated from that date.
//
// Compact layout:
//   Header (one line): ← · icon · Bulk Shift Assign · subtitle
//   Excel bar
//   Shift to assign: template · from · until · Assign (one row on wide screens)
//   Filters: search · branch · department · current shift (one row on wide screens)
//   List: select-all bar (selected count, select all matching, clear) · checkbox rows · pagination

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/employees/bulk_excel_bar.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/dept_service.dart';
import 'package:hrm_app/services/shift_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 50;
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

InputDecoration _dense({String? hint, Widget? prefixIcon}) =>
    fieldDecoration(hint: hint, prefixIcon: prefixIcon).copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );

class BulkShiftsPage extends StatefulWidget {
  const BulkShiftsPage({super.key});

  @override
  State<BulkShiftsPage> createState() => _BulkShiftsPageState();
}

class _BulkShiftsPageState extends State<BulkShiftsPage> {
  BulkShiftList? _data;
  bool _loading = true;
  int _loadId = 0;
  int _page = 1;
  String _query = '';
  int? _branchId;
  int? _departmentId;
  String _shiftFilter = '';
  Timer? _debounce;

  List<Branch> _branches = const [];
  List<Department> _departments = const [];
  List<ShiftTemplate> _templates = const [];
  final Set<int> _selected = {};

  int? _shiftId;
  String _from = dateKey(DateTime.now());
  String _to = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    branchService.fetchBranches().then((v) {
      if (mounted) setState(() => _branches = v);
    }).catchError((_) {});
    departmentService.fetchDepartments().then((v) {
      if (mounted) setState(() => _departments = v);
    }).catchError((_) {});
    shiftService.getTemplates().then((v) {
      if (mounted) setState(() => _templates = v);
    }).catchError((_) {});
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Company-wide templates have a copy per branch with the same name: list each name once.
  List<ShiftTemplate> get _unique {
    final byName = <String, ShiftTemplate>{};
    for (final t in _templates) {
      if (!byName.containsKey(t.name) || t.raw['branch'] == null) byName[t.name] = t;
    }
    return byName.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final d = await shiftService.bulkAssignList(
        q: _query,
        branchId: _branchId,
        departmentId: _departmentId,
        shift: _shiftFilter,
        page: _page,
        pageSize: _pageSize,
      );
      if (mounted && id == _loadId) setState(() => _data = d);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load employees'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
      _selected.clear();
    });
    _load();
  }

  Future<void> _assign() async {
    final t = _unique.where((x) => x.id == _shiftId).firstOrNull;
    if (t == null || _selected.isEmpty) return;
    final n = _selected.length;
    if (!await confirmDialog(
      context,
      'Assign "${t.name}" to $n employee${n == 1 ? '' : 's'} from ${fmtDay(_from)}? '
      'Their attendance from that date will be recalculated.',
      confirm: 'Assign',
    )) {
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await shiftService.bulkAssign(
        _selected.toList(),
        shiftId: t.id,
        effectiveFrom: _from,
        effectiveTo: _to.isEmpty ? null : _to,
      );
      if (!mounted) return;
      showToast(context, '"${t.name}" assigned to $updated employee${updated == 1 ? '' : 's'}');
      setState(_selected.clear);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not assign the shift'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate({required bool from}) async {
    final first = from ? DateTime(2000) : (DateTime.tryParse(_from) ?? DateTime(2000));
    var initial = DateTime.tryParse(from ? _from : _to) ?? (from ? DateTime.now() : first);
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final v = dateKey(picked);
    setState(() {
      if (from) {
        _from = v;
        if (_to.isNotEmpty && _to.compareTo(v) < 0) _to = '';
      } else {
        _to = v;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final rows = data?.results ?? const <BulkShiftRow>[];
    final pageIds = [for (final r in rows) r.employeeId];
    final pageAll = pageIds.isNotEmpty && pageIds.every(_selected.contains);
    final allIds = data?.ids ?? const <int>[];
    final unique = _unique;
    final chosen = unique.where((x) => x.id == _shiftId).firstOrNull;

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, constraints) {
        final pad = pagePadding(constraints.maxWidth);
        final phone = constraints.maxWidth < 640;
        final wide = constraints.maxWidth >= 900;

        Widget select<T>(T value, String hint, List<(T, String)> options, ValueChanged<T?> onChanged) => Semantics(
              label: hint,
              child: DropdownButtonFormField<T>(
                value: value,
                isExpanded: true,
                isDense: true,
                borderRadius: BorderRadius.circular(10),
                icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
                hint: Text(hint, style: const TextStyle(fontSize: 13, color: PayColors.gray400)),
                decoration: _dense(),
                style: const TextStyle(fontSize: 13, color: PayColors.gray900),
                items: [
                  for (final (v, t) in options)
                    DropdownMenuItem<T>(value: v, child: Text(t, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: onChanged,
              ),
            );

        Widget dateBox(String label, String value, {required bool from}) {
          final d = DateTime.tryParse(value);
          return Semantics(
            button: true,
            label: label,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _pickDate(from: from),
              child: InputDecorator(
                isEmpty: d == null,
                decoration: _dense(hint: from ? 'From' : 'Until (optional)').copyWith(
                  prefixText: d == null ? null : (from ? 'From  ' : 'Until  '),
                  prefixStyle: const TextStyle(fontSize: 12, color: PayColors.gray500),
                  suffixIcon: !from && d != null
                      ? IconButton(
                          tooltip: 'Clear end date',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _to = ''),
                          icon: const Icon(Icons.close_rounded, size: 15, color: PayColors.gray400),
                        )
                      : const Icon(Icons.event_outlined, size: 16, color: PayColors.gray500),
                  suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 0),
                ),
                child: Text(
                  d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
                ),
              ),
            ),
          );
        }

        final template = select<int?>(
          _shiftId,
          'Choose a shift template',
          [
            for (final t in unique)
              (t.id, '${t.name}${t.isFlexible ? ' (Flexible ${flexHours(t.flexRequiredMinutes)})' : ''}'),
          ],
          (v) => setState(() => _shiftId = v),
        );
        final assign = payButton(
          'Assign to ${_selected.length} selected',
          icon: Icons.event_available_outlined,
          busy: _saving,
          onPressed: chosen == null || _selected.isEmpty ? null : _assign,
        );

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
        final branch = select<int?>(_branchId, 'All branches', [(null, 'All branches'), for (final b in _branches) (b.id, b.name)],
            (v) => _filter(() => _branchId = v));
        final dept = select<int?>(_departmentId, 'All departments',
            [(null, 'All departments'), for (final d in _departments) (d.id, d.name)],
            (v) => _filter(() => _departmentId = v));
        final shift = select<String>(
          _shiftFilter,
          'Any current shift',
          [('', 'Any current shift'), ('none', 'No shift assigned'), for (final t in unique) (t.name, t.name)],
          (v) => _filter(() => _shiftFilter = v ?? ''),
        );

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pad),
          children: [
            _Header(phone: phone, onBack: () => context.go('/admin/employees/bulk')),
            const SizedBox(height: 10),
            BulkExcelBar(kind: 'shifts', onDone: _load),
            const SizedBox(height: 10),

            // What to assign
            PayCard(
              padding: EdgeInsets.zero,
              border: PayColors.indigo100,
              children: [
                Container(
                  color: PayColors.indigo50,
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: const Row(
                    children: [
                      Icon(Icons.event_repeat_outlined, size: 15, color: PayColors.indigo600),
                      SizedBox(width: 6),
                      Text('Shift to assign',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: PayColors.indigo900)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: wide
                      ? Row(
                          children: [
                            Expanded(flex: 3, child: template),
                            const SizedBox(width: 8),
                            SizedBox(width: 170, child: dateBox('From', _from, from: true)),
                            const SizedBox(width: 8),
                            SizedBox(width: 190, child: dateBox('Until (optional)', _to, from: false)),
                            const SizedBox(width: 10),
                            assign,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            template,
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: dateBox('From', _from, from: true)),
                                const SizedBox(width: 8),
                                Expanded(child: dateBox('Until (optional)', _to, from: false)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            assign,
                          ],
                        ),
                ),
                if (_templates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('No shift templates yet. ', style: TextStyle(fontSize: 11.5, color: PayColors.gray500)),
                        InkWell(
                          onTap: () => context.go('/admin/attendance/settings'),
                          child: const Text('Create one in Configuration',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: PayColors.indigo600,
                                  decoration: TextDecoration.underline)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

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
                  Expanded(flex: 2, child: shift),
                ],
              )
            else ...[
              search,
              const SizedBox(height: 8),
              Row(children: [Expanded(child: branch), const SizedBox(width: 8), Expanded(child: dept)]),
              const SizedBox(height: 8),
              shift,
            ],
            const SizedBox(height: 10),

            PayCard(
              padding: EdgeInsets.zero,
              children: [
                if (rows.isNotEmpty) ...[
                  Container(
                    color: PayColors.gray50,
                    padding: const EdgeInsets.fromLTRB(2, 0, 8, 0),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 38,
                          height: 36,
                          child: Checkbox(
                            value: pageAll,
                            activeColor: PayColors.indigo600,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                _selected.addAll(pageIds);
                              } else {
                                _selected.removeAll(pageIds);
                              }
                            }),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _selected.isEmpty ? 'Select all on this page' : '${_selected.length} selected',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray600),
                          ),
                        ),
                        if (_selected.isNotEmpty && _selected.length < allIds.length)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: PayColors.indigo700,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
                            ),
                            onPressed: () => setState(() => _selected.addAll(allIds)),
                            child: Text(phone ? 'All ${allIds.length}' : 'Select all ${allIds.length} matching'),
                          ),
                        if (_selected.isNotEmpty)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: PayColors.gray500,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            onPressed: () => setState(_selected.clear),
                            child: Text(phone ? 'Clear' : 'Clear ${_selected.length} selected'),
                          ),
                        if (!phone && wide) ...[
                          const SizedBox(width: 8),
                          const SizedBox(
                            width: 260,
                            child: Text('Current shift',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Divider(height: 1, thickness: 1, color: PayColors.gray100),
                ],
                if (_loading)
                  const LinearProgressIndicator(
                      minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
                DividedList(
                  empty: _loading ? 'Loading employees...' : 'No employees match these filters.',
                  children: [for (final r in rows) _row(r, wide)],
                ),
              ],
            ),
            if (data != null && data.count > _pageSize)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: PaginationBar(
                  page: _page,
                  total: data.count,
                  pageSize: _pageSize,
                  onPage: (p) {
                    setState(() => _page = p);
                    _load();
                  },
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _row(BulkShiftRow r, bool wide) {
    final selected = _selected.contains(r.employeeId);
    void toggle() => setState(() {
          if (!_selected.remove(r.employeeId)) _selected.add(r.employeeId);
        });
    final current = Text.rich(
      TextSpan(
        style: const TextStyle(fontSize: 12),
        children: [
          r.shiftName.isNotEmpty
              ? TextSpan(
                  text: r.shiftName,
                  style: const TextStyle(fontWeight: FontWeight.w600, color: PayColors.gray900),
                )
              : const TextSpan(text: 'Branch schedule', style: TextStyle(color: PayColors.gray400)),
          if (r.effectiveFrom.isNotEmpty)
            TextSpan(
              text: ' · since ${fmtDay(r.effectiveFrom)}${r.effectiveTo.isNotEmpty ? ' → ${fmtDay(r.effectiveTo)}' : ''}',
              style: const TextStyle(color: PayColors.gray500),
            ),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r.employeeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        Text('#${r.employeeCode} · ${r.branchName} · ${r.departmentName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
        if (!wide) ...[const SizedBox(height: 2), current],
      ],
    );
    return Material(
      color: selected ? PayColors.indigo50 : Colors.white,
      child: InkWell(
        onTap: toggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 5, 8, 5),
          child: Row(
            children: [
              SizedBox(
                width: 38,
                child: Checkbox(
                  value: selected,
                  activeColor: PayColors.indigo600,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => toggle(),
                ),
              ),
              Expanded(child: who),
              if (wide) ...[const SizedBox(width: 8), SizedBox(width: 260, child: current)],
            ],
          ),
        ),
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
          child: const Icon(Icons.event_repeat_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Bulk Shift Assign',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              const Text('Select employees, choose a shift template and the date it starts.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
            ],
          ),
        ),
      ],
    );
  }
}
