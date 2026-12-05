// Ports of the Payroll › Settings cards: SalaryTemplatesCard.tsx,
// BankAccountsCard.tsx, GratuityRuleCard.tsx, PdfLettersCard.tsx and
// LeaveTypesCard.tsx.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _title = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900);
const _help = TextStyle(fontSize: 12, color: PayColors.gray500);

String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// A small number box used inside sentences ("15 days at 100 %").
class _NumBox extends StatelessWidget {
  const _NumBox({required this.value, required this.onChanged, required this.enabled, this.width = 70, this.hint, this.label});

  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final double width;
  final String? hint;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextFormField(
        // Keyed by its place only, so typing keeps the focus.
        key: ValueKey(label),
        initialValue: value,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        // Applied when the field loses focus or the keyboard's done is pressed.
        onFieldSubmitted: onChanged,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        onChanged: onChanged,
        style: const TextStyle(fontSize: 14),
        decoration: fieldDecoration(hint: hint).copyWith(
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        ),
      ),
    );
  }
}

// ── Salary templates ────────────────────────────────────────────────────────

class SalaryTemplatesCard extends StatefulWidget {
  const SalaryTemplatesCard({super.key, required this.components, required this.canEdit});

  final List<PayComponentFull> components;
  final bool canEdit;

  @override
  State<SalaryTemplatesCard> createState() => _SalaryTemplatesCardState();
}

class _SalaryTemplatesCardState extends State<SalaryTemplatesCard> {
  List<SalaryTemplate> _rows = const [];
  final _name = TextEditingController();
  final Map<int, TextEditingController> _amounts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await payrollService.listTemplates();
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  List<PayComponentFull> get _fixed => [for (final c in widget.components) if (c.isActive && c.calc == 'FIXED') c];

  TextEditingController _amount(int id) => _amounts.putIfAbsent(id, TextEditingController.new);

  Future<void> _add() async {
    try {
      await payrollService.createTemplate(_name.text.trim(), [
        for (final c in _fixed)
          (componentId: c.id, amount: _amount(c.id).text.trim().isEmpty ? '0' : _amount(c.id).text.trim()),
      ]);
      if (!mounted) return;
      showToast(context, 'Template saved');
      setState(() {
        _name.clear();
        for (final c in _amounts.values) {
          c.clear();
        }
      });
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    }
  }

