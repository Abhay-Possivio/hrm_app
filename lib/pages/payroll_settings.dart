// Port of features/admin/payroll/PayrollSettingsPage.tsx and PayrollSettingsPanel.tsx
// (/admin/payroll/settings): how pay is calculated for the whole company.
// Company rules, pay components, salary templates, social insurance, bank file
// and accounting codes, gratuity rule, company bank accounts, payslip and
// letter texts, and how each leave type is paid. Users without the "Payroll
// settings" permission can look but not change anything.
//
// Compact layout:
//   Pinned top: ← · icon · Payroll Settings · [View only]
//               jump chips: Rules · Components · Templates · Social insurance · Bank file · …
//   Cards: label-left / control-right rows, two columns on wide screens, grouped under small caps headings
//   Pinned bottom (only while changed): Unsaved changes · Discard · Save changes
//   (company rules and the bank file / accounting codes are saved together, as before)

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

// Tailwind colors this page uses beyond PayColors.
class _C {
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red700 = Color(0xFFB91C1C);
}

const _maxWidth = 1100.0;
const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);

const _titleStyle = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3, color: PayColors.gray900);
const _subStyle = TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500);
const _groupStyle = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: PayColors.gray400);
const _labelStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

/// Compact input decoration on top of the shared field style.
InputDecoration _compact({String? hint, String? suffix, bool white = false}) {
  final d = fieldDecoration(hint: hint).copyWith(
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    suffixText: suffix,
    suffixStyle: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
    counterText: '',
  );
  return white ? d.copyWith(filled: true, fillColor: Colors.white) : d;
}

/// Small caps group heading inside a card.
Widget _group(String title) => Container(
      width: double.infinity,
      color: PayColors.gray50,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Semantics(header: true, child: Text(title.toUpperCase(), style: _groupStyle)),
    );

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

