// Port of features/admin/payroll/PayrollSettingsPage.tsx and PayrollSettingsPanel.tsx
// (/admin/payroll/settings): how pay is calculated for the whole company.
// Company rules, pay components, salary templates, social insurance, bank file
// and accounting codes, gratuity rule, company bank accounts, payslip and
// letter texts, and how each leave type is paid. Users without the "Payroll
// settings" permission can look but not change anything.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/payroll/settings_cards.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _kinds = {'EARNING': 'Earning', 'DEDUCTION': 'Deduction', 'BENEFIT': 'Employer-paid benefit'};

class PayrollSettingsPage extends StatefulWidget {
  const PayrollSettingsPage({super.key});

  @override
  State<PayrollSettingsPage> createState() => _PayrollSettingsPageState();
}

class _PayrollSettingsPageState extends State<PayrollSettingsPage> {
  PayrollSettings? _saved;

  /// The form: a copy of the saved settings with the user's changes.
  Map<String, dynamic> _s = {};

  /// Bumped on every load / save so text fields show the new values.
  int _version = 0;
  List<PayComponentFull> _components = const [];
  List<SocialSchemeFull> _schemes = const [];
  bool _saving = false;
  String? _error;

  late final bool _canEdit =
      (Provider.of<AuthStore>(context, listen: false).user ?? const <String, dynamic>{}).canPayrollSettings;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _apply(PayrollSettings s) {
    _saved = s;
    _s = Map<String, dynamic>.from(s.json);
    _s['account_codes'] = Map<String, dynamic>.from(s.json['account_codes'] is Map ? s.json['account_codes'] as Map : const {});
    _version++;
  }