  Future<void> _delete(SalaryTemplate t) async {
    if (!await confirmDialog(context, 'Delete template "${t.name}"?', confirm: 'Delete', danger: true)) return;
    try {
      await payrollService.deleteTemplate(t.id);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final c in widget.components) c.id: c.name};
    final fixed = _fixed;
    final canAdd = _name.text.trim().isNotEmpty && fixed.any((c) => c.isBasic && amountOf(_amount(c.id).text) > 0);
    return PayCard(
      children: [
        const Text('Salary templates', style: _title),
        const SizedBox(height: 2),
        const Text('A ready salary for a job, e.g. "Driver". Pick it on an employee\'s Salary tab to fill the amounts.',
            style: _help),
        if (_rows.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
            child: DividedList(children: [
              for (final t in _rows)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.name,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                            Text(
                              t.lines.map((l) => '${names[l.componentId] ?? 'Component'} ${fmtMoney(l.amount)}').join(' · '),
                              style: _help,
                            ),
                          ],
                        ),
                      ),
                      if (widget.canEdit)
                        IconButton(
                          tooltip: 'Delete ${t.name}',
                          onPressed: () => _delete(t),
                          icon: const Icon(Icons.delete_outline, size: 20, color: PayColors.gray400),
                        ),
                    ],
                  ),
                ),
            ]),
          ),
        ],
        if (widget.canEdit) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray200)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LabeledTextField(
                  label: 'Template name',
                  controller: _name,
                  maxLength: 80,
                  hint: 'e.g. Driver',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in fixed)
                      SizedBox(
                        width: 140,
                        child: LabeledTextField(
                          label: c.name,
                          controller: _amount(c.id),
                          hint: '0.00',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: payButton('Add template', icon: Icons.add, color: PayColors.gray900, onPressed: canAdd ? _add : null),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ── Company bank accounts ───────────────────────────────────────────────────

class BankAccountsCard extends StatefulWidget {
  const BankAccountsCard({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<BankAccountsCard> createState() => _BankAccountsCardState();
}

class _BankAccountsCardState extends State<BankAccountsCard> {
  List<CompanyBankAccount> _rows = const [];
  final _name = TextEditingController();
  final _bank = TextEditingController();
  final _iban = TextEditingController();
  final _routing = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _bank, _iban, _routing]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await payrollService.listAccounts();
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  Future<void> _guard(Future<void> Function() fn, String ok) async {
    try {
      await fn();
      if (mounted) showToast(context, ok);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = [for (final a in _rows) if (a.isActive) a];
    return PayCard(
      children: [
        const Text('Company bank accounts', style: _title),
        const SizedBox(height: 2),
        const Text('Accounts salaries are paid from. Pick one on a payroll run: its routing code goes in the WPS file.',
            style: _help),
        if (active.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
            child: DividedList(children: [
              for (final a in active)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                text: a.name,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900),
                                children: [
                                  if (a.isDefault)
                                    const TextSpan(
                                      text: '  DEFAULT',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: PayColors.indigo600),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              [
                                if (a.bankName.isNotEmpty) a.bankName,
                                if (a.ibanMasked.isNotEmpty) a.ibanMasked,
                                if (a.routingCode.isNotEmpty) 'routing ${a.routingCode}',
                              ].join(' · '),
                              style: _help,
                            ),
                          ],
                        ),
                      ),
                      if (widget.canEdit && !a.isDefault)
                        IconButton(
                          tooltip: 'Make ${a.name} the default',
                          onPressed: () => _guard(() => payrollService.updateAccount(a.id, {'is_default': true}), 'Default changed'),
                          icon: const Icon(Icons.star_border, size: 20, color: PayColors.gray400),
                        ),
                      if (widget.canEdit)
                        IconButton(
                          tooltip: 'Delete ${a.name}',
                          onPressed: () async {
                            if (await confirmDialog(context, 'Remove "${a.name}"?', confirm: 'Remove', danger: true)) {
                              await _guard(() => payrollService.deleteAccount(a.id), 'Removed');
                            }
                          },
                          icon: const Icon(Icons.delete_outline, size: 20, color: PayColors.gray400),
                        ),
                    ],
                  ),
                ),
            ]),
          ),
        ],
        if (widget.canEdit) ...[
          const SizedBox(height: 12),
          LabeledTextField(
            label: 'Name',
            controller: _name,
            maxLength: 80,
            hint: 'e.g. ENBD salary account',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          LabeledTextField(label: 'Bank', controller: _bank, maxLength: 100),
          const SizedBox(height: 8),
          LabeledTextField(
            label: 'IBAN',
            controller: _iban,
            maxLength: 40,
            monospace: true,
            textCapitalization: TextCapitalization.characters,
          ),
          const SizedBox(height: 8),
          LabeledTextField(label: 'Routing code', controller: _routing, maxLength: 20),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: payButton(
              'Add',
              icon: Icons.add,
              color: PayColors.gray900,
              onPressed: _name.text.trim().isEmpty
                  ? null
                  : () => _guard(() async {
                        await payrollService.createAccount({
                          'name': _name.text.trim(),
                          'bank_name': _bank.text.trim(),
                          'iban': _iban.text.trim().toUpperCase(),
                          'routing_code': _routing.text.trim(),
                        });
                        for (final c in [_name, _bank, _iban, _routing]) {
                          c.clear();
                        }
                      }, 'Account added'),
            ),
          ),
        ],
      ],
    );
  }
}

// ── End-of-service gratuity ─────────────────────────────────────────────────

class GratuityRuleCard extends StatefulWidget {
  const GratuityRuleCard({super.key, required this.settings, required this.canEdit, required this.onSaved});

  final PayrollSettings settings;
  final bool canEdit;
  final ValueChanged<PayrollSettings> onSaved;

  @override
  State<GratuityRuleCard> createState() => _GratuityRuleCardState();
}

class _GratuityRuleCardState extends State<GratuityRuleCard> {
  late GratuityRule _rule = widget.settings.gratuityRule;

  /// Bumped when rows are added or removed, so the number boxes start fresh.
  int _gen = 0;

  double _d(String v) => double.tryParse(v) ?? 0;

  Future<void> _save(GratuityRule? value) async {
    try {
      final s = await payrollService.saveSettings({'gratuity_rule': value?.toJson()});
      widget.onSaved(s);
      if (mounted) showToast(context, value != null ? 'Gratuity rule saved' : 'Country default restored');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save the gratuity rule'), error: true);
    }
  }

