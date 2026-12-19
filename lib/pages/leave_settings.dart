// Port of features/admin/leaves/LeaveSettingsPage.tsx (/admin/leaves/settings): how many days of each leave
// type an employee may take per year, adding leave types, and the annual leave policy (UAE defaults).
// Company admins and HR change it; other staff only see it.
//
// Compact layout:
//   Header (one line): icon · Leave Settings · summary
//   [read-only notice] [load-error banner]
//   How limits work (one line; expands to the UAE defaults and rules)
//   Leave types card: one row per type (name · Paid · rule | days / year | In use | Save · Undo)
//                     + "Add leave type" inline row at the bottom
//   Annual leave policy card: Earning / Counting groups, a pinned Save / Discard bar while changed,
//                             and Use UAE defaults (asks first)

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/leave_service.dart';
import 'package:hrm_app/utils/toast.dart';

// Tailwind colors this page uses beyond PayColors.
class _C {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red700 = Color(0xFFB91C1C);
}

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);

const _titleStyle = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3, color: PayColors.gray900);
const _subStyle = TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500);
const _groupStyle = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: _C.gray400);

/// Compact input decoration on top of the shared field style.
InputDecoration _compact({String? hint, String? suffix}) => fieldDecoration(hint: hint).copyWith(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      suffixText: suffix,
      suffixStyle: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
    );

// ── Page ────────────────────────────────────────────────────────────────────

class LeaveSettingsPage extends StatefulWidget {
  const LeaveSettingsPage({super.key});

  @override
  State<LeaveSettingsPage> createState() => _LeaveSettingsPageState();
}

class _LeaveSettingsPageState extends State<LeaveSettingsPage> {
  LeaveSettings? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await leaveService.fetchSettings();
      if (mounted) setState(() => _data = d);
    } catch (err) {
      if (mounted) setState(() => _error = apiError(err, 'Could not load leave settings'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (_loading && d == null) return const _Skeleton();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final sections = <Widget>[
          _Header(data: d, wide: wide),
          if (d != null && !d.canEdit)
            const _Notice(
              icon: Icons.lock_outline_rounded,
              bg: _C.gray50,
              border: _C.gray200,
              fg: PayColors.gray600,
              text: 'View only. Only the company admin or HR can change these settings.',
            ),
          if (_error != null)
            _Notice(
              icon: Icons.error_outline_rounded,
              bg: _C.red50,
              border: _C.red200,
              fg: _C.red700,
              text: _error!,
              actionLabel: 'Retry',
              onAction: _load,
            ),
          _InfoNote(payroll: d?.payroll ?? false),
          if (d != null) ...[
            _TypesCard(data: d, onChanged: _load, wide: wide),
            _PolicyCard(
              policy: d.policy,
              canEdit: d.canEdit,
              onSaved: (p) => setState(() => _data = LeaveSettings(
                    canEdit: d.canEdit,
                    payroll: d.payroll,
                    types: d.types,
                    policy: p,
                  )),
            ),
          ],
        ];

        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        sections[i],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Header ──────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.data, required this.wide});

  final LeaveSettings? data;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final types = data?.types ?? const <LeaveTypeSetting>[];
    final inUse = types.where((t) => t.isActive).length;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: PayColors.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PayColors.indigo100),
          ),
          child: const Icon(Icons.event_note_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Leave Settings',
                  style: TextStyle(
                    fontSize: wide ? 19 : 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.25,
                    color: PayColors.gray900,
                  ),
                ),
              ),
              Text(
                types.isEmpty
                    ? 'Yearly limits per leave type and the annual leave policy.'
                    : '${types.length} leave types, $inUse in use. Requests over the limit are refused with the days left.',
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: _subStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── How limits work ─────────────────────────────────────────────────────────

/// One line by default; expands to the UAE defaults and the counting rules.
class _InfoNote extends StatefulWidget {
  const _InfoNote({required this.payroll});

  final bool payroll;

  @override
  State<_InfoNote> createState() => _InfoNoteState();
}

class _InfoNoteState extends State<_InfoNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, height: 1.45, color: PayColors.indigo900);
    return Container(
      decoration: BoxDecoration(
        color: PayColors.indigo50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PayColors.indigo100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: PayColors.indigo600),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Filled in with UAE defaults. Days are calendar days; blank means no limit.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.indigo900),
                    ),
                  ),
                  Text(
                    _open ? 'Hide' : 'How limits work',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.indigo600),
                  ),
                  Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 18, color: PayColors.indigo600),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 160),
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(36, 0, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'UAE defaults: annual leave 30 days, sick leave 90, maternity / paternity 60, emergency 5, '
                          'unpaid leave no limit. Change them to your company\'s policy.',
                          style: style,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Each type except annual leave starts again on 1 January; pending requests count too, so '
                          'several small requests cannot add up past the limit.',
                          style: style,
                        ),
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            style: style,
                            children: [
                              const TextSpan(text: 'Annual leave', style: TextStyle(fontWeight: FontWeight.w700)),
                              const TextSpan(
                                  text: ' follows the annual leave policy below (UAE rules unless you change them)'),
                              if (widget.payroll) ...[
                                const TextSpan(
                                    text: '; payroll uses the same rules for leave salary and final settlements. '
                                        'How each type is paid stays under '),
                                const TextSpan(text: 'Payroll › Settings', style: TextStyle(fontWeight: FontWeight.w700)),
                              ],
                              const TextSpan(text: '.'),
                            ],
                          ),
                        ),
                        if (widget.payroll)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: PayColors.indigo600,
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            onPressed: () => context.go('/admin/payroll/settings'),
                            icon: const Icon(Icons.open_in_new_rounded, size: 14),
                            label: const Text('Open Payroll › Settings'),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Leave types ─────────────────────────────────────────────────────────────

