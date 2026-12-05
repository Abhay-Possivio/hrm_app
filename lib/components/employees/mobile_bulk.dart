// Port of features/admin/employees/MobileBulkSection.tsx (Bulk Edit ›
// Mobile Punch Setup): pick employees on this page, choose what to change
// (mobile punch on/off, where, live location, locations), and apply to all of
// them at once. Each row shows the employee's current mobile punch setup.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
}

class MobileBulkSection extends StatefulWidget {
  const MobileBulkSection({super.key, required this.employees, required this.onDone});

  /// The employees on the current Bulk Edit page.
  final List<Employee> employees;
  final VoidCallback onDone;

  @override
  State<MobileBulkSection> createState() => _MobileBulkSectionState();
}

class _MobileBulkSectionState extends State<MobileBulkSection> {
  Map<int, EmployeeMobile> _info = {};
  List<AdminLocation> _locations = const [];
  final Set<int> _selected = {};

  // "" = keep as is
  String _enabled = '';
  String _mode = '';
  String _live = '';
  final Set<int> _locIds = {};
  bool _replace = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    mobileAdminService.listLocations().then((l) {
      if (mounted) setState(() => _locations = l);
    }).catchError((_) {});
    _loadInfo();
  }

  @override
  void didUpdateWidget(covariant MobileBulkSection old) {
    super.didUpdateWidget(old);
    if (old.employees != widget.employees) {
      _selected.clear();
      _loadInfo();
    }
  }

  /// Each employee's current setup (one call per employee on this page).
  Future<void> _loadInfo() async {
    final rows = await Future.wait([
      for (final e in widget.employees)
        mobileAdminService.getEmployee(e.id).then<MapEntry<int, EmployeeMobile>?>((d) => MapEntry(e.id, d)).catchError((_) => null),
    ]);
    if (!mounted) return;
    setState(() => _info = {for (final r in rows) if (r != null) r.key: r.value});
  }

  Future<void> _apply() async {
    if (_selected.isEmpty) {
      showToast(context, 'Select at least one employee.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await mobileAdminService.bulk(
        employeeIds: _selected.toList(),
        enabled: _enabled.isEmpty ? null : _enabled == 'on',
        mode: _mode.isEmpty ? null : _mode,
        liveTracking: _live.isEmpty ? null : _live == 'on',
        addLocationIds: _locIds.toList(),
        replaceLocations: _replace,
      );
      if (!mounted) return;
      showToast(context, 'Updated $updated employee${updated == 1 ? '' : 's'}');
      widget.onDone();
      _loadInfo();
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not update'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final emps = widget.employees;
    final allSelected = emps.isNotEmpty && emps.every((e) => _selected.contains(e.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // What to change
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _K.indigo50.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _K.indigo200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.smartphone_rounded, size: 18, color: _K.indigo600),
                  const SizedBox(width: 8),
                  Text(
                    'Apply to selected employees (${_selected.length})',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 600 ? 3 : 1;
                  final w = (c.maxWidth - 12 * (cols - 1)) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: w,
                        child: _Choice(
                          label: 'Mobile punch',
                          value: _enabled,
                          options: const [('', 'Keep as is'), ('on', 'Allow'), ('off', 'Turn off')],
                          onChanged: (v) => setState(() => _enabled = v),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _Choice(
                          label: 'Where',
                          value: _mode,
                          options: const [
                            ('', 'Keep as is'),
                            ('ZONE', 'Only at work locations'),
                            ('ANYWHERE', 'Anywhere (field staff)'),
                          ],
                          onChanged: (v) => setState(() => _mode = v),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _Choice(
                          label: 'Live location',
                          value: _live,
                          options: const [('', 'Keep as is'), ('on', 'On'), ('off', 'Off')],
                          onChanged: (v) => setState(() => _live = v),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              const Text('LOCATIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.gray500)),
              const SizedBox(height: 6),
              if (_locations.isEmpty)
                Row(
                  children: [
                    const Text('No locations. ', style: TextStyle(fontSize: 13, color: _K.gray500)),
                    InkWell(
                      onTap: () => context.go('/admin/attendance/settings'),
                      child: const Text('Add one',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.indigo600)),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final l in _locations)
                      FilterChip(
                        label: Text(l.name),
                        selected: _locIds.contains(l.id),
                        selectedColor: _K.indigo50,
                        checkmarkColor: _K.indigo600,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: _locIds.contains(l.id) ? _K.indigo700 : _K.gray600,
                        ),
                        onSelected: (v) => setState(() => v ? _locIds.add(l.id) : _locIds.remove(l.id)),
                      ),
                  ],
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _replace,
                title: const Text('Replace their current locations', style: TextStyle(fontSize: 13)),
                onChanged: (v) => setState(() => _replace = v ?? false),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _K.indigo600,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: (_saving || _selected.isEmpty) ? null : _apply,
                  child: Text(
                    _saving ? 'Applying...' : 'Apply to ${_selected.length} selected',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Employees
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _K.gray100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CheckboxListTile(
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: allSelected,
                title: const Text('Select all on this page', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _selected.addAll(emps.map((e) => e.id));
                  } else {
                    _selected.clear();
                  }
                }),
              ),
              const Divider(height: 1, color: _K.gray100),
              for (final e in emps)
                _EmployeeRow(
                  employee: e,
                  info: _info[e.id],
                  selected: _selected.contains(e.id),
                  onToggle: () => setState(() => _selected.contains(e.id) ? _selected.remove(e.id) : _selected.add(e.id)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmployeeRow extends StatelessWidget {
  const _EmployeeRow({required this.employee, required this.info, required this.selected, required this.onToggle});

  final Employee employee;
  final EmployeeMobile? info;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final e = employee;
    final m = info;
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _K.gray50))),
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(value: selected, onChanged: (_) => onToggle()),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => context.go('/admin/employees/${e.id}'),
                  child: Text(e.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.indigo600)),
                ),
                Text('#${e.employeeCode} · ${e.branchName}', style: const TextStyle(fontSize: 12, color: _K.gray500)),
                const SizedBox(height: 6),
                if (m == null)
                  const Text('…', style: TextStyle(color: _K.gray400))
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      m.enabled
                          ? _Tag(m.mode == 'ZONE' ? 'At work locations' : 'Anywhere', _K.emerald50, _K.emerald700, _K.emerald200)
                          : const _Tag('Mobile punch off', _K.gray50, _K.gray500, _K.gray200),
                      if (m.locations.isNotEmpty)
                        _Tag('📍 ${m.locations.map((l) => l.name).join(', ')}', _K.gray50, _K.gray600, _K.gray200),
                      m.liveTracking
                          ? const _Tag('Live location on', _K.indigo50, _K.indigo700, _K.indigo200)
                          : const _Tag('Live location off', _K.gray50, _K.gray500, _K.gray200),
                      e.portalEnabled
                          ? const _Tag('App login ready', _K.emerald50, _K.emerald700, _K.emerald200)
                          : const _Tag('No login yet', _K.amber50, _K.amber700, _K.amber200),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.value, required this.options, required this.onChanged});

  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.gray500)),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _K.gray200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _K.indigo500),
            ),
          ),
          style: const TextStyle(fontSize: 13.5, color: _K.gray900),
          items: [for (final (v, text) in options) DropdownMenuItem(value: v, child: Text(text))],
          onChanged: (v) => onChanged(v ?? ''),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.bg, this.fg, this.border);

  final String text;
  final Color bg;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: border)),
      child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}