  void _setTier(int i, {double? days, double? Function()? upTo}) {
    final tiers = [
      for (final (j, t) in _rule.tiers.indexed)
        j == i ? (upToYears: upTo != null ? upTo() : t.upToYears, days: days ?? t.days) : t,
    ];
    setState(() => _rule = _rule.copyWith(tiers: tiers));
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit;
    final tiers = _rule.tiers;
    final dirty = !_rule.sameAs(widget.settings.gratuityRule);
    const text = TextStyle(fontSize: 14, color: PayColors.gray700);
    return PayCard(
      children: [
        const Text('End-of-service gratuity', style: _title),
        const SizedBox(height: 2),
        Text(
          '${widget.settings.gratuityCustomised ? 'Your company rule.' : 'Country default — check it against the labour law.'} '
          'Paid on the components ticked "Gratuity" above. Unpaid leave is not counted as service.',
          style: _help,
        ),
        const SizedBox(height: 12),
        for (final (i, t) in tiers.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                _NumBox(label: 'g$_gen-tier-$i-days', value: _num(t.days), enabled: edit, onChanged: (v) => _setTier(i, days: _d(v))),
                const Text('days of pay per year', style: text),
                if (i < tiers.length - 1) ...[
                  const Text('for the first', style: text),
                  _NumBox(
                    label: 'g$_gen-tier-$i-years',
                    value: t.upToYears == null ? '' : _num(t.upToYears!),
                    enabled: edit,
                    onChanged: (v) => _setTier(i, upTo: () => v.isEmpty ? null : _d(v)),
                  ),
                  const Text('years', style: text),
                ] else
                  Text(tiers.length > 1 ? 'after that' : 'for every year', style: text),
                if (edit && tiers.length > 1)
                  IconButton(
                    tooltip: 'Remove tier',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final rest = [for (final (j, x) in tiers.indexed) if (j != i) x];
                      rest[rest.length - 1] = (upToYears: null, days: rest.last.days);
                      setState(() {
                        _gen++;
                        _rule = _rule.copyWith(tiers: rest);
                      });
                    },
                    icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                  ),
              ],
            ),
          ),
        if (edit && tiers.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: PayColors.indigo600, padding: EdgeInsets.zero),
              onPressed: () {
                final next = [
                  ...tiers.sublist(0, tiers.length - 1),
                  (upToYears: 5.0, days: tiers.last.days),
                  (upToYears: null, days: 30.0),
                ];
                setState(() {
                  _gen++;
                  _rule = _rule.copyWith(tiers: next);
                });
              },
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add a tier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 8,
          children: [
            const Text('Only after', style: text),
            _NumBox(
              label: 'min-years',
              value: _num(_rule.minYears),
              enabled: edit,
              onChanged: (v) => setState(() => _rule = _rule.copyWith(minYears: _d(v))),
            ),
            const Text('years', style: text),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 8,
          children: [
            const Text('Daily pay = monthly ÷', style: text),
            _NumBox(
              label: 'divisor',
              value: _num(_rule.dayDivisor),
              enabled: edit,
              onChanged: (v) => setState(() => _rule = _rule.copyWith(dayDivisor: _d(v))),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 8,
          children: [
            const Text('Cap at', style: text),
            _NumBox(
              label: 'cap',
              value: _rule.capMonths == null ? '' : _num(_rule.capMonths!),
              hint: 'None',
              enabled: edit,
              onChanged: (v) => setState(() => _rule = _rule.copyWith(capMonths: () => v.isEmpty ? null : _d(v))),
            ),
            const Text('months of pay', style: text),
          ],
        ),
        const SizedBox(height: 14),
        const Text('When the employee resigns',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        const SizedBox(height: 6),
        if (_rule.resignation.isEmpty) const Text('Full gratuity is paid on resignation.', style: _help),
        for (final (i, (from, share)) in _rule.resignation.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                const Text('From', style: text),
                _NumBox(
                  label: 'g$_gen-res-$i-from',
                  value: _num(from),
                  enabled: edit,
                  onChanged: (v) => setState(() => _rule = _rule.copyWith(resignation: [
                        for (final (j, r) in _rule.resignation.indexed) j == i ? (_d(v), r.$2) : r,
                      ])),
                ),
                const Text('years: pay', style: text),
                _NumBox(
                  label: 'g$_gen-res-$i-share',
                  value: '${(share * 100).round()}',
                  enabled: edit,
                  onChanged: (v) => setState(() => _rule = _rule.copyWith(resignation: [
                        for (final (j, r) in _rule.resignation.indexed) j == i ? (r.$1, _d(v) / 100) : r,
                      ])),
                ),
                const Text('%', style: text),
                if (edit)
                  IconButton(
                    tooltip: 'Remove step',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _gen++;
                      _rule = _rule.copyWith(resignation: [
                        for (final (j, r) in _rule.resignation.indexed)
                          if (j != i) r,
                      ]);
                    }),
                    icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                  ),
              ],
            ),
          ),
        if (edit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: PayColors.indigo600, padding: EdgeInsets.zero),
              onPressed: () => setState(() {
                _gen++;
                _rule = _rule.copyWith(resignation: [..._rule.resignation, (0.0, 1.0)]);
              }),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add a step', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ),
        if (edit && (dirty || widget.settings.gratuityCustomised)) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (dirty) payButton('Save gratuity rule', onPressed: () => _save(_rule)),
              if (widget.settings.gratuityCustomised)
                payButton('Use country default', icon: Icons.restore, outlined: true, onPressed: () async {
                  if (await confirmDialog(context, 'Go back to the country default rule?', confirm: 'Yes')) _save(null);
                }),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Payslips and letters ────────────────────────────────────────────────────