  Future<void> _reload() async {
    try {
      final results = await Future.wait([
        payrollService.getSettings(),
        payrollService.listComponentsFull(),
        payrollService.listSchemesFull(),
      ]);
      if (!mounted) return;
      setState(() {
        _apply(results[0] as PayrollSettings);
        _components = results[1] as List<PayComponentFull>;
        _schemes = results[2] as List<SocialSchemeFull>;
      });
    } catch (e) {
      if (!mounted) return;
      final message = apiError(e, 'Could not load payroll settings');
      setState(() => _error = message);
      showToast(context, message, error: true);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final body = Map<String, dynamic>.from(_s)
      ..remove('gratuity_rule')
      ..remove('account_labels')
      ..remove('arabic_font_available')
      ..remove('gratuity_customised');
    for (final k in ['pay_day', 'annual_leave_days']) {
      body[k] = int.tryParse('${body[k]}') ?? body[k];
    }
    try {
      final s = await payrollService.saveSettings(body);
      if (!mounted) return;
      setState(() => _apply(s));
      showToast(context, 'Payroll settings saved');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Runs [fn], says [ok] and reloads; shows the error otherwise.
  Future<void> _guard(Future<void> Function() fn, String ok) async {
    try {
      await fn();
      if (mounted) showToast(context, ok);
      await _reload();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    }
  }

  void _set(String key, dynamic value) => setState(() => _s[key] = value);

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = pagePadding(constraints.maxWidth);
        final children = <Widget>[
          PayPageHeader(
            icon: Icons.tune_rounded,
            title: 'Payroll Settings',
            subtitle: 'How pay is calculated for the whole company.',
            onBack: () => context.go('/admin/payroll'),
          ),
          const SizedBox(height: 16),
        ];
        if (saved == null) {
          children.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(_error ?? 'Loading...',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
          ));
        } else {
          children.addAll([
            if (!_canEdit) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PayColors.amber50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PayColors.amber200),
                ),
                child: const Text(
                  'You can view payroll settings. Ask a company admin for the Payroll settings permission to change them.',
                  style: TextStyle(fontSize: 13, color: PayColors.amber700),
                ),
              ),
              const SizedBox(height: 16),
            ],
            _rulesCard(),
            const SizedBox(height: 16),
            _ComponentsCard(components: _components, canEdit: _canEdit, guard: _guard),
            const SizedBox(height: 16),
            SalaryTemplatesCard(components: _components, canEdit: _canEdit),
            const SizedBox(height: 16),
            _schemesCard(),
            const SizedBox(height: 16),
            _bankFileCard(saved),
            const SizedBox(height: 16),
            GratuityRuleCard(
              key: ValueKey('gratuity-$_version'),
              settings: saved,
              canEdit: _canEdit,
              onSaved: (s) => setState(() => _apply(s)),
            ),
            const SizedBox(height: 16),
            BankAccountsCard(canEdit: _canEdit),
            const SizedBox(height: 16),
            PdfLettersCard(
              key: ValueKey('letters-$_version'),
              settings: saved,
              canEdit: _canEdit,
              onSaved: (s) => setState(() => _apply(s)),
            ),
            const SizedBox(height: 16),
            LeaveTypesCard(canEdit: _canEdit),
            const SizedBox(height: 32),
          ]);
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: children,
          ),
        );
      },
    );
  }

  // ── Company rules ──

  Widget _text(String label, String key, {bool number = false, int? maxLength, bool upper = false}) {
    return TextFormField(
      key: ValueKey('$_version-$key'),
      initialValue: '${_s[key] ?? ''}',
      enabled: _canEdit,
      maxLength: maxLength,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
      textCapitalization: upper ? TextCapitalization.characters : TextCapitalization.none,
      onChanged: (v) => _s[key] = upper ? v.toUpperCase() : v,
      style: const TextStyle(fontSize: 14, color: PayColors.gray900),
      decoration: fieldDecoration().copyWith(labelText: label, counterText: ''),
    );
  }

  Widget _select(String label, String key, List<(String, String)> options) {
    return IgnorePointer(
      ignoring: !_canEdit,
      child: LabeledSelect<String>(
        label: label,
        value: '${_s[key] ?? ''}',
        options: options,
        onChanged: (v) => _set(key, v),
      ),
    );
  }

  Widget _toggle(String label, String key) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, color: PayColors.gray800))),
          Switch(value: _s[key] == true, onChanged: _canEdit ? (v) => _set(key, v) : null),
        ],
      ),
    );
  }

  Widget _rulesCard() {
    const gap = SizedBox(height: 12);
    return PayCard(
      children: [
        const Text('Company payroll rules', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        gap,
        _select('Country', 'country', payrollCountries),
        gap,
        Row(
          children: [
            Expanded(child: _text('Currency', 'currency', maxLength: 3, upper: true)),
            const SizedBox(width: 10),
            Expanded(child: _text('Pay day of the month', 'pay_day', number: true)),
          ],
        ),
        gap,
        _select('Daily rate is the monthly salary divided by', 'day_basis', const [
          ('THIRTY', '30 days'),
          ('CALENDAR', 'Days in the month'),
          ('WORKING', 'Scheduled working days'),
        ]),
        gap,
        Row(
          children: [
            Expanded(child: _text('Working hours per day', 'hours_per_day', number: true)),
            const SizedBox(width: 10),
            Expanded(child: _text('Annual leave days per year', 'annual_leave_days', number: true)),
          ],
        ),
        gap,
        _select('Overtime is paid on', 'ot_basis', const [
          ('BASIC', 'Basic salary'),
          ('GROSS', 'Components marked "overtime"'),
        ]),
        gap,
        const Text('OVERTIME RATES',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: PayColors.gray500)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _text('Normal day', 'ot_normal_rate', number: true)),
            const SizedBox(width: 8),
            Expanded(child: _text('Rest day', 'ot_rest_day_rate', number: true)),
            const SizedBox(width: 8),
            Expanded(child: _text('Holiday', 'ot_holiday_rate', number: true)),
          ],
        ),
        const Divider(height: 28, color: PayColors.gray100),
        _toggle('Deduct absent days', 'deduct_absence'),
        _toggle('Deduct half of a half day', 'deduct_half_day'),
        _toggle('Deduct unpaid leave days', 'deduct_unpaid_leave'),
        _toggle('Deduct late minutes (hourly rate)', 'deduct_late'),
        _toggle('A second person must approve payroll and settlements', 'require_second_approval'),
        _toggle('Salary changes need approval before they apply', 'require_revision_approval'),
        if (_s['country'] == 'AE') ...[
          const Divider(height: 20, color: PayColors.gray100),
          _text('WPS employer ID (MoHRE establishment number)', 'wps_employer_id', maxLength: 20),
          gap,
          _text('Company bank routing code', 'wps_bank_routing', maxLength: 20),
        ],
        if (_canEdit) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: payButton('Save rules', icon: Icons.save_outlined, busy: _saving, onPressed: _save),
          ),
        ],
      ],
    );
  }

  // ── Social insurance ──

  Widget _schemesCard() {
    final country = '${_s['country'] ?? 'AE'}';
    final countryName = payrollCountries.where((c) => c.$1 == country).firstOrNull?.$2 ?? country;
    final schemes = [for (final x in _schemes) if (x.country == country) x];
    return PayCard(
      children: [
        Text('Social insurance · $countryName',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        const SizedBox(height: 2),
        const Text('Rates change often. Check each rate with the official authority, then switch the scheme on.',
            style: TextStyle(fontSize: 12, color: PayColors.gray500)),
        if (_canEdit) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              payButton('Add country defaults',
                  icon: Icons.verified_user_outlined,
                  outlined: true,
                  onPressed: () => _guard(() => payrollService.seedSchemes(country), 'Country defaults added (switched off)')),
              payButton('Add scheme',
                  icon: Icons.add,
                  color: PayColors.gray900,
                  onPressed: () => _guard(
                      () => payrollService.createScheme({
                            'name': 'New scheme',
                            'country': country,
                            'applies_to': 'NATIONAL',
                            'employee_rate': '0',
                            'employer_rate': '0',
                            'effective_from': dateKey(DateTime.now()),
                            'is_active': false,
                          }),
                      'Scheme added')),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (schemes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('No schemes for this country yet.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: PayColors.gray400)),
          )
        else
          for (final x in schemes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SchemeCard(key: ValueKey('scheme-${x.id}-$_version'), scheme: x, canEdit: _canEdit, guard: _guard),
            ),
      ],
    );
  }

  // ── Bank file and accounting ──

  Widget _bankFileCard(PayrollSettings saved) {
    final labels = saved.accountLabels;
    final codes = _s['account_codes'] as Map<String, dynamic>;
    return PayCard(
      children: [
        const Text('Bank file and accounting',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        const SizedBox(height: 2),
        const Text('The bank file is downloaded from an approved payroll run; the journal from Reports.',
            style: TextStyle(fontSize: 12, color: PayColors.gray500)),
        const SizedBox(height: 12),
        _select('Bank payment file', 'bank_file_format', const [
          ('GENERIC', 'Generic bank transfer CSV'),
          ('MUDAD', 'KSA Mudad / WPS salary file'),
        ]),
        const SizedBox(height: 12),
        for (final e in labels.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextFormField(
              key: ValueKey('$_version-code-${e.key}'),
              initialValue: '${codes[e.key] ?? ''}',
              enabled: _canEdit,
              maxLength: 30,
              onChanged: (v) => codes[e.key] = v,
              style: const TextStyle(fontSize: 14, color: PayColors.gray900),
              decoration: fieldDecoration().copyWith(labelText: e.value, counterText: ''),
            ),
          ),
        if (_canEdit)
          Align(alignment: Alignment.centerLeft, child: payButton('Save', busy: _saving, onPressed: _save)),
      ],
    );
  }
}

// ── Pay components ──────────────────────────────────────────────────────────

const _flags = [
  ('in_ot_base', 'Overtime'),
  ('in_social_base', 'Social ins.'),
  ('in_gratuity_base', 'Gratuity'),
  ('in_leave_pay', 'Leave pay'),
];

class _ComponentsCard extends StatefulWidget {
  const _ComponentsCard({required this.components, required this.canEdit, required this.guard});

  final List<PayComponentFull> components;
  final bool canEdit;
  final Future<void> Function(Future<void> Function() fn, String ok) guard;

  @override
  State<_ComponentsCard> createState() => _ComponentsCardState();
}

class _ComponentsCardState extends State<_ComponentsCard> {
  final _name = TextEditingController();
  final _formula = TextEditingController();
  String _kind = 'EARNING';

  @override
  void dispose() {
    _name.dispose();
    _formula.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    final formula = _formula.text.trim();
    final code = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '_');
    await widget.guard(() async {
      await payrollService.createComponent({
        'name': name,
        'code': code.length > 20 ? code.substring(0, 20) : code,
        'kind': _kind,
        'order': widget.components.length,
        if (formula.isNotEmpty) ...{'calc': 'FORMULA', 'formula': formula},
      });
      _name.clear();
      _formula.clear();
    }, 'Component added');
  }

  Future<void> _delete(PayComponentFull c) async {
    if (await confirmDialog(context, 'Delete "${c.name}"? If salaries use it, it is switched off instead.',
        confirm: 'Delete', danger: true)) {
      await widget.guard(() => payrollService.deleteComponent(c.id), 'Removed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final codes = [for (final c in widget.components) if (c.calc != 'FORMULA') c.code].take(2).join(' + ');
    return PayCard(
      children: [
        const Text('Pay components', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        const SizedBox(height: 2),
        const Text('The parts of a salary. Ticks decide which parts count for overtime, social insurance and gratuity.',
            style: TextStyle(fontSize: 12, color: PayColors.gray500)),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
          child: DividedList(children: [for (final c in widget.components) _row(c)]),
        ),
        if (widget.canEdit) ...[
          const SizedBox(height: 14),
          const Text('ADD A COMPONENT',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: PayColors.gray500)),
          const SizedBox(height: 8),
          LabeledTextField(label: 'Name', controller: _name, hint: 'e.g. Food allowance', onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          LabeledSelect<String>(
            label: 'Type',
            value: _kind,
            options: const [
              ('EARNING', 'Earning'),
              ('DEDUCTION', 'Monthly deduction'),
              ('BENEFIT', 'Employer-paid benefit (e.g. medical insurance)'),
            ],
            onChanged: (v) => setState(() => _kind = v ?? _kind),
          ),
          const SizedBox(height: 8),
          LabeledTextField(
            label: 'Formula (optional)',
            controller: _formula,
            maxLength: 255,
            monospace: true,
            hint: '(${codes.isEmpty ? 'BASIC' : codes}) * 5%',
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: payButton('Add',
                icon: Icons.add, color: PayColors.gray900, onPressed: _name.text.trim().isEmpty ? null : _add),
          ),
        ],
      ],
    );
  }

  Widget _row(PayComponentFull c) {
    final amount = switch (c.calc) {
      'PERCENT_BASIC' => '${c.percent}% of basic',
      'FORMULA' => '= ${c.formula}',
      _ => 'Fixed',
    };
    return Opacity(
      opacity: c.isActive ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: c.name,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900),
                      children: [
                        if (c.isBasic)
                          const TextSpan(
                            text: '  BASIC',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.indigo600),
                          ),
                      ],
                    ),
                  ),
                ),
                const Text('Active', style: TextStyle(fontSize: 11, color: PayColors.gray500)),
                Switch(
                  value: c.isActive,
                  onChanged: !widget.canEdit || c.isBasic
                      ? null
                      : (v) => widget.guard(() => payrollService.updateComponent(c.id, {'is_active': v}), 'Saved'),
                ),
                if (widget.canEdit && !c.isBasic)
                  IconButton(
                    tooltip: 'Delete ${c.name}',
                    onPressed: () => _delete(c),
                    icon: const Icon(Icons.delete_outline, size: 20, color: PayColors.gray400),
                  ),
              ],
            ),
            Text('${_kinds[c.kind] ?? c.kind} · $amount',
                style: TextStyle(fontSize: 12, color: PayColors.gray600, fontFamily: c.calc == 'FORMULA' ? 'monospace' : null)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (key, label) in _flags)
                  FilterChip(
                    label: Text(label, style: const TextStyle(fontSize: 12)),
                    selected: c.flag(key),
                    showCheckmark: true,
                    visualDensity: VisualDensity.compact,
                    selectedColor: PayColors.indigo50,
                    checkmarkColor: PayColors.indigo600,
                    side: const BorderSide(color: PayColors.gray200),
                    tooltip: '${c.name} counts for $label',
                    onSelected: !widget.canEdit || c.kind == 'BENEFIT'
                        ? null
                        : (v) => widget.guard(() => payrollService.updateComponent(c.id, {key: v}), 'Saved'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── One social insurance scheme ─────────────────────────────────────────────

class _SchemeCard extends StatefulWidget {
  const _SchemeCard({super.key, required this.scheme, required this.canEdit, required this.guard});

  final SocialSchemeFull scheme;
  final bool canEdit;
  final Future<void> Function(Future<void> Function() fn, String ok) guard;

  @override
  State<_SchemeCard> createState() => _SchemeCardState();
}

class _SchemeCardState extends State<_SchemeCard> {
  late final Map<String, dynamic> _v = Map<String, dynamic>.from(widget.scheme.json);
  late final _name = TextEditingController(text: widget.scheme.name);
  late final _employee = TextEditingController(text: widget.scheme.employeeRate);
  late final _employer = TextEditingController(text: widget.scheme.employerRate);
  late final _cap = TextEditingController(text: widget.scheme.maxBase);

  @override
  void dispose() {
    for (final c in [_name, _employee, _employer, _cap]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _current => {
        ..._v,
        'name': _name.text,
        'employee_rate': _employee.text,
        'employer_rate': _employer.text,
        'max_base': _cap.text.trim().isEmpty ? null : _cap.text.trim(),
      };

  bool get _dirty {
    final s = widget.scheme;
    final c = _current;
    return c['name'] != s.name ||
        c['employee_rate'] != s.employeeRate ||
        c['employer_rate'] != s.employerRate ||
        (c['max_base'] ?? '') != s.maxBase ||
        c['applies_to'] != s.appliesTo ||
        (c['effective_from'] ?? '') != s.effectiveFrom ||
        c['is_active'] != s.isActive ||
        c['prorate_by_days'] != s.prorateByDays ||
        c['freeze_until_year_end'] != s.freezeUntilYearEnd;
  }

  Future<void> _save() async {
    final body = _current;
    if (body['is_active'] == true && !widget.scheme.isActive) body['note'] = '';
    await widget.guard(() => payrollService.updateScheme(widget.scheme.id, body), 'Scheme saved');
  }

  Future<void> _delete() async {
    if (await confirmDialog(context, 'Delete "${widget.scheme.name}"?', confirm: 'Delete', danger: true)) {
      await widget.guard(() => payrollService.deleteScheme(widget.scheme.id), 'Scheme deleted');
    }
  }

  Widget _num(String label, TextEditingController c, {String? hint}) => TextField(
        controller: c,
        enabled: widget.canEdit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 14),
        decoration: fieldDecoration(hint: hint).copyWith(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PayColors.gray50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PayColors.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  enabled: edit,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  decoration: fieldDecoration().copyWith(labelText: 'Scheme name', fillColor: Colors.white),
                ),
              ),
              const SizedBox(width: 6),
              Column(
                children: [
                  const Text('On', style: TextStyle(fontSize: 11, color: PayColors.gray500)),
                  Switch(value: _v['is_active'] == true, onChanged: edit ? (v) => setState(() => _v['is_active'] = v) : null),
                ],
              ),
            ],
          ),
          if (widget.scheme.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(widget.scheme.note, style: const TextStyle(fontSize: 11.5, color: PayColors.amber700)),
            ),
          const SizedBox(height: 10),
          IgnorePointer(
            ignoring: !edit,
            child: LabeledSelect<String>(
              label: 'Applies to',
              value: '${_v['applies_to'] ?? ''}',
              options: nationalityGroups,
              onChanged: (v) => setState(() => _v['applies_to'] = v),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _num('Employee %', _employee)),
              const SizedBox(width: 8),
              Expanded(child: _num('Employer %', _employer)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: _num('Salary cap', _cap, hint: 'None')),
              const SizedBox(width: 8),
              Expanded(
                child: IgnorePointer(
                  ignoring: !edit,
                  child: DateField(
                    label: 'From',
                    value: '${_v['effective_from'] ?? ''}',
                    clearable: false,
                    onChanged: (v) => setState(() => _v['effective_from'] = v),
                  ),
                ),
              ),
            ],
          ),
          for (final (key, label) in [
            ('prorate_by_days', 'Count only paid days of the month'),
            ('freeze_until_year_end', 'Salary changes count from next calendar year'),
          ])
            CheckboxListTile(
              value: _v[key] == true,
              onChanged: edit ? (v) => setState(() => _v[key] = v ?? false) : null,
              activeColor: PayColors.indigo600,
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(label, style: const TextStyle(fontSize: 12.5, color: PayColors.gray600)),
            ),
          if (edit)
            Row(
              children: [
                if (_dirty) payButton('Save', color: PayColors.emerald600, onPressed: _save),
                const Spacer(),
                IconButton(
                  tooltip: 'Delete ${widget.scheme.name}',
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline, size: 20, color: PayColors.gray400),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