// ── Page ────────────────────────────────────────────────────────────────────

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

  /// True while the rules / bank file form differs from what is saved.
  bool _dirty = false;
  String? _error;

  late final bool _canEdit =
      (Provider.of<AuthStore>(context, listen: false).user ?? const <String, dynamic>{}).canPayrollSettings;

  static const _nav = [
    'Rules',
    'Components',
    'Templates',
    'Social insurance',
    'Bank file',
    'Gratuity',
    'Bank accounts',
    'Letters',
    'Leave pay',
  ];
  final _keys = [for (final _ in _nav) GlobalKey()];

  /// Keys that are not part of the rules form (managed elsewhere or read only).
  static const _notCompared = {
    'gratuity_rule',
    'account_labels',
    'arabic_font_available',
    'gratuity_customised',
    'account_codes',
  };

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
    _dirty = false;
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
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiError(e, 'Could not load payroll settings'));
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

  // ── Change tracking ──

  bool _computeDirty() {
    final saved = _saved;
    if (saved == null) return false;
    String norm(Object? v) => v == null ? '' : '$v'.trim();
    bool same(Object? a, Object? b) {
      final x = double.tryParse(norm(a)), y = double.tryParse(norm(b));
      if (x != null && y != null) return x == y;
      return norm(a) == norm(b);
    }

    for (final k in _s.keys) {
      if (_notCompared.contains(k)) continue;
      if (!same(_s[k], saved.json[k])) return true;
    }
    final codes = _s['account_codes'] as Map<String, dynamic>;
    final old = saved.json['account_codes'] is Map ? saved.json['account_codes'] as Map : const {};
    for (final k in {...codes.keys, ...old.keys}) {
      if (!same(codes[k], old[k])) return true;
    }
    return false;
  }

  /// After a keystroke: rebuild only when the dirty state flips.
  void _touch() {
    final d = _computeDirty();
    if (d != _dirty) setState(() => _dirty = d);
  }

  void _set(String key, dynamic value) => setState(() {
        _s[key] = value;
        _dirty = _computeDirty();
      });

  void _scrollTo(int i) {
    final ctx = _keys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    if (saved == null && _error == null) return const _Skeleton();

    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = pagePadding(constraints.maxWidth);
        final wide = constraints.maxWidth >= 640;
        Widget bounded(Widget child) => Center(
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: _maxWidth), child: child),
            );

        final sections = <Widget>[
          if (_error != null)
            _Notice(
              icon: Icons.error_outline_rounded,
              bg: _C.red50,
              border: _C.red200,
              fg: _C.red700,
              text: _error!,
              actionLabel: 'Retry',
              onAction: _reload,
            ),
          if (saved != null) ...[
            if (!_canEdit)
              const _Notice(
                icon: Icons.lock_outline_rounded,
                bg: PayColors.amber50,
                border: PayColors.amber200,
                fg: PayColors.amber700,
                text: 'You can view payroll settings. Ask a company admin for the Payroll settings permission to change them.',
              ),
            for (var i = 0; i < _nav.length; i++) KeyedSubtree(key: _keys[i], child: _section(i, saved)),
          ],
        ];

        final showBar = saved != null && _canEdit && _dirty;

        return Column(
          children: [
            // Pinned header + section chips
            Container(
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PayColors.gray100))),
              padding: EdgeInsets.fromLTRB(pad, wide ? 16 : 10, pad, 10),
              child: bounded(Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(wide),
                  if (saved != null) ...[const SizedBox(height: 10), _navBar()],
                ],
              )),
            ),

            // Cards
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, pad + 8),
                  child: bounded(Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        sections[i],
                      ],
                    ],
                  )),
                ),
              ),
            ),

            // Pinned save bar while the rules / bank file form is changed
            AnimatedSize(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.bottomCenter,
              child: !showBar
                  ? const SizedBox(width: double.infinity)
                  : Semantics(
                      liveRegion: true,
                      child: Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          border: Border(top: BorderSide(color: PayColors.gray200)),
                          boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))],
                        ),
                        padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                        child: SafeArea(
                          top: false,
                          child: bounded(Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(color: PayColors.indigo600, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  wide ? 'Unsaved changes to company rules or the bank file' : 'Unsaved changes',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray800),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: PayColors.gray600,
                                  visualDensity: VisualDensity.compact,
                                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                                onPressed: _saving ? null : () => setState(() => _apply(_saved!)),
                                child: const Text('Discard'),
                              ),
                              const SizedBox(width: 6),
                              payButton('Save changes',
                                  icon: Icons.save_outlined, busy: _saving, onPressed: _saving ? null : _save),
                            ],
                          )),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _section(int i, PayrollSettings saved) {
    switch (i) {
      case 0:
        return _rulesCard();
      case 1:
        return _ComponentsCard(components: _components, canEdit: _canEdit, guard: _guard);
      case 2:
        return SalaryTemplatesCard(components: _components, canEdit: _canEdit);
      case 3:
        return _schemesCard();
      case 4:
        return _bankFileCard(saved);
      case 5:
        return GratuityRuleCard(
          key: ValueKey('gratuity-$_version'),
          settings: saved,
          canEdit: _canEdit,
          onSaved: (s) => setState(() => _apply(s)),
        );
      case 6:
        return BankAccountsCard(canEdit: _canEdit);
      case 7:
        return PdfLettersCard(
          key: ValueKey('letters-$_version'),
          settings: saved,
          canEdit: _canEdit,
          onSaved: (s) => setState(() => _apply(s)),
        );
      default:
        return LeaveTypesCard(canEdit: _canEdit);
    }
  }

  Widget _header(bool wide) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Back to payroll',
          onPressed: () => context.go('/admin/payroll'),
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
          child: const Icon(Icons.tune_rounded, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Payroll Settings',
                  style: TextStyle(
                    fontSize: wide ? 19 : 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.25,
                    color: PayColors.gray900,
                  ),
                ),
              ),
              const Text(
                'How pay is calculated for the whole company.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _subStyle,
              ),
            ],
          ),
        ),
        if (!_canEdit) const PayBadge('View only', PayColors.gray100, PayColors.gray600),
      ],
    );
  }

  Widget _navBar() {
    return SizedBox(
      height: 28,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _nav.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) => _NavChip(label: _nav[i], onTap: () => _scrollTo(i)),
      ),
    );
  }

  // ── Company rules ──

  Widget _text(String key, {bool number = false, int? maxLength, bool upper = false, String? suffix, String? label}) {
    return Semantics(
      label: label,
      textField: true,
      child: TextFormField(
        key: ValueKey('$_version-$key'),
        initialValue: '${_s[key] ?? ''}',
        enabled: _canEdit && !_saving,
        maxLength: maxLength,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
        inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null,
        textCapitalization: upper ? TextCapitalization.characters : TextCapitalization.none,
        textAlign: number ? TextAlign.right : TextAlign.start,
        onChanged: (v) {
          _s[key] = upper ? v.toUpperCase() : v;
          _touch();
        },
        style: const TextStyle(fontSize: 13, color: PayColors.gray900, fontFeatures: _tabular),
        decoration: _compact(suffix: suffix),
      ),
    );
  }

  Widget _select(String key, List<(String, String)> options, {String? label}) => _Dropdown(
        value: '${_s[key] ?? ''}',
        options: options,
        enabled: _canEdit && !_saving,
        label: label,
        onChanged: (v) => _set(key, v),
      );

  Widget _toggle(String label, String key) => _ToggleRow(
        label: label,
        value: _s[key] == true,
        onChanged: _canEdit && !_saving ? (v) => _set(key, v) : null,
      );

  Widget _rulesCard() {
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        const _CardHead(
          title: 'Company payroll rules',
          subtitle: 'Country, pay day, daily rate, overtime and what is deducted.',
        ),
        _group('General'),
        _Grid(children: [
          _FieldRow(label: 'Country', width: 220, control: _select('country', payrollCountries, label: 'Country')),
          _FieldRow(
            label: 'Currency',
            width: 84,
            control: _text('currency', maxLength: 3, upper: true, label: 'Currency'),
          ),
          _FieldRow(
            label: 'Pay day of the month',
            width: 84,
            control: _text('pay_day', number: true, label: 'Pay day of the month'),
          ),
          _FieldRow(
            label: 'Working hours per day',
            width: 84,
            control: _text('hours_per_day', number: true, suffix: 'h', label: 'Working hours per day'),
          ),
          _FieldRow(
            label: 'Annual leave days per year',
            hint: 'Same as Leave Settings',
            width: 84,
            control: _text('annual_leave_days', number: true, suffix: 'd', label: 'Annual leave days per year'),
          ),
        ]),
        _group('Calculation'),
        _Grid(children: [
          _FieldRow(
            label: 'Daily rate is the monthly salary divided by',
            width: 220,
            control: _select('day_basis', const [
              ('THIRTY', '30 days'),
              ('CALENDAR', 'Days in the month'),
              ('WORKING', 'Scheduled working days'),
            ], label: 'Daily rate is the monthly salary divided by'),
          ),
          _FieldRow(
            label: 'Overtime is paid on',
            width: 220,
            control: _select('ot_basis', const [
              ('BASIC', 'Basic salary'),
              ('GROSS', 'Components marked "overtime"'),
            ], label: 'Overtime is paid on'),
          ),
          _FieldRow(
            label: 'Late minutes are deducted on',
            width: 220,
            control: _select('late_basis', const [
              ('FULL', 'Full salary (like absent days)'),
              ('BASIC', 'Basic salary'),
            ], label: 'Late minutes are deducted on'),
          ),
        ]),
        _group('Overtime rates'),
        _Grid(children: [
          _FieldRow(
            label: 'Normal day',
            width: 84,
            control: _text('ot_normal_rate', number: true, label: 'Overtime rate, normal day'),
          ),
          _FieldRow(
            label: 'Rest day',
            width: 84,
            control: _text('ot_rest_day_rate', number: true, label: 'Overtime rate, rest day'),
          ),
          _FieldRow(
            label: 'Holiday',
            width: 84,
            control: _text('ot_holiday_rate', number: true, label: 'Overtime rate, holiday'),
          ),
        ]),
        _group('Deductions'),
        _Grid(children: [
          _toggle('Deduct absent days', 'deduct_absence'),
          _toggle('Deduct half of a half day', 'deduct_half_day'),
          _toggle('Deduct unpaid leave days', 'deduct_unpaid_leave'),
          _toggle('Deduct late minutes (hourly rate)', 'deduct_late'),
          _toggle('Deduct late return from lunch (hourly rate)', 'deduct_late_after_lunch'),
        ]),
        _group('Approvals'),
        _Grid(children: [
          _toggle('A second person must approve payroll and settlements', 'require_second_approval'),
          _toggle('Salary changes need approval before they apply', 'require_revision_approval'),
        ]),
        if (_s['country'] == 'AE') ...[
          _group('WPS (UAE)'),
          _Grid(children: [
            _FieldRow(
              label: 'WPS employer ID',
              hint: 'MoHRE establishment number',
              width: 180,
              control: _text('wps_employer_id', maxLength: 20, label: 'WPS employer ID'),
            ),
            _FieldRow(
              label: 'Company bank routing code',
              width: 180,
              control: _text('wps_bank_routing', maxLength: 20, label: 'Company bank routing code'),
            ),
          ]),
        ],
        const SizedBox(height: 4),
      ],
    );
  }

  // ── Social insurance ──

  Widget _schemesCard() {
    final country = '${_s['country'] ?? 'AE'}';
    final countryName = payrollCountries.where((c) => c.$1 == country).firstOrNull?.$2 ?? country;
    final schemes = [for (final x in _schemes) if (x.country == country) x];
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        _CardHead(
          title: 'Social insurance · $countryName',
          count: schemes.length,
          subtitle: 'Rates change often. Check each rate with the official authority, then switch the scheme on.',
          trailing: !_canEdit
              ? null
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _HeadButton(
                      label: 'Add country defaults',
                      icon: Icons.verified_user_outlined,
                      tonal: false,
                      onPressed: () =>
                          _guard(() => payrollService.seedSchemes(country), 'Country defaults added (switched off)'),
                    ),
                    _HeadButton(
                      label: 'Add scheme',
                      icon: Icons.add_rounded,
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
                          'Scheme added'),
                    ),
                  ],
                ),
        ),
        _divider,
        if (schemes.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, size: 16, color: PayColors.gray400),
                SizedBox(width: 8),
                Expanded(child: Text('No schemes for this country yet.', style: _subStyle)),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < schemes.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _SchemeCard(
                    key: ValueKey('scheme-${schemes[i].id}-$_version'),
                    scheme: schemes[i],
                    canEdit: _canEdit,
                    guard: _guard,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // ── Bank file and accounting ──

  Widget _bankFileCard(PayrollSettings saved) {
    final labels = saved.accountLabels;
    final codes = _s['account_codes'] as Map<String, dynamic>;
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        const _CardHead(
          title: 'Bank file and accounting',
          subtitle: 'The bank file is downloaded from an approved payroll run; the journal from Reports.',
        ),
        _divider,
        _FieldRow(
          label: 'Bank payment file',
          width: 260,
          control: _select('bank_file_format', const [
            ('GENERIC', 'Generic bank transfer CSV'),
            ('MUDAD', 'KSA Mudad / WPS salary file'),
          ], label: 'Bank payment file'),
        ),
        if (labels.isNotEmpty) ...[
          _group('Accounting codes'),
          _Grid(children: [
            for (final e in labels.entries)
              _FieldRow(
                label: '${e.value}',
                width: 150,
                control: Semantics(
                  label: '${e.value} account code',
                  textField: true,
                  child: TextFormField(
                    key: ValueKey('$_version-code-${e.key}'),
                    initialValue: '${codes[e.key] ?? ''}',
                    enabled: _canEdit && !_saving,
                    maxLength: 30,
                    onChanged: (v) {
                      codes[e.key] = v;
                      _touch();
                    },
                    style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: PayColors.gray900),
                    decoration: _compact(hint: 'Code'),
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 4),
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

const _kindTone = {
  'EARNING': (PayColors.emerald50, PayColors.emerald700),
  'DEDUCTION': (_C.red50, _C.red700),
  'BENEFIT': (PayColors.indigo50, PayColors.indigo600),
};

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
  bool _adding = false;
  bool _busy = false;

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
    setState(() => _busy = true);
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
    if (!mounted) return;
    setState(() {
      _busy = false;
      // The fields are only cleared when the component was added.
      if (_name.text.isEmpty) _adding = false;
    });
  }

  Future<void> _delete(PayComponentFull c) async {
    if (await confirmDialog(context, 'Delete "${c.name}"? If salaries use it, it is switched off instead.',
        confirm: 'Delete', danger: true)) {
      await widget.guard(() => payrollService.deleteComponent(c.id), 'Removed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final comps = widget.components;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 720;
        return PayCard(
          padding: EdgeInsets.zero,
          children: [
            _CardHead(
              title: 'Pay components',
              count: comps.length,
              subtitle: 'The parts of a salary. Ticks decide which parts count for overtime, social insurance and gratuity.',
              trailing: widget.canEdit && !_adding
                  ? _HeadButton(
                      label: 'Add component',
                      icon: Icons.add_rounded,
                      onPressed: () => setState(() => _adding = true),
                    )
                  : null,
            ),
            if (wide && comps.isNotEmpty)
              Container(
                color: PayColors.gray50,
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                child: const Row(
                  children: [
                    Expanded(child: Text('Component', style: _labelStyle)),
                    SizedBox(width: 12),
                    SizedBox(width: 340, child: Text('Counts for', style: _labelStyle)),
                    SizedBox(width: 64, child: Text('Active', style: _labelStyle)),
                    SizedBox(width: 32),
                  ],
                ),
              ),
            _divider,
            if (comps.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Text('No pay components yet.', style: _subStyle),
              )
            else
              DividedList(children: [for (final c in comps) _row(c, wide)]),
            AnimatedSize(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.topCenter,
              child: !_adding
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [_divider, _addForm(wide)],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(PayComponentFull c, bool wide) {
    final amount = switch (c.calc) {
      'PERCENT_BASIC' => '${c.percent}% of basic',
      'FORMULA' => '= ${c.formula}',
      _ => 'Fixed',
    };
    final tone = _kindTone[c.kind] ?? (PayColors.gray100, PayColors.gray600);
    final canToggle = widget.canEdit && !c.isBasic;

    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                c.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
              ),
            ),
            if (c.isBasic) ...[
              const SizedBox(width: 6),
              const PayBadge('BASIC', PayColors.indigo50, PayColors.indigo600),
            ],
            const SizedBox(width: 6),
            PayBadge(_kinds[c.kind] ?? c.kind, tone.$1, tone.$2),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          amount,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            color: PayColors.gray600,
            fontFamily: c.calc == 'FORMULA' ? 'monospace' : null,
          ),
        ),
      ],
    );

    final flags = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (key, label) in _flags)
          _FlagChip(
            label: label,
            selected: c.flag(key),
            tooltip: '${c.name} counts for $label',
            onChanged: !widget.canEdit || c.kind == 'BENEFIT'
                ? null
                : (v) => widget.guard(() => payrollService.updateComponent(c.id, {key: v}), 'Saved'),
          ),
      ],
    );

    final active = _MiniSwitch(
      value: c.isActive,
      label: '${c.name} active',
      onChanged:
          canToggle ? (v) => widget.guard(() => payrollService.updateComponent(c.id, {'is_active': v}), 'Saved') : null,
    );

    final delete = widget.canEdit && !c.isBasic
        ? IconButton(
            tooltip: 'Delete ${c.name}',
            onPressed: () => _delete(c),
            icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          )
        : const SizedBox(width: 32);

    return Opacity(
      opacity: c.isActive ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: wide
            ? Row(
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 12),
                  SizedBox(width: 340, child: flags),
                  SizedBox(width: 64, child: Align(alignment: Alignment.centerLeft, child: active)),
                  delete,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: name),
                      const Text('Active', style: TextStyle(fontSize: 11, color: PayColors.gray500)),
                      const SizedBox(width: 4),
                      active,
                      delete,
                    ],
                  ),
                  const SizedBox(height: 6),
                  flags,
                ],
              ),
      ),
    );
  }

  Widget _addForm(bool wide) {
    final codes = [for (final c in widget.components) if (c.calc != 'FORMULA') c.code].take(2).join(' + ');
    final canAdd = !_busy && _name.text.trim().isNotEmpty;

    final name = _Labeled(
      label: 'Name',
      child: TextField(
        controller: _name,
        autofocus: true,
        enabled: !_busy,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => canAdd ? _add() : null,
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        decoration: _compact(hint: 'e.g. Food allowance', white: true),
      ),
    );
    final kind = _Labeled(
      label: 'Type',
      child: _Dropdown(
        value: _kind,
        enabled: !_busy,
        white: true,
        label: 'Type',
        options: const [
          ('EARNING', 'Earning'),
          ('DEDUCTION', 'Monthly deduction'),
          ('BENEFIT', 'Employer-paid benefit (e.g. medical insurance)'),
        ],
        onChanged: (v) => setState(() => _kind = v),
      ),
    );
    final formula = _Labeled(
      label: 'Formula (optional)',
      child: TextField(
        controller: _formula,
        enabled: !_busy,
        maxLength: 255,
        style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: PayColors.gray900),
        decoration: _compact(hint: '(${codes.isEmpty ? 'BASIC' : codes}) * 5%', white: true),
      ),
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: PayColors.gray500,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          onPressed: _busy ? null : () => setState(() => _adding = false),
          child: const Text('Cancel'),
        ),
        payButton('Add', icon: Icons.add, color: PayColors.gray900, busy: _busy, onPressed: canAdd ? _add : null),
      ],
    );

    return Container(
      color: PayColors.gray50,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
      child: wide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 10),
                    SizedBox(width: 300, child: kind),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [Expanded(child: formula), const SizedBox(width: 10), buttons],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: 8),
                kind,
                const SizedBox(height: 8),
                formula,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: buttons),
              ],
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
  bool _busy = false;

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

  void _undo() => setState(() {
        _v
          ..clear()
          ..addAll(widget.scheme.json);
        _name.text = widget.scheme.name;
        _employee.text = widget.scheme.employeeRate;
        _employer.text = widget.scheme.employerRate;
        _cap.text = widget.scheme.maxBase;
      });

  Future<void> _save() async {
    final body = _current;
    if (body['is_active'] == true && !widget.scheme.isActive) body['note'] = '';
    setState(() => _busy = true);
    await widget.guard(() => payrollService.updateScheme(widget.scheme.id, body), 'Scheme saved');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    if (await confirmDialog(context, 'Delete "${widget.scheme.name}"?', confirm: 'Delete', danger: true)) {
      await widget.guard(() => payrollService.deleteScheme(widget.scheme.id), 'Scheme deleted');
    }
  }

  Widget _num(TextEditingController c, String label, {String? hint, String? suffix}) => Semantics(
        label: label,
        textField: true,
        child: TextField(
          controller: c,
          enabled: widget.canEdit && !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          textAlign: TextAlign.right,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 13, color: PayColors.gray900, fontFeatures: _tabular),
          decoration: _compact(hint: hint, suffix: suffix, white: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit && !_busy;
    final dirty = widget.canEdit && _dirty;
    final on = _v['is_active'] == true;

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 640;

        final nameField = _Labeled(
          label: 'Scheme name',
          child: TextField(
            controller: _name,
            enabled: edit,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
            decoration: _compact(white: true),
          ),
        );
        final applies = _Labeled(
          label: 'Applies to',
          child: _Dropdown(
            value: '${_v['applies_to'] ?? ''}',
            options: nationalityGroups,
            enabled: edit,
            white: true,
            label: 'Applies to',
            onChanged: (v) => setState(() => _v['applies_to'] = v),
          ),
        );
        final onSwitch = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('On', style: _labelStyle),
            const SizedBox(height: 4),
            SizedBox(
              height: 36,
              child: Center(
                child: _MiniSwitch(
                  value: on,
                  label: '${widget.scheme.name} switched on',
                  onChanged: edit ? (v) => setState(() => _v['is_active'] = v) : null,
                ),
              ),
            ),
          ],
        );

        final numbers = Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            SizedBox(width: 100, child: _Labeled(label: 'Employee', child: _num(_employee, 'Employee %', suffix: '%'))),
            SizedBox(width: 100, child: _Labeled(label: 'Employer', child: _num(_employer, 'Employer %', suffix: '%'))),
            SizedBox(width: 130, child: _Labeled(label: 'Salary cap', child: _num(_cap, 'Salary cap', hint: 'None'))),
            SizedBox(
              width: 150,
              child: _Labeled(
                label: 'From',
                child: _DateBox(
                  value: '${_v['effective_from'] ?? ''}',
                  enabled: edit,
                  label: 'Effective from',
                  onChanged: (v) => setState(() => _v['effective_from'] = v),
                ),
              ),
            ),
          ],
        );

        final checks = Wrap(
          spacing: 14,
          children: [
            for (final (key, label) in const [
              ('prorate_by_days', 'Count only paid days of the month'),
              ('freeze_until_year_end', 'Salary changes count from next calendar year'),
            ])
              _Check(
                value: _v[key] == true,
                label: label,
                onChanged: edit ? (v) => setState(() => _v[key] = v) : null,
              ),
          ],
        );

        final actions = widget.canEdit
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dirty) ...[
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: PayColors.gray500,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      onPressed: _busy ? null : _undo,
                      child: const Text('Undo'),
                    ),
                    payButton('Save', color: PayColors.emerald600, busy: _busy, onPressed: _busy ? null : _save),
                  ],
                  IconButton(
                    tooltip: 'Delete ${widget.scheme.name}',
                    onPressed: _busy ? null : _delete,
                    icon: const Icon(Icons.delete_outline, size: 18, color: PayColors.gray400),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  ),
                ],
              )
            : const SizedBox.shrink();

        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
          decoration: BoxDecoration(
            color: PayColors.gray50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: dirty ? PayColors.indigo600.withValues(alpha: 0.45) : PayColors.gray200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: nameField),
                    const SizedBox(width: 10),
                    SizedBox(width: 230, child: applies),
                    const SizedBox(width: 10),
                    onSwitch,
                  ],
                )
              else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [Expanded(child: nameField), const SizedBox(width: 10), onSwitch],
                ),
                const SizedBox(height: 8),
                applies,
              ],
              if (widget.scheme.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.info_outline_rounded, size: 13, color: PayColors.amber700),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(widget.scheme.note,
                            style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.amber700)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              numbers,
              const SizedBox(height: 4),
              Row(children: [Expanded(child: checks), actions]),
            ],
          ),
        );
      },
    );
  }
}

