// Port of features/admin/employees/bulk/BulkFieldsPage.tsx:
//   Bulk Profile (/admin/employees/bulk/profile): everyone on one page,
//     with "select and fill" to set one field for many rows at once.
//   Bulk Login Details (/admin/employees/bulk/login): email and phone, 25 a page.
// Edit in place; save one employee or all changed ones.
//
// Compact layout:
//   Header (one line): ← · icon · title · subtitle
//   Excel bar · filters (one row on wide screens) · fill bar (one row on wide screens)
//   One compact card per employee: name #code | status / Save, then 1–4 columns of dense fields
//   Pinned bar while anything changed: count · Discard · Save all

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/employees/bulk_excel_bar.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/dept_service.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 25; // Bulk Login Details pages; Bulk Profile lists everyone
const _newDept = '__new__';

const _types = [('FT', 'Full-Time'), ('PT', 'Part-Time'), ('CT', 'Contract')];
const _genders = [('', '—'), ('M', 'Male'), ('F', 'Female'), ('O', 'Other')];

typedef _Values = Map<String, String>;

InputDecoration _dense({String? hint, String? label, Widget? prefixIcon}) =>
    fieldDecoration(hint: hint, prefixIcon: prefixIcon).copyWith(
      isDense: true,
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12.5, color: PayColors.gray500),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );

class _Field {
  const _Field(this.key, this.label, this.type, {this.fill = false});

  final String key;
  final String label;

  /// text, email, phone, date or select
  final String type;

  /// Can be filled for many rows at once.
  final bool fill;
}

const _profileFields = [
  _Field('name', 'Full name', 'text'),
  _Field('designation', 'Designation', 'text', fill: true),
  _Field('branch_id', 'Branch', 'select', fill: true),
  _Field('department_id', 'Department', 'select', fill: true),
  _Field('employment_type', 'Type', 'select', fill: true),
  _Field('gender', 'Gender', 'select'),
  _Field('date_of_birth', 'Date of birth', 'date'),
  _Field('date_of_joining', 'Date of joining', 'date', fill: true),
];

const _loginFields = [
  _Field('email', 'Email', 'email'),
  _Field('phone', 'Phone', 'phone'),
];

_Values _valuesOf(Employee e, bool login) {
  if (login) return {'email': e.email ?? '', 'phone': e.phone ?? ''};
  return {
    'name': e.name,
    'designation': e.designation ?? '',
    'branch_id': e.branchId == 0 ? '' : '${e.branchId}',
    'department_id': e.departmentId == null ? '' : '${e.departmentId}',
    'employment_type': (e.employmentType ?? '').isEmpty ? 'FT' : e.employmentType!,
    'gender': e.gender ?? '',
    'date_of_birth': e.dateOfBirth ?? '',
    'date_of_joining': e.dateOfJoining ?? '',
  };
}

Map<String, dynamic> _payloadOf(_Values v, bool login) {
  if (login) return {'email': v['email']!.trim(), 'phone': v['phone']!.trim()};
  String? orNull(String? s) => (s == null || s.isEmpty) ? null : s;
  return {
    'name': v['name']!.trim(),
    'designation': v['designation']!.trim(),
    'branch_id': int.tryParse(v['branch_id'] ?? ''),
    'department_id': int.tryParse(v['department_id'] ?? ''),
    'employment_type': v['employment_type'],
    'gender': v['gender'],
    'date_of_birth': orNull(v['date_of_birth']),
    'date_of_joining': orNull(v['date_of_joining']),
  };
}

bool _same(_Values? a, _Values? b) {
  if (a == null || b == null) return a == b;
  return a.length == b.length && a.keys.every((k) => a[k] == b[k]);
}

class BulkFieldsPage extends StatefulWidget {
  const BulkFieldsPage({super.key, required this.login});

  /// Bulk Login Details (true) or Bulk Profile (false).
  final bool login;

  @override
  State<BulkFieldsPage> createState() => _BulkFieldsPageState();
}

class _BulkFieldsPageState extends State<BulkFieldsPage> {
  List<Employee> _rows = const [];
  int _count = 0;
  bool _loading = true;
  int _page = 1;
  String _query = '';
  int? _branchId;
  int? _departmentId;
  String _status = '';
  Timer? _debounce;