class PdfLettersCard extends StatefulWidget {
  const PdfLettersCard({super.key, required this.settings, required this.canEdit, required this.onSaved});

  final PayrollSettings settings;
  final bool canEdit;
  final ValueChanged<PayrollSettings> onSaved;

  @override
  State<PdfLettersCard> createState() => _PdfLettersCardState();
}

class _PdfLettersCardState extends State<PdfLettersCard> {
  late bool _arabic = widget.settings.flag('pdf_arabic');
  late final _nameAr = TextEditingController(text: widget.settings.str('company_name_ar'));
  late final _footer = TextEditingController(text: widget.settings.str('letter_footer'));
  late final _cert = TextEditingController(text: widget.settings.str('certificate_text'));
  late final _certAr = TextEditingController(text: widget.settings.str('certificate_text_ar'));
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_nameAr, _footer, _cert, _certAr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final s = await payrollService.saveSettings({
        'pdf_arabic': _arabic,
        'company_name_ar': _nameAr.text.trim(),
        'letter_footer': _footer.text.trim(),
        'certificate_text': _cert.text,
        'certificate_text_ar': _certAr.text,
      });
      widget.onSaved(s);
      if (mounted) showToast(context, 'Saved');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _area(String label, TextEditingController c, {bool rtl = false, String? hint}) => TextField(
        controller: c,
        enabled: widget.canEdit,
        minLines: 3,
        maxLines: 8,
        maxLength: 3000,
        textDirection: rtl ? TextDirection.rtl : null,
        style: const TextStyle(fontSize: 14),
        decoration: fieldDecoration(hint: hint).copyWith(labelText: label, alignLabelWithHint: true, counterText: ''),
      );

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit;
    return PayCard(
      children: [
        const Text('Payslips and letters', style: _title),
        const SizedBox(height: 2),
        const Text('Applies to payslip PDFs, final settlement statements and salary certificates.', style: _help),
        const SizedBox(height: 8),
        Row(
          children: [
            Switch(value: _arabic, onChanged: edit ? (v) => setState(() => _arabic = v) : null),
            const SizedBox(width: 6),
            const Text('English and Arabic', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray700)),
          ],
        ),
        if (_arabic && !widget.settings.arabicFontAvailable)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PayColors.amber50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PayColors.amber200),
            ),
            child: const Text(
              'The server has no font that can draw Arabic, so PDFs stay in English. Ask your server admin to install the '
              'free DejaVu or Noto Arabic fonts (or put a .ttf file in backend/core/fonts).',
              style: TextStyle(fontSize: 12, color: PayColors.amber900),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _nameAr,
          enabled: edit,
          maxLength: 255,
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontSize: 14),
          decoration: fieldDecoration().copyWith(labelText: 'Company name in Arabic', counterText: ''),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _footer,
          enabled: edit,
          maxLength: 255,
          style: const TextStyle(fontSize: 14),
          decoration: fieldDecoration(hint: 'e.g. Trade licence 123456 · P.O. Box 1234, Dubai')
              .copyWith(labelText: 'Footer line', counterText: ''),
        ),
        const SizedBox(height: 10),
        _area('Salary certificate text (blank = the standard text)', _cert,
            hint: 'This is to certify that {name} (employee code {code}) is employed with {company} as {designation} '
                'since {joining_date}...'),
        if (_arabic) ...[
          const SizedBox(height: 10),
          _area('Salary certificate text in Arabic (blank = the standard text)', _certAr, rtl: true),
        ],
        const SizedBox(height: 8),
        const Text(
          'You can use: {name} {code} {company} {designation} {joining_date} {monthly_salary} {currency} {purpose} {date}',
          style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: PayColors.gray500),
        ),
        if (edit) ...[
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: payButton('Save', busy: _saving, onPressed: _save)),
        ],
      ],
    );
  }
}

// ── Leave types ─────────────────────────────────────────────────────────────

class LeaveTypesCard extends StatefulWidget {
  const LeaveTypesCard({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<LeaveTypesCard> createState() => _LeaveTypesCardState();
}

class _LeaveTypesCardState extends State<LeaveTypesCard> {
  List<LeaveTypePay> _types = const [];
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await payrollService.listLeaveTypes();
      if (mounted) {
        setState(() {
          _types = t;
          _version++;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _types = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PayCard(
      children: [
        const Text('Leave types', style: _title),
        const SizedBox(height: 2),
        const Text(
          'How each leave type is paid. UAE defaults: sick leave 15 days full pay then 30 days half pay (unpaid during '
          'probation); maternity 45 days full pay then 15 days half pay. Steps count per calendar year.',
          style: _help,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
          child: DividedList(
            empty: 'No leave types.',
            children: [
              for (final t in _types)
                _LeaveTypeRow(key: ValueKey('lt-${t.id}-$_version'), type: t, canEdit: widget.canEdit, onSaved: _load),
            ],
          ),
        ),
      ],
    );
  }
}

class _LeaveTypeRow extends StatefulWidget {
  const _LeaveTypeRow({super.key, required this.type, required this.canEdit, required this.onSaved});

  final LeaveTypePay type;
  final bool canEdit;
  final VoidCallback onSaved;

  @override
  State<_LeaveTypeRow> createState() => _LeaveTypeRowState();
}

class _LeaveTypeRowState extends State<_LeaveTypeRow> {
  late LeaveTypePay _v = widget.type;

  /// Bumped when steps are added or removed, so the number boxes start fresh.
  int _gen = 0;

  Future<void> _save() async {
    try {
      await payrollService.updateLeaveType(_v);
      if (mounted) showToast(context, '${_v.name} saved');
      widget.onSaved();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    }
  }

  void _setStep(int i, {int? days, int? pay}) {
    setState(() => _v = _v.copyWith(payTiers: [
          for (final (j, s) in _v.payTiers.indexed) j == i ? (days ?? s.$1, pay ?? s.$2) : s,
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit;
    final steps = _v.payTiers;
    const text = TextStyle(fontSize: 13.5, color: PayColors.gray700);
    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(value: value, onChanged: edit ? onChanged : null, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray600)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_v.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
              ),
              if (edit && !_v.sameAs(widget.type)) payButton('Save', color: PayColors.emerald600, onPressed: _save),
            ],
          ),
          Wrap(
            spacing: 12,
            children: [
              toggle('Paid', _v.isPaid, (v) => setState(() => _v = _v.copyWith(isPaid: v))),
              toggle('Annual leave balance', _v.isAnnual, (v) => setState(() => _v = _v.copyWith(isAnnual: v))),
              toggle('Unpaid in probation', _v.unpaidInProbation,
                  (v) => setState(() => _v = _v.copyWith(unpaidInProbation: v))),
            ],
          ),
          if (_v.isPaid) ...[
            const SizedBox(height: 6),
            if (steps.isEmpty) const Text('Every day paid in full.', style: _help),
            for (final (i, (days, pay)) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Text(i == 0 ? 'First' : 'then', style: text),
                    _NumBox(
                      label: '${widget.type.id}-$_gen-step-$i-days',
                      value: '$days',
                      enabled: edit,
                      width: 60,
                      onChanged: (v) => _setStep(i, days: int.tryParse(v) ?? days),
                    ),
                    const Text('days at', style: text),
                    _NumBox(
                      label: '${widget.type.id}-$_gen-step-$i-pay',
                      value: '$pay',
                      enabled: edit,
                      width: 60,
                      onChanged: (v) => _setStep(i, pay: int.tryParse(v) ?? pay),
                    ),
                    const Text('%', style: text),
                    if (edit)
                      IconButton(
                        tooltip: 'Remove step',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() {
                          _gen++;
                          _v = _v.copyWith(payTiers: [
                            for (final (j, s) in steps.indexed)
                              if (j != i) s,
                          ]);
                        }),
                        icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                      ),
                  ],
                ),
              ),
            if (steps.isNotEmpty) const Text('then unpaid', style: _help),
            if (edit && steps.length < 5)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: PayColors.indigo600, padding: EdgeInsets.zero),
                  onPressed: () => setState(() {
                    _gen++;
                    _v = _v.copyWith(payTiers: [...steps, (15, steps.isEmpty ? 100 : 50)]);
                  }),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add pay step', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