// ── Layout pieces ───────────────────────────────────────────────────────────

/// Card heading: title (+ count) and subtitle on the left, actions on the right (below on narrow cards).
class _CardHead extends StatelessWidget {
  const _CardHead({required this.title, this.count, this.subtitle, this.trailing});

  final String title;
  final int? count;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: title,
                  style: _titleStyle,
                  children: [
                    if (count != null)
                      TextSpan(
                        text: '  $count',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray400, fontFeatures: _tabular),
                      ),
                  ],
                ),
              ),
            ),
            if (subtitle != null) Text(subtitle!, style: _subStyle),
          ],
        );
        final Widget body;
        if (trailing == null) {
          body = text;
        } else if (c.maxWidth < 560) {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [text, const SizedBox(height: 8), trailing!],
          );
        } else {
          body = Row(children: [Expanded(child: text), const SizedBox(width: 10), trailing!]);
        }
        return Padding(padding: const EdgeInsets.fromLTRB(14, 10, 10, 10), child: body);
      },
    );
  }
}

/// Two columns of rows on wide cards, one column otherwise; thin dividers between rows.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final rows = <Widget>[];
        if (c.maxWidth < 680) {
          for (var i = 0; i < children.length; i++) {
            if (i > 0) rows.add(_divider);
            rows.add(children[i]);
          }
        } else {
          for (var i = 0; i < children.length; i += 2) {
            if (i > 0) rows.add(_divider);
            rows.add(Row(
              children: [
                Expanded(child: children[i]),
                Container(width: 1, height: 28, color: PayColors.gray100),
                Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
              ],
            ));
          }
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
      },
    );
  }
}

/// Label (and hint) on the left, a [width]-wide control on the right; stacked when there is no room.
class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.control, this.hint, this.width = 220});

  final String label;
  final String? hint;
  final Widget control;
  final double width;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.3, color: PayColors.gray800)),
        if (hint != null) Text(hint!, style: _subStyle),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth - width < 140) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                const SizedBox(height: 6),
                width >= 180 ? control : Align(alignment: Alignment.centerLeft, child: SizedBox(width: width, child: control)),
              ],
            );
          }
          return Row(children: [Expanded(child: text), const SizedBox(width: 12), SizedBox(width: width, child: control)]);
        },
      ),
    );
  }
}

/// Whole row toggles; small switch on the right.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13, height: 1.3, color: PayColors.gray800)),
              ),
              const SizedBox(width: 8),
              _MiniSwitch(value: value, onChanged: onChanged, label: label),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small label above a field.
class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Text(label, style: _labelStyle)),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

// ── Controls ────────────────────────────────────────────────────────────────

class _Dropdown extends StatelessWidget {
  const _Dropdown({
    required this.value,
    required this.options,
    required this.enabled,
    required this.onChanged,
    this.label,
    this.white = false,
  });

  final String value;
  final List<(String, String)> options;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String? label;
  final bool white;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: DropdownButtonFormField<String>(
        key: ValueKey('${label ?? ''}-$value'),
        value: options.any((o) => o.$1 == value) ? value : null,
        isExpanded: true,
        isDense: true,
        borderRadius: BorderRadius.circular(10),
        icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
        style: const TextStyle(fontSize: 13, color: PayColors.gray900),
        decoration: _compact(white: white),
        items: [
          for (final (v, text) in options)
            DropdownMenuItem(
              value: v,
              child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            ),
        ],
        onChanged: enabled
            ? (v) {
                if (v != null) onChanged(v);
              }
            : null,
      ),
    );
  }
}

