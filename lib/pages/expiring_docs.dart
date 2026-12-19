// Port of features/admin/documents/ExpiringDocumentsPage.tsx (/admin/documents, People › Documents):
// every employee's documents in one place (pick an employee, add or edit), plus everything expired or
// expiring soon. /admin/documents?view=expiring opens the Expiring list (from the payroll dashboard),
// ?employee=ID opens that employee.
//
// Compact layout:
//   Header (one line): icon · Documents · subtitle | By employee / Expiring tabs
//   By employee: people list (300 px) beside the employee's documents on wide screens
//   Expiring: title + count | range picker · one row per document (employee · document · expiry · actions)

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/documents/emp_documents.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/document_service.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const emerald600 = Color(0xFF059669);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
}

const _ranges = <(int, String)>[
  (0, 'Expired only'),
  (30, 'Expired or within 30 days'),
  (60, 'Expired or within 60 days'),
  (90, 'Expired or within 90 days'),
  (180, 'Expired or within 6 months'),
];

BoxDecoration get _cardBox => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _K.gray100),
    );

const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

class ExpiringDocumentsPage extends StatefulWidget {
  const ExpiringDocumentsPage({super.key, this.view, this.employeeId});

  /// "expiring" opens the Expiring list; anything else the By employee view.
  final String? view;
  final int? employeeId;

  @override
  State<ExpiringDocumentsPage> createState() => _ExpiringDocumentsPageState();
}

class _ExpiringDocumentsPageState extends State<ExpiringDocumentsPage> {
  late bool _expiringView = widget.view == 'expiring';
  late int? _selectedId = widget.employeeId;

  // By employee
  final _search = TextEditingController();
  Timer? _debounce;
  List<Employee> _people = const [];
  int _peopleCount = 0;
  bool _peopleLoading = true;
  int _peopleLoadId = 0;
  Employee? _selected;

  // Expiring
  List<EmployeeDocument> _rows = const [];
  int _days = 60;
  bool _loading = true;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _loadPeople();
    _load();
    if (_selectedId != null) _fetchSelected(_selectedId!);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadPeople() async {
    final id = ++_peopleLoadId;
    setState(() => _peopleLoading = true);
    try {
      final q = _search.text.trim();
      final page = await employeeService.fetchEmployees(q: q.isEmpty ? null : q, pageSize: 100);
      if (mounted && id == _peopleLoadId) {
        setState(() {
          _people = page.results;
          _peopleCount = page.count;
        });
      }
    } catch (e) {
      if (mounted && id == _peopleLoadId) showToast(context, apiError(e, 'Could not load employees'), error: true);
    } finally {
      if (mounted && id == _peopleLoadId) setState(() => _peopleLoading = false);
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _loadPeople);
  }

  /// The chosen employee may not be in the current search results (opened from the Expiring list).
  Future<void> _fetchSelected(int id) async {
    for (final e in _people) {
      if (e.id == id) {
        setState(() => _selected = e);
        return;
      }
    }
    try {
      final e = await employeeService.fetchEmployeeById(id);
      if (mounted && _selectedId == id) setState(() => _selected = e);
    } catch (_) {
      if (mounted && _selectedId == id) setState(() => _selected = null);
    }
  }

  void _open(int employeeId) {
    setState(() {
      _expiringView = false;
      _selectedId = employeeId;
      _selected = null;
    });
    _fetchSelected(employeeId);
  }