  List<Branch> _branches = const [];
  List<Department> _departments = const [];

  final Map<int, _Values> _values = {};
  final Map<int, _Values> _original = {};
  final Map<int, String> _errors = {};
  final Set<int> _saved = {};
  final Set<int> _saving = {};
  final Set<int> _selected = {};

  /// Bumped when values change from outside a field (fill, reload), so text fields redraw.
  int _gen = 0;

  String _fillKey = 'branch_id';
  String _fillValue = '';

  bool get _login => widget.login;
  List<_Field> get _fields => _login ? _loginFields : _profileFields;

  @override
  void initState() {
    super.initState();
    branchService.fetchBranches().then((v) {
      if (mounted) setState(() => _branches = v);
    }).catchError((_) {});
    departmentService.fetchDepartments().then((v) {
      if (mounted) setState(() => _departments = v..sort((a, b) => a.name.compareTo(b.name)));
    }).catchError((_) {});
    _load(force: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  List<int> get _dirtyIds => [for (final id in _values.keys) if (!_same(_values[id], _original[id])) id];

  Future<void> _load({bool force = false}) async {
    if (!force && _dirtyIds.isNotEmpty &&
        !await confirmDialog(context, 'You have unsaved changes. Discard them?', confirm: 'Discard', danger: true)) {
      return;
    }
    setState(() => _loading = true);
    try {
      final statusArg = _status.isEmpty ? null : _status;
      var list = <Employee>[];
      var total = 0;
      if (_login) {
        final res = await employeeService.fetchEmployees(
          q: _query,
          page: _page,
          pageSize: _pageSize,
          branchId: _branchId,
          departmentId: _departmentId,
          loginStatus: statusArg,
        );
        list = res.results;
        total = res.count;
      } else {
        for (var p = 1; p <= 100; p++) {
          final res = await employeeService.fetchEmployees(
            q: _query,
            page: p,
            pageSize: 200,
            branchId: _branchId,
            departmentId: _departmentId,
            profileStatus: statusArg,
          );
          list = [...list, ...res.results];
          total = res.count;
          if (res.results.isEmpty || list.length >= res.count) break;
        }
      }
      if (!mounted) return;
      setState(() {
        _rows = list;
        _count = total;
        _values
          ..clear()
          ..addAll({for (final e in list) e.id: _valuesOf(e, _login)});
        _original
          ..clear()
          ..addAll({for (final e in list) e.id: Map.of(_valuesOf(e, _login))});
        _errors.clear();
        _saved.clear();
        _selected.clear();
        _gen++;
      });
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load employees'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
    });
    _load();
  }

  void _change(int id, String key, String value) {
    setState(() {
      _values[id] = {..._values[id]!, key: value};
      _saved.remove(id);
    });
  }

  Future<bool> _saveRow(int id) async {
    final v = _values[id]!;
    if (!_login && v['name']!.trim().isEmpty) {
      setState(() => _errors[id] = 'Name is required.');
      return false;
    }
    setState(() => _saving.add(id));
    try {
      final updated = await employeeService.updateEmployee(id, _payloadOf(v, _login));
      if (!mounted) return true;
      final fresh = updated['id'] != null ? _valuesOf(Employee.fromJson(updated), _login) : v;
      setState(() {
        if (updated['id'] != null) {
          final e = Employee.fromJson(updated);
          _rows = [for (final r in _rows) r.id == id ? e : r];
        }
        _values[id] = fresh;
        _original[id] = Map.of(fresh);
        _errors.remove(id);
        _saved.add(id);
        _gen++;
      });
      return true;
    } catch (e) {
      if (mounted) setState(() => _errors[id] = apiError(e, 'Could not save'));
      return false;
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  Future<void> _saveAll() async {
    final ids = _dirtyIds;
    var ok = 0;
    for (final id in ids) {
      if (await _saveRow(id)) ok++;
    }
    if (!mounted) return;
    final failed = ids.length - ok;
    if (ok > 0) showToast(context, 'Saved $ok employee${ok == 1 ? '' : 's'}');
    if (failed > 0) showToast(context, '$failed could not be saved — see the employees marked in red', error: true);
  }

  void _applyFill() {
    final field = _profileFields.firstWhere((f) => f.key == _fillKey);
    setState(() {
      for (final id in _selected) {
        _values[id] = {..._values[id]!, _fillKey: _fillValue};
        _saved.remove(id);
      }
      _gen++;
    });
    showToast(context,
        'Filled ${field.label.toLowerCase()} for ${_selected.length} row${_selected.length == 1 ? '' : 's'} — review and save');
  }

  /// "+ New department…": asks for a name, creates it and returns its id.
  Future<String?> _createDepartment() async {
    final name = await promptText(context, 'New department', hint: 'e.g. Sales, Quality, DevOps', confirm: 'Create and select');
    if (name == null || name.isEmpty) return null;
    try {
      final dept = await departmentService.createDepartment(name);
      if (!mounted) return null;
      setState(() {
        if (!_departments.any((d) => d.id == dept.id)) {
          _departments = [..._departments, dept]..sort((a, b) => a.name.compareTo(b.name));
        }
      });
      showToast(context, 'Department "${dept.name}" created');
      return '${dept.id}';
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not create the department'), error: true);
      return null;
    }
  }

  List<(String, String)> _options(String key) => switch (key) {
        'branch_id' => [for (final b in _branches) ('${b.id}', b.name)],
        'department_id' => [('', 'None'), for (final d in _departments) ('${d.id}', d.name), (_newDept, '+ New department…')],
        'employment_type' => _types,
        'gender' => _genders,
        _ => const [],
      };

  Widget _input(_Field f, String value, ValueChanged<String> onChanged, String keyPrefix) {
    switch (f.type) {
      case 'select':
        final options = _options(f.key);
        final known = options.any((o) => o.$1 == value);
        return DropdownButtonFormField<String>(
          key: ValueKey('$keyPrefix-${f.key}-$value-${options.length}'),
          value: known ? value : null,
          isExpanded: true,
          isDense: true,
          borderRadius: BorderRadius.circular(10),
          icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
          decoration: _dense(label: f.label),
          style: const TextStyle(fontSize: 13, color: PayColors.gray900),
          items: [
            for (final (v, text) in options)
              DropdownMenuItem(
                value: v,
                child: Text(text,
                    overflow: TextOverflow.ellipsis,
                    style: v == _newDept ? const TextStyle(color: PayColors.indigo600, fontWeight: FontWeight.w600) : null),
              ),
          ],
          onChanged: (v) async {
            if (v == _newDept) {
              final id = await _createDepartment();
              if (id != null) onChanged(id);
              if (mounted) setState(() => _gen++);
            } else if (v != null) {
              onChanged(v);
            }
          },
        );
      case 'date':
        return DateField(label: f.label, value: value, onChanged: onChanged);
      default:
        return TextFormField(
          key: ValueKey('$keyPrefix-${f.key}-$_gen'),
          initialValue: value,
          keyboardType: f.type == 'email'
              ? TextInputType.emailAddress
              : (f.type == 'phone' ? TextInputType.phone : TextInputType.text),
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13, color: PayColors.gray900),
          decoration: _dense(
            label: f.label,
            hint: f.key == 'email' ? 'name@company.com' : (f.key == 'phone' ? '+971 ...' : null),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _dirtyIds;
    final title = _login ? 'Bulk Login Details' : 'Bulk Profile';
    final allSelected = _rows.isNotEmpty && _rows.every((e) => _selected.contains(e.id));

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(),
            child: LayoutBuilder(builder: (context, constraints) {
              final pad = pagePadding(constraints.maxWidth);
              final phone = constraints.maxWidth < 640;
              final wide = constraints.maxWidth >= 700;
              final cols = _login ? (wide ? 2 : 1) : (constraints.maxWidth >= 1100 ? 4 : (constraints.maxWidth >= 860 ? 3 : (wide ? 2 : 1)));
              final header = <Widget>[
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back to bulk actions',
                      onPressed: () => context.go('/admin/employees/bulk'),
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
                      child: Icon(_login ? Icons.key_outlined : Icons.groups_outlined,
                          size: 18, color: PayColors.indigo600),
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
                                    fontSize: phone ? 17 : 19,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                    color: PayColors.gray900)),
                          ),
                          Text(
                            _login
                                ? 'Edit the email and phone each employee signs in with. Changes save only when you press Save.'
                                : 'Edit profile details below. Changes save only when you press Save.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                BulkExcelBar(kind: _login ? 'login' : 'profile', onDone: () => _load(force: true)),
                const SizedBox(height: 10),
                _filters(constraints.maxWidth >= 900),
                const SizedBox(height: 10),
                if (!_login && _selected.isNotEmpty) ...[_fillBar(constraints.maxWidth >= 900), const SizedBox(height: 10)],
                if (!_login && _rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 32,
                          height: 30,
                          child: Checkbox(
                            value: allSelected,
                            activeColor: PayColors.indigo600,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                _selected.addAll(_rows.map((e) => e.id));
                              } else {
                                _selected.clear();
                              }
                            }),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text('Select all ($_count)',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray600)),
                      ],
                    ),
                  ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
                  ),
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.groups_outlined, size: 16, color: PayColors.gray400),
                        const SizedBox(width: 8),
                        Text(_loading ? 'Loading employees...' : 'No employees match these filters.',
                            style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
                      ],
                    ),
                  ),
              ];
              final footer = <Widget>[
                if (_login && _count > _pageSize)
                  PaginationBar(
                    page: _page,
                    total: _count,
                    pageSize: _pageSize,
                    onPage: (p) {
                      setState(() => _page = p);
                      _load();
                    },
                  ),
                if (!_login && _count > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('$_count employee${_count == 1 ? '' : 's'}',
                        style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
                  ),
              ];
              return ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(pad),
                itemCount: header.length + _rows.length + footer.length,
                itemBuilder: (context, i) {
                  if (i < header.length) return header[i];
                  final r = i - header.length;
                  if (r < _rows.length) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _card(_rows[r], cols),
                    );
                  }
                  return footer[r - _rows.length];
                },
              );
            }),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.bottomCenter,
          child: dirty.isEmpty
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
                            child: Text('${dirty.length} employee${dirty.length == 1 ? '' : 's'} changed',
                                style: const TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray700)),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: PayColors.gray600,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            onPressed: _saving.isNotEmpty ? null : () => _load(),
                            child: const Text('Discard'),
                          ),
                          const SizedBox(width: 4),
                          payButton('Save all (${dirty.length})',
                              icon: Icons.save_outlined, busy: _saving.isNotEmpty, onPressed: _saveAll),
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
    Widget select<T>(T value, String hint, List<(T, String)> options, ValueChanged<T?> onChanged) => Semantics(
          label: hint,
          child: DropdownButtonFormField<T>(
            value: value,
            isExpanded: true,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
            decoration: _dense(hint: hint),
            style: const TextStyle(fontSize: 13, color: PayColors.gray900),
            items: [for (final (v, t) in options) DropdownMenuItem<T>(value: v, child: Text(t, overflow: TextOverflow.ellipsis))],
            onChanged: onChanged,
          ),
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
        [(null, 'All departments'), for (final d in _departments) (d.id, d.name)], (v) => _filter(() => _departmentId = v));
    final status = select<String>(
      _status,
      _login ? 'All login statuses' : 'All profiles',
      _login
          ? const [('', 'All login statuses'), ('UNSET', 'Without login'), ('SET', 'With login')]
          : const [('', 'All profiles'), ('INCOMPLETE', 'Incomplete profiles'), ('COMPLETE', 'Complete profiles')],
      (v) => _filter(() => _status = v ?? ''),
    );
    if (wide) {
      return Row(
        children: [
          Expanded(flex: 3, child: search),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: branch),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: dept),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: status),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        const SizedBox(height: 8),
        Row(children: [Expanded(child: branch), const SizedBox(width: 8), Expanded(child: dept)]),
        const SizedBox(height: 8),
        status,
      ],
    );
  }

  Widget _fillBar(bool wide) {
    final field = _profileFields.firstWhere((f) => f.key == _fillKey);
    final fieldSelect = Semantics(
      label: 'Field',
      child: DropdownButtonFormField<String>(
        value: _fillKey,
        isExpanded: true,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
        decoration: _dense(label: 'Field').copyWith(fillColor: Colors.white, filled: true),
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        items: [
          for (final f in _profileFields)
            if (f.fill) DropdownMenuItem(value: f.key, child: Text(f.label)),
        ],
        onChanged: (v) => setState(() {
          _fillKey = v ?? _fillKey;
          _fillValue = '';
        }),
      ),
    );
    final valueInput = KeyedSubtree(
      key: ValueKey('fill-$_fillKey'),
      child: _input(field, _fillValue, (v) => setState(() => _fillValue = v), 'fill'),
    );
    final label = Text('${_selected.length} selected · set',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: PayColors.indigo900));
    final clear = TextButton(
      style: TextButton.styleFrom(
        foregroundColor: PayColors.gray500,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      onPressed: () => setState(_selected.clear),
      child: const Text('Clear'),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: PayColors.indigo50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PayColors.indigo200),
      ),
      child: wide
          ? Row(
              children: [
                const Icon(Icons.format_paint_outlined, size: 16, color: PayColors.indigo600),
                const SizedBox(width: 6),
                label,
                const SizedBox(width: 10),
                SizedBox(width: 200, child: fieldSelect),
                const SizedBox(width: 8),
                Expanded(child: valueInput),
                const SizedBox(width: 8),
                payButton('Fill', onPressed: _applyFill),
                clear,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [Expanded(child: label), clear]),
                const SizedBox(height: 6),
                fieldSelect,
                const SizedBox(height: 8),
                valueInput,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: payButton('Fill', onPressed: _applyFill)),
              ],
            ),
    );
  }

  Widget _card(Employee e, int cols) {
    final v = _values[e.id];
    if (v == null) return const SizedBox.shrink();
    final isDirty = !_same(v, _original[e.id]);
    final error = _errors[e.id];
    final color = error != null ? PayColors.red50 : (isDirty ? PayColors.amber50 : Colors.white);
    final border = error != null ? PayColors.red200 : (isDirty ? PayColors.amber200 : PayColors.gray100);

    Widget status;
    if (_saving.contains(e.id)) {
      status = const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2));
    } else if (isDirty) {
      status = payButton('Save', color: PayColors.emerald600, onPressed: () => _saveRow(e.id));
    } else if (_saved.contains(e.id)) {
      status = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check, size: 14, color: PayColors.emerald600),
          SizedBox(width: 3),
          Text('Saved', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.emerald600)),
        ],
      );
    } else {
      status = const SizedBox.shrink();
    }

    final inputs = [
      for (final f in _fields) _input(f, v[f.key] ?? '', (val) => _change(e.id, f.key, val), 'row-${e.id}'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 10, 10),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!_login)
                SizedBox(
                  width: 34,
                  height: 30,
                  child: Checkbox(
                    value: _selected.contains(e.id),
                    activeColor: PayColors.indigo600,
                    visualDensity: VisualDensity.compact,
                    onChanged: (_) => setState(() {
                      if (!_selected.remove(e.id)) _selected.add(e.id);
                    }),
                  ),
                )
              else
                const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () => context.go('/admin/employees/${e.id}'),
                  child: Text.rich(
                    TextSpan(
                      text: e.name,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
                      children: [
                        TextSpan(
                          text: '  #${e.employeeCode}',
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w400, fontFamily: 'monospace', color: PayColors.gray500),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_login)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: e.portalEnabled
                      ? const PayBadge('ACTIVE', PayColors.indigo50, PayColors.indigo700)
                      : const PayBadge('NO LOGIN', PayColors.gray100, PayColors.gray600),
                ),
              status,
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 0, 0),
              child: Text(error, style: const TextStyle(fontSize: 11.5, color: PayColors.red600)),
            ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 8 * (cols - 1)) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final input in inputs) SizedBox(width: w, child: input)],
              );
            }),
          ),
        ],
      ),
    );
  }
}