class _TypesCard extends StatefulWidget {
  const _TypesCard({required this.data, required this.onChanged, required this.wide});

  final LeaveSettings data;
  final VoidCallback onChanged;
  final bool wide;

  @override
  State<_TypesCard> createState() => _TypesCardState();
}

class _TypesCardState extends State<_TypesCard> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              const Expanded(child: Text('Yearly limits by leave type', style: _titleStyle)),
              if (d.canEdit && !_adding)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: PayColors.indigo600,
                    backgroundColor: PayColors.indigo50,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => setState(() => _adding = true),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: const Text('Add leave type'),
                ),
            ],
          ),
        ),
        if (widget.wide && d.types.isNotEmpty)
          Container(
            color: _C.gray50,
            padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
            child: const Row(
              children: [
                Expanded(child: _ColumnHead('Leave type')),
                SizedBox(width: 160, child: _ColumnHead('Limit')),
                SizedBox(width: 96, child: _ColumnHead('In use')),
                SizedBox(width: 124),
              ],
            ),
          ),
        _divider,
        if (d.types.isEmpty)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('No leave types yet.', style: _subStyle),
          )
        else
          DividedList(
            children: [
              for (final t in d.types)
                _TypeRow(
                  key: ValueKey('${t.id}-${t.daysPerYear}-${t.isActive}'),
                  type: t,
                  canEdit: d.canEdit,
                  payroll: d.payroll,
                  wide: widget.wide,
                  onSaved: widget.onChanged,
                ),
            ],
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.topCenter,
          child: !_adding
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _divider,
                    _AddType(
                      wide: widget.wide,
                      onCancel: () => setState(() => _adding = false),
                      onAdded: () {
                        setState(() => _adding = false);
                        widget.onChanged();
                      },
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ColumnHead extends StatelessWidget {
  const _ColumnHead(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500));
}

/// A small number box (empty = no limit where that is allowed).
class _DaysBox extends StatelessWidget {
  const _DaysBox({
    required this.controller,
    required this.enabled,
    this.hint,
    this.decimal = false,
    this.onChanged,
    this.width = 84,
    this.suffix,
    this.label,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? hint;
  final bool decimal;
  final ValueChanged<String>? onChanged;
  final double width;
  final String? suffix;

  /// Spoken name for screen readers.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      textField: true,
      child: SizedBox(
        width: width,
        child: TextField(
          controller: controller,
          enabled: enabled,
          onChanged: onChanged,
          textAlign: TextAlign.right,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          inputFormatters: [
            FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]')),
          ],
          style: const TextStyle(fontSize: 13, color: PayColors.gray900, fontFeatures: _tabular),
          decoration: _compact(hint: hint, suffix: suffix),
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

class _TypeRow extends StatefulWidget {
  const _TypeRow({
    super.key,
    required this.type,
    required this.canEdit,
    required this.payroll,
    required this.wide,
    required this.onSaved,
  });

  final LeaveTypeSetting type;
  final bool canEdit;
  final bool payroll;
  final bool wide;
  final VoidCallback onSaved;

  @override
  State<_TypeRow> createState() => _TypeRowState();
}

class _TypeRowState extends State<_TypeRow> {
  late final _days = TextEditingController(text: widget.type.daysPerYear?.toString() ?? '');
  late bool _active = widget.type.isActive;
  bool _saving = false;

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  bool get _dirty => _days.text != (widget.type.daysPerYear?.toString() ?? '') || _active != widget.type.isActive;

  void _undo() => setState(() {
        _days.text = widget.type.daysPerYear?.toString() ?? '';
        _active = widget.type.isActive;
      });

  Future<void> _save() async {
    final text = _days.text.trim();
    final days = text.isEmpty ? null : int.tryParse(text);
    if (text.isNotEmpty && (days == null || days > 366)) {
      showToast(context, 'Days per year must be a whole number from 0 to 366, or blank.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await leaveService.updateSetting(widget.type.id, daysPerYear: days, isActive: _active);
      if (!mounted) return;
      showToast(context, '${widget.type.name} saved');
      widget.onSaved();
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.type;
    final rule = _days.text.isEmpty
        ? 'No limit'
        : t.isAnnual
            ? (widget.payroll ? 'Builds up from the joining date' : 'Per calendar year, pro rata when joining')
            : 'Per calendar year';

    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
            ),
            const SizedBox(width: 6),
            t.isPaid
                ? const PayBadge('Paid', PayColors.emerald50, PayColors.emerald700)
                : const PayBadge('Unpaid', PayColors.gray100, PayColors.gray600),
            if (t.isAnnual) ...[
              const SizedBox(width: 4),
              const PayBadge('Policy', PayColors.indigo50, PayColors.indigo600),
            ],
          ],
        ),
        const SizedBox(height: 1),
        Text(rule, maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
      ],
    );

    final days = _DaysBox(
      controller: _days,
      enabled: widget.canEdit && !_saving,
      hint: '∞',
      suffix: 'd',
      label: '${t.name}, days per year',
      onChanged: (_) => setState(() {}),
    );

    final active = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MiniSwitch(
          value: _active,
          onChanged: widget.canEdit && !_saving ? (v) => setState(() => _active = v) : null,
          label: '${t.name} in use',
        ),
        const SizedBox(width: 4),
        Text(_active ? 'On' : 'Off',
            style: TextStyle(fontSize: 12, color: _active ? PayColors.gray600 : _C.gray400)),
      ],
    );

    final actions = widget.canEdit && _dirty
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: PayColors.gray500,
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                onPressed: _saving ? null : _undo,
                child: const Text('Undo'),
              ),
              payButton('Save', onPressed: _saving ? null : _save, busy: _saving),
            ],
          )
        : const SizedBox.shrink();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      color: _dirty ? PayColors.indigo50.withValues(alpha: 0.5) : Colors.transparent,
      child: Opacity(
        opacity: _active ? 1 : 0.6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
          child: widget.wide
              ? Row(
                  children: [
                    Expanded(child: name),
                    SizedBox(
                      width: 160,
                      child: Row(children: [
                        days,
                        const SizedBox(width: 6),
                        const Text('/ year', style: _subStyle),
                      ]),
                    ),
                    SizedBox(width: 96, child: active),
                    SizedBox(width: 124, child: Align(alignment: Alignment.centerRight, child: actions)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    name,
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        days,
                        const SizedBox(width: 6),
                        const Text('/ year', style: _subStyle),
                        const SizedBox(width: 12),
                        active,
                        const Spacer(),
                        actions,
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AddType extends StatefulWidget {
  const _AddType({required this.wide, required this.onAdded, required this.onCancel});

  final bool wide;
  final VoidCallback onAdded;
  final VoidCallback onCancel;

  @override
  State<_AddType> createState() => _AddTypeState();
}

class _AddTypeState extends State<_AddType> {
  final _name = TextEditingController();
  final _days = TextEditingController();
  bool _paid = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    final text = _days.text.trim();
    final days = text.isEmpty ? null : int.tryParse(text);
    if (text.isNotEmpty && (days == null || days > 366)) {
      showToast(context, 'Days per year must be a whole number from 0 to 366, or blank.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await leaveService.addLeaveType(name: name, daysPerYear: days, isPaid: _paid);
      if (!mounted) return;
      showToast(context, '$name added');
      widget.onAdded();
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not add the leave type'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = !_busy && _name.text.trim().isNotEmpty;

    final name = TextField(
      controller: _name,
      autofocus: true,
      enabled: !_busy,
      maxLength: 100,
      textCapitalization: TextCapitalization.words,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => canAdd ? _add() : null,
      style: const TextStyle(fontSize: 13, color: PayColors.gray900),
      decoration: _compact(hint: 'Name, e.g. Hajj Leave').copyWith(counterText: ''),
    );
    final days = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _DaysBox(controller: _days, enabled: !_busy, hint: '∞', suffix: 'd', label: 'Days per year'),
        const SizedBox(width: 6),
        const Text('/ year', style: _subStyle),
      ],
    );
    final paid = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MiniSwitch(value: _paid, onChanged: _busy ? null : (v) => setState(() => _paid = v), label: 'Paid leave'),
        const SizedBox(width: 4),
        Text(_paid ? 'Paid' : 'Unpaid', style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
      ],
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: PayColors.gray500,
            minimumSize: const Size(0, 30),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          onPressed: _busy ? null : widget.onCancel,
          child: const Text('Cancel'),
        ),
        payButton('Add', icon: Icons.add_rounded, busy: _busy, onPressed: canAdd ? _add : null),
      ],
    );

    return Container(
      color: _C.gray50,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: widget.wide
          ? Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: 10),
                days,
                const SizedBox(width: 12),
                paid,
                const SizedBox(width: 8),
                buttons,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: 8),
                Row(children: [days, const SizedBox(width: 12), paid, const Spacer(), buttons]),
              ],
            ),
    );
  }
}

