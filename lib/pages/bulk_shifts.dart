// Port of features/admin/employees/bulk/BulkShiftAssignPage.tsx
// (/admin/employees/bulk/shifts): select employees, choose a shift template
// and the date it starts. Attendance is recalculated from that date.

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
        final wide = constraints.maxWidth >= 700;
        final fieldWidth = wide ? 220.0 : constraints.maxWidth - pad * 2 - 24;
        Widget select<T>(T value, String hint, List<(T, String)> options, ValueChanged<T?> onChanged) => SizedBox(
              width: fieldWidth,
              child: DropdownButtonFormField<T>(
                value: value,
                isExpanded: true,
                decoration: fieldDecoration(hint: hint),
                style: const TextStyle(fontSize: 13.5, color: PayColors.gray900),
                items: [
                  for (final (v, t) in options) DropdownMenuItem<T>(value: v, child: Text(t, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: onChanged,
              ),
            );
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pad),
          children: [
            PayPageHeader(
              icon: Icons.event_repeat_outlined,
              title: 'Bulk Shift Assign',
              subtitle: 'Select employees, choose a shift template and the date it starts.',
              onBack: () => context.go('/admin/employees/bulk'),
            ),
            const SizedBox(height: 16),
            BulkExcelBar(kind: 'shifts', onDone: _load),
            const SizedBox(height: 12),

            // What to assign
            PayCard(
              border: PayColors.indigo100,
              children: [
                LabeledSelect<int>(
                  label: 'Shift template',
                  value: _shiftId,
                  hint: 'Choose a template',
                  options: [
                    for (final t in unique)
                      (t.id, '${t.name}${t.isFlexible ? ' (Flexible ${flexHours(t.flexRequiredMinutes)})' : ''}'),
                  ],
                  onChanged: (v) => setState(() => _shiftId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DateField(
                        label: 'From',
                        value: _from,
                        clearable: false,
                        onChanged: (v) => setState(() {
                          _from = v;
                          if (_to.isNotEmpty && _to.compareTo(v) < 0) _to = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DateField(label: 'Until (optional)', value: _to, min: _from, onChanged: (v) => setState(() => _to = v)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                payButton(
                  'Assign to ${_selected.length} selected',
                  icon: Icons.event_available_outlined,
                  busy: _saving,
                  onPressed: chosen == null || _selected.isEmpty ? null : _assign,
                ),
                if (_templates.isEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('No shift templates yet. ', style: TextStyle(fontSize: 12, color: PayColors.gray500)),
                      InkWell(
                        onTap: () => context.go('/admin/attendance/settings'),
                        child: const Text('Create one in Configuration',
                            style: TextStyle(fontSize: 12, color: PayColors.indigo600, decoration: TextDecoration.underline)),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            // Filters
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
                    select<int?>(_branchId, 'All branches', [(null, 'All branches'), for (final b in _branches) (b.id, b.name)],
                        (v) => _filter(() => _branchId = v)),
                    select<int?>(_departmentId, 'All departments',
                        [(null, 'All departments'), for (final d in _departments) (d.id, d.name)],
                        (v) => _filter(() => _departmentId = v)),
                    select<String>(
                      _shiftFilter,
                      'Any current shift',
                      [('', 'Any current shift'), ('none', 'No shift assigned'), for (final t in unique) (t.name, t.name)],
                      (v) => _filter(() => _shiftFilter = v ?? ''),
                    ),
                  ],
                ),
                if (_selected.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    children: [
                      if (_selected.length < allIds.length)
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: PayColors.indigo700, padding: EdgeInsets.zero),
                          onPressed: () => setState(() => _selected.addAll(allIds)),
                          child: Text('Select all ${allIds.length} matching',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.underline)),
                        ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: PayColors.gray500, padding: EdgeInsets.zero),
                        onPressed: () => setState(_selected.clear),
                        child: Text('Clear ${_selected.length} selected',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                if (rows.isNotEmpty)
                  CheckboxListTile(
                    value: pageAll,
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selected.addAll(pageIds);
                      } else {
                        _selected.removeAll(pageIds);
                      }
                    }),
                    activeColor: PayColors.indigo600,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Select all on this page',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray600)),
                  ),
                if (rows.isNotEmpty) const Divider(height: 1, color: PayColors.gray100),
                DividedList(
                  empty: _loading ? 'Loading employees...' : 'No employees match these filters.',
                  children: [for (final r in rows) _row(r)],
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

  Widget _row(BulkShiftRow r) {
    final selected = _selected.contains(r.employeeId);
    return Material(
      color: selected ? PayColors.indigo50 : Colors.white,
      child: InkWell(
        onTap: () => setState(() {
          if (!_selected.remove(r.employeeId)) _selected.add(r.employeeId);
        }),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                activeColor: PayColors.indigo600,
                onChanged: (_) => setState(() {
                  if (!_selected.remove(r.employeeId)) _selected.add(r.employeeId);
                }),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.employeeName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    Text('#${r.employeeCode} · ${r.branchName} · ${r.departmentName}',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 12.5),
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
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