/// A date shown as "18 Dec 2026"; tapping opens the picker. The value is yyyy-MM-dd.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.value, required this.enabled, required this.onChanged, this.label});

  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(value);
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: !enabled
            ? null
            : () async {
                final first = DateTime(2000), last = DateTime(2100);
                var initial = d ?? DateTime.now();
                if (initial.isBefore(first)) initial = first;
                if (initial.isAfter(last)) initial = last;
                final picked = await showDatePicker(
                  context: context,
                  initialDate: initial,
                  firstDate: first,
                  lastDate: last,
                );
                if (picked != null) onChanged(_ymd(picked));
              },
        child: InputDecorator(
          isEmpty: d == null,
          decoration: _compact(hint: 'Pick a date', white: true).copyWith(
            enabled: enabled,
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 14, color: PayColors.gray500),
            suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 0),
          ),
          child: Text(
            d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}',
            style: TextStyle(
              fontSize: 13,
              color: enabled ? PayColors.gray900 : PayColors.gray500,
              fontFeatures: _tabular,
            ),
          ),
        ),
      ),
    );
  }
}

/// A switch scaled down to 24 px high.
class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: SizedBox(
        height: 24,
        child: FittedBox(
          fit: BoxFit.contain,
          child: Switch(value: value, onChanged: onChanged, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
        ),
      ),
    );
  }
}

/// A compact checkbox with its label; the label is tappable too.
class _Check extends StatelessWidget {
  const _Check({required this.value, required this.label, required this.onChanged});

  final bool value;
  final String label;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 30,
                height: 30,
                child: Checkbox(
                  value: value,
                  onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
                  activeColor: PayColors.indigo600,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              Flexible(child: Text(label, style: const TextStyle(fontSize: 12, color: PayColors.gray600))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small on/off chip ("counts for overtime" etc.).
class _FlagChip extends StatelessWidget {
  const _FlagChip({required this.label, required this.selected, required this.tooltip, required this.onChanged});

  final String label;
  final bool selected;
  final String tooltip;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(7),
      side: BorderSide(color: selected ? PayColors.indigo100 : PayColors.gray200),
    );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        checked: selected,
        enabled: onChanged != null,
        label: tooltip,
        child: Material(
          color: selected ? PayColors.indigo50 : Colors.white,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onChanged == null ? null : () => onChanged!(!selected),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      const Icon(Icons.check_rounded, size: 12, color: PayColors.indigo600),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: selected ? PayColors.indigo600 : PayColors.gray500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small header action (tonal indigo, or outlined gray).
class _HeadButton extends StatelessWidget {
  const _HeadButton({required this.label, required this.icon, required this.onPressed, this.tonal = true});

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: tonal ? PayColors.indigo600 : PayColors.gray600,
        backgroundColor: tonal ? PayColors.indigo50 : Colors.white,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: tonal ? BorderSide.none : const BorderSide(color: PayColors.gray200),
        ),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label),
    );
  }
}

/// Jump link to a section.
class _NavChip extends StatelessWidget {
  const _NavChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(7),
      side: const BorderSide(color: PayColors.gray200),
    );
    return Material(
      color: Colors.white,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            child: Text(label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray600)),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.bg,
    required this.border,
    required this.fg,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color bg;
  final Color border;
  final Color fg;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final hasAction = actionLabel != null && onAction != null;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(12, 7, hasAction ? 4 : 12, 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.35, color: fg))),
            if (hasAction)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget bone(double h, {double? w, double r = 14}) => Container(
          width: w ?? double.infinity,
          height: h,
          decoration: BoxDecoration(color: PayColors.gray100, borderRadius: BorderRadius.circular(r)),
        );
    return Semantics(
      label: 'Loading payroll settings',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.all(pagePadding(c.maxWidth)),
                children: [
                  Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 180, r: 6)]),
                  const SizedBox(height: 12),
                  Row(children: [
                    for (var i = 0; i < 3; i++) ...[bone(28, w: 84, r: 7), const SizedBox(width: 6)],
                  ]),
                  const SizedBox(height: 14),
                  bone(420),
                  const SizedBox(height: 12),
                  bone(260),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}