// ── Annual leave policy ─────────────────────────────────────────────────────

/// Annual leave policy: how annual leave is earned and counted. Defaults = UAE private-sector rules.
class _PolicyCard extends StatefulWidget {
  const _PolicyCard({required this.policy, required this.canEdit, required this.onSaved});

  final Map<String, dynamic> policy;
  final bool canEdit;
  final ValueChanged<Map<String, dynamic>> onSaved;

  @override
  State<_PolicyCard> createState() => _PolicyCardState();
}

class _PolicyCardState extends State<_PolicyCard> {
  late Map<String, dynamic> _form;
  final _wait = TextEditingController();
  final _firstYear = TextEditingController();
  final _carry = TextEditingController();
  final _negative = TextEditingController();
  bool _saving = false;
  bool _showLaw = false;

  @override
  void initState() {
    super.initState();
    _fill();
  }

  @override
  void didUpdateWidget(covariant _PolicyCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.policy, widget.policy)) _fill();
  }

  void _fill() {
    _form = {...widget.policy};
    _wait.text = '${_form['wait_months'] ?? ''}';
    _firstYear.text = '${_form['first_year_days_per_month'] ?? ''}';
    _carry.text = '${_form['carry_forward_percent'] ?? ''}';
    _negative.text = '${_form['negative_days'] ?? ''}';
  }

  @override
  void dispose() {
    _wait.dispose();
    _firstYear.dispose();
    _carry.dispose();
    _negative.dispose();
    super.dispose();
  }

  Map<String, dynamic> _body() => {
        ..._form,
        'wait_months': int.tryParse(_wait.text.trim()) ?? _wait.text.trim(),
        'first_year_days_per_month': _firstYear.text.trim(),
        'carry_forward_percent': int.tryParse(_carry.text.trim()) ?? _carry.text.trim(),
        'negative_days': int.tryParse(_negative.text.trim()) ?? _negative.text.trim(),
      };

  bool get _changed {
    final b = _body();
    final p = widget.policy;
    String norm(Object? v) => '$v'.trim();
    double? n(Object? v) => double.tryParse(norm(v));
    for (final k in b.keys) {
      final x = b[k], y = p[k];
      if (n(x) != null && n(y) != null) {
        if (n(x) != n(y)) return true;
      } else if (norm(x) != norm(y)) {
        return true;
      }
    }
    return false;
  }

  Future<void> _save(Map<String, dynamic> body, String done) async {
    setState(() => _saving = true);
    try {
      final p = await leaveService.savePolicy(body);
      if (!mounted) return;
      widget.onSaved(p);
      showToast(context, done);
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not save the annual leave policy'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetToUae() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Use the UAE defaults?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PayColors.gray900)),
        content: const Text(
          'Every annual leave policy setting goes back to the UAE rules. Your current values are replaced.',
          style: TextStyle(fontSize: 13, height: 1.45, color: PayColors.gray600),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: PayColors.indigo600,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Use UAE defaults'),
          ),
        ],
      ),
    );
    if (ok == true) _save({'reset': true}, 'Back to the UAE defaults');
  }

  /// Label + hint on the left, control on the right (stacked on narrow screens).
  Widget _row(String label, String hint, Widget control) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray800)),
              Text(hint, style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
            ],
          );
          if (c.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 6), control],
            );
          }
          return Row(children: [Expanded(child: text), const SizedBox(width: 12), control]);
        },
      ),
    );
  }

  Widget _group(String title) => Container(
        color: _C.gray50,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Semantics(header: true, child: Text(title.toUpperCase(), style: _groupStyle)),
      );

  Widget _select(String key, List<(String, String)> options) {
    final current = '${_form[key] ?? ''}';
    return IgnorePointer(
      ignoring: !widget.canEdit || _saving,
      child: Opacity(
        opacity: widget.canEdit ? 1 : 0.6,
        child: SizedBox(
          width: 230,
          child: DropdownButtonFormField<String>(
            key: ValueKey('$key-$current'),
            value: options.any((o) => o.$1 == current) ? current : null,
            isExpanded: true,
            isDense: true,
            borderRadius: BorderRadius.circular(10),
            icon: const Icon(Icons.expand_more_rounded, size: 18, color: PayColors.gray500),
            decoration: _compact(),
            items: [
              for (final (v, text) in options)
                DropdownMenuItem(
                  value: v,
                  child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                ),
            ],
            onChanged: (v) => setState(() => _form[key] = v),
          ),
        ),
      ),
    );
  }

  Widget _toggle(String key, String label) => _MiniSwitch(
        value: _form[key] == true,
        onChanged: widget.canEdit && !_saving ? (v) => setState(() => _form[key] = v) : null,
        label: label,
      );

  @override
  Widget build(BuildContext context) {
    final service = _form['cycle'] == 'SERVICE';
    final changed = widget.canEdit && _changed;
    void touch(String _) => setState(() {});

    return PayCard(
      padding: EdgeInsets.zero,
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Annual leave policy', style: _titleStyle),
                    Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'UAE rules by default (Federal Decree-Law 33/2021 Art. 29). '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: InkWell(
                            onTap: () => setState(() => _showLaw = !_showLaw),
                            child: Text(
                              _showLaw ? 'Hide' : 'What the law says',
                              style: const TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.indigo600),
                            ),
                          ),
                        ),
                      ]),
                      style: _subStyle,
                    ),
                  ],
                ),
              ),
              if (widget.canEdit)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: PayColors.indigo600,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  onPressed: _saving ? null : _resetToUae,
                  child: const Text('Use UAE defaults'),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.topCenter,
          child: !_showLaw
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _C.amber50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _C.amber200),
                  ),
                  child: const Text(
                    'Nothing until more than 6 months of service, then 2 days a month, 30 days at one year, then '
                    '2.5 days a month; calendar days; up to half of the yearly days carried forward. A company may be '
                    'more generous, but should not give less than the law.',
                    style: TextStyle(fontSize: 12, height: 1.45, color: _C.amber700),
                  ),
                ),
        ),

        // Earning
        _group('Earning'),
        _row('Leave year', 'From the joining date is the UAE rule.',
            _select('cycle', const [('SERVICE', 'From the joining date'), ('CALENDAR', 'Calendar year (Jan–Dec)')])),
        if (service) ...[
          _divider,
          _row(
            'After the first year, leave is earned',
            'Monthly: 30 ÷ 12 = 2.5 days a month.',
            _select('accrual', const [
              ('MONTHLY', 'Monthly'),
              ('DAILY', 'Daily'),
              ('UPFRONT', 'Whole year at the start of each service year'),
            ]),
          ),
          _divider,
          _row(
            'No leave until more than … months of service',
            'UAE: 6 (the first leave is earned at 7 months: 14 days).',
            _DaysBox(
              controller: _wait,
              enabled: widget.canEdit && !_saving,
              suffix: 'mo',
              label: 'Months of service before leave',
              onChanged: touch,
            ),
          ),
          _divider,
          _row(
            'Days earned per month in the first year',
            'UAE: 2.',
            _DaysBox(
              controller: _firstYear,
              enabled: widget.canEdit && !_saving,
              decimal: true,
              suffix: 'd',
              label: 'Days earned per month in the first year',
              onChanged: touch,
            ),
          ),
        ],

        // Counting
        _group('Counting and balance'),
        _row('Rest days inside a leave count as leave',
            'UAE: yes (calendar days). Off = only scheduled working days count.',
            _toggle('count_weekly_offs', 'Rest days inside a leave count as leave')),
        _divider,
        _row('Public holidays inside a leave count as leave', 'UAE: yes.',
            _toggle('count_holidays', 'Public holidays inside a leave count as leave')),
        _divider,
        _row(
          'Carry forward to the next year',
          'UAE: 50% (15 of 30 days). Days above it are shown to HR to plan or encash; they are never deleted.',
          _DaysBox(
            controller: _carry,
            enabled: widget.canEdit && !_saving,
            suffix: '%',
            label: 'Carry forward percent',
            onChanged: touch,
          ),
        ),
        _divider,
        _row(
          'Days an employee may go below zero',
          'Default 0 (not allowed).',
          _DaysBox(
            controller: _negative,
            enabled: widget.canEdit && !_saving,
            suffix: 'd',
            label: 'Days allowed below zero',
            onChanged: touch,
          ),
        ),

        // Save bar while changed
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.topCenter,
          child: !changed
              ? const SizedBox(width: double.infinity, height: 4)
              : Container(
                  decoration: const BoxDecoration(
                    color: PayColors.indigo50,
                    border: Border(top: BorderSide(color: PayColors.indigo100)),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.edit_note_rounded, size: 16, color: PayColors.indigo600),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text('Unsaved changes',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.indigo900)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: PayColors.gray600,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        onPressed: _saving ? null : () => setState(_fill),
                        child: const Text('Discard'),
                      ),
                      payButton('Save policy',
                          busy: _saving, onPressed: _saving ? null : () => _save(_body(), 'Annual leave policy saved')),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// ── Small pieces ────────────────────────────────────────────────────────────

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
      label: 'Loading leave settings',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.all(pagePadding(c.maxWidth)),
                children: [
                  Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 160, r: 6)]),
                  const SizedBox(height: 12),
                  bone(36, r: 10),
                  const SizedBox(height: 12),
                  bone(300),
                  const SizedBox(height: 12),
                  bone(380),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}