  void _closeEmployee() => setState(() {
        _selectedId = null;
        _selected = null;
      });

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final rows = await documentService.expiring(days: _days);
      if (mounted && id == _loadId) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load documents'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  Future<void> _download(EmployeeDocument d) async {
    try {
      await documentService.download(d);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pad = width >= 640 ? 20.0 : 12.0;
        final phone = width < 640;
        final wide = width >= 900;
        final tabs = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ViewTab(
              icon: Icons.groups_outlined,
              label: 'By employee',
              selected: !_expiringView,
              onTap: () => setState(() => _expiringView = false),
            ),
            const SizedBox(width: 6),
            _ViewTab(
              icon: Icons.event_busy_outlined,
              label: 'Expiring',
              selected: _expiringView,
              onTap: () => setState(() => _expiringView = true),
            ),
          ],
        );
        return RefreshIndicator(
          onRefresh: _expiringView ? _load : _loadPeople,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _K.indigo50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _K.indigo100),
                    ),
                    child: const Icon(Icons.assignment_late_outlined, size: 18, color: _K.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Documents',
                              style: TextStyle(
                                  fontSize: phone ? 17 : 19,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: _K.gray900)),
                        ),
                        const Text(
                          'Passports, visas, Emirates IDs, labour cards and insurance: add them here for any employee, '
                          'and see what needs renewing.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500),
                        ),
                      ],
                    ),
                  ),
                  if (!phone) ...[const SizedBox(width: 10), tabs],
                ],
              ),
              if (phone) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: tabs)],
              const SizedBox(height: 12),
              if (_expiringView)
                _expiringCard(wide)
              else if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 300, child: _peopleCard(maxListHeight: 560)),
                    const SizedBox(width: 12),
                    Expanded(child: _employeePanel(showBack: false)),
                  ],
                )
              else if (_selectedId != null)
                _employeePanel(showBack: true)
              else
                _peopleCard(),
            ],
          ),
        );
      },
    );
  }

  // ── By employee ──

  Widget _peopleCard({double? maxListHeight}) {
    final list = Column(
      children: [
        if (!_peopleLoading && _people.isEmpty)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('No employees found.', style: TextStyle(fontSize: 12.5, color: _K.gray500)),
          ),
        for (var i = 0; i < _people.length; i++) ...[
          if (i > 0) _divider,
          _personRow(_people[i]),
        ],
      ],
    );
    return Container(
      decoration: _cardBox,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 13),
              decoration: fieldDecoration(
                hint: 'Search name or staff number',
                prefixIcon: const Icon(Icons.search, size: 17, color: _K.gray400),
              ).copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              _peopleLoading
                  ? 'Loading...'
                  : _peopleCount > _people.length
                      ? 'Showing ${_people.length} of $_peopleCount. Search to narrow down.'
                      : '$_peopleCount employee${_peopleCount == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 11, color: _K.gray500),
            ),
          ),
          if (_peopleLoading)
            const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
          else
            _divider,
          if (maxListHeight != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: SingleChildScrollView(child: list),
            )
          else
            list,
        ],
      ),
    );
  }

  Widget _personRow(Employee e) {
    final on = e.id == _selectedId;
    final details = [
      '#${e.employeeCode}',
      if (e.branchName.isNotEmpty) e.branchName,
      if (!e.isActive) 'inactive',
    ].join(' · ');
    return Material(
      color: on ? _K.indigo50 : Colors.white,
      child: InkWell(
        onTap: () => _open(e.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600, color: on ? _K.indigo700 : _K.gray900)),
                    Text(details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: _K.gray500)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: on ? _K.indigo500 : _K.gray300),
            ],
          ),
        ),
      ),
    );
  }

  Widget _employeePanel({required bool showBack}) {
    final e = _selected;
    return Container(
      decoration: _cardBox,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: _selectedId == null
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.touch_app_outlined, size: 18, color: _K.gray400),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Choose an employee to see and add their documents.',
                        style: TextStyle(fontSize: 12.5, color: _K.gray500)),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (e == null)
                  const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
                else ...[
                  Row(
                    children: [
                      if (showBack)
                        IconButton(
                          tooltip: 'All employees',
                          onPressed: _closeEmployee,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18, color: _K.gray600),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _K.gray900)),
                            Text(
                              [
                                '#${e.employeeCode}',
                                if (e.branchName.isNotEmpty) e.branchName,
                                if ((e.designation ?? '').isNotEmpty) e.designation!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: _K.indigo600,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        onPressed: () => context.go('/admin/employees/${e.id}?tab=documents'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 14),
                        label: const Text('Open profile'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1, thickness: 1, color: _K.gray100),
                  const SizedBox(height: 10),
                  EmployeeDocumentsTab(key: ValueKey('docs-${e.id}'), employeeId: e.id),
                ],
              ],
            ),
    );
  }

  // ── Expiring ──

  Widget _expiringCard(bool wide) {
    return Container(
      decoration: _cardBox,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(TextSpan(
                    text: 'Expired or expiring',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900),
                    children: [
                      TextSpan(
                        text: '  ${_rows.length} document${_rows.length == 1 ? '' : 's'}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray400),
                      ),
                    ],
                  )),
                ),
                SizedBox(
                  width: wide ? 240 : 190,
                  child: Semantics(
                    label: 'Show',
                    child: DropdownButtonFormField<int>(
                      value: _days,
                      isExpanded: true,
                      isDense: true,
                      borderRadius: BorderRadius.circular(10),
                      icon: const Icon(Icons.expand_more_rounded, size: 18, color: _K.gray500),
                      decoration: fieldDecoration().copyWith(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      ),
                      style: const TextStyle(fontSize: 12.5, color: _K.gray900),
                      items: [
                        for (final (v, label) in _ranges)
                          DropdownMenuItem(value: v, child: Text(label, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) {
                        if (v == null || v == _days) return;
                        setState(() => _days = v);
                        _load();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
          else
            _divider,
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(_loading ? Icons.hourglass_empty_rounded : Icons.verified_outlined,
                      size: 16, color: _loading ? _K.gray400 : _K.emerald600),
                  const SizedBox(width: 8),
                  Text(
                    _loading ? 'Loading...' : 'Nothing expiring. All documents are valid.',
                    style: const TextStyle(fontSize: 12.5, color: _K.gray500),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < _rows.length; i++) ...[
              if (i > 0) _divider,
              _row(_rows[i], wide),
            ],
        ],
      ),
    );
  }

  Widget _row(EmployeeDocument d, bool wide) {
    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(d.employeeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
        Text('#${d.employeeCode}', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: _K.gray500)),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (d.hasFile)
          IconButton(
            tooltip: 'Download',
            onPressed: () => _download(d),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.download_outlined, size: 18, color: _K.gray500),
          ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: _K.indigo600,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          onPressed: () => _open(d.employeeId),
          child: const Text('Renew / edit'),
        ),
      ],
    );
    return InkWell(
      onTap: () => _open(d.employeeId),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        child: wide
            ? Row(
                children: [
                  SizedBox(width: 220, child: who),
                  const SizedBox(width: 12),
                  Expanded(child: DocumentTitle(doc: d)),
                  const SizedBox(width: 12),
                  ExpiryBadge(doc: d),
                  const SizedBox(width: 6),
                  actions,
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        who,
                        const SizedBox(height: 4),
                        DocumentTitle(doc: d),
                        const SizedBox(height: 4),
                        ExpiryBadge(doc: d),
                      ],
                    ),
                  ),
                  actions,
                ],
              ),
      ),
    );
  }
}

class _ViewTab extends StatelessWidget {
  const _ViewTab({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: BorderSide(color: selected ? _K.indigo600 : _K.gray200),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _K.indigo600 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: selected ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: selected ? Colors.white : _K.gray600),
                const SizedBox(width: 5),
                Text(label,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600, color: selected ? Colors.white : _K.gray600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
