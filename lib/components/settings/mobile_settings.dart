// Port of features/admin/attendance/settings/MobilePunchSettingsForm.tsx
// (Configuration › Mobile Punch): company-wide rules for punching from the app.
// Employees are switched on one by one in their profile (Mobile Punch tab).
//
// The settings are kept as a plain map so fields this app doesn't know about
// survive a save.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/settings/settings_widgets.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/toast.dart';

typedef _C = SettingsColors;

/// Fields the server accepts on save (backend SETTINGS_FIELDS).
const _editable = [
  'enabled',
  'default_radius_m',
  'zone_applies_to',
  'max_accuracy_m',
  'earliest_before_shift_min',
  'mock_action',
  'different_phone_action',
  'allow_offline',
  'tracking_interval_min',
  'retention_days',
  'show_own_route',
  'leave_zone_alert_min',
  'notice_text',
];

class MobilePunchSettingsForm extends StatefulWidget {
  const MobilePunchSettingsForm({super.key});

  @override
  State<MobilePunchSettingsForm> createState() => _MobilePunchSettingsFormState();
}

class _MobilePunchSettingsFormState extends State<MobilePunchSettingsForm> {
  Map<String, dynamic>? _form;
  String? _loadError;
  bool _saving = false;
  bool _saved = false;
  late final _notice = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notice.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final s = await mobileAdminService.getSettings();
      if (!mounted) return;
      _notice.text = '${s['notice_text'] ?? ''}';
      setState(() => _form = s);
    } catch (err) {
      if (mounted) setState(() => _loadError = apiError(err, 'Could not load settings'));
    }
  }

  void _set(String key, dynamic value) => setState(() {
        _form![key] = value;
        _saved = false;
      });

  int _int(String key, int fallback) {
    final v = _form?[key];
    return v is num ? v.round() : int.tryParse('$v') ?? fallback;
  }

  int? _intOrNull(String key) {
    final v = _form?[key];
    return v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
  }

  /// Same limits as the server, so mistakes are caught before saving.
  String? _check() {
    String? range(String key, String label, int lo, int hi, {bool optional = false}) {
      final v = _intOrNull(key);
      if (v == null) return optional ? null : '$label is required.';
      return (v < lo || v > hi) ? '$label must be between $lo and $hi.' : null;
    }

    return range('default_radius_m', 'Default radius', 30, 1000) ??
        range('max_accuracy_m', 'GPS accuracy limit', 10, 500) ??
        range('earliest_before_shift_min', 'Earliest clock-in', 0, 720, optional: true) ??
        range('tracking_interval_min', 'Update interval', 2, 15) ??
        range('retention_days', 'Location history', 30, 180) ??
        range('leave_zone_alert_min', 'Outside-zone alert', 5, 240, optional: true);
  }

  Future<void> _save() async {
    final problem = _check();
    if (problem != null) {
      showToast(context, problem, error: true);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Save Mobile Punch Settings',
      message: 'These rules apply to every punch from the app from now on. Save?',
      confirmLabel: 'Save',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      final body = {for (final k in _editable) if (_form!.containsKey(k)) k: _form![k]};
      body['notice_text'] = _notice.text;
      final saved = await mobileAdminService.saveSettings(body);
      if (!mounted) return;
      _notice.text = '${saved['notice_text'] ?? ''}';
      setState(() {
        _form = saved;
        _saved = true;
      });
      showToast(context, 'Mobile punch settings saved');
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Failed to save settings'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _form;
    if (f == null) {
      return _loadError == null
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
          : _ErrorBox(message: _loadError!, onRetry: _load);
    }

    Widget action(String key, String label) => _SelectField(
          label: label,
          value: '${f[key] ?? 'FLAG'}',
          options: const [('FLAG', 'Accept and flag for HR'), ('BLOCK', 'Block the punch')],
          onChanged: (v) => _set(key, v),
        );

    return SettingsCard(
      icon: Icons.smartphone_rounded,
      title: 'Mobile Punch',
      subtitle: 'Company-wide rules for clocking in and out from the mobile app. Turn it on for each employee in '
          'their profile (Mobile Punch tab).',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ToggleRow(
            title: 'Enable mobile punch',
            description: 'When off, nobody in the company can punch from the app.',
            value: f['enabled'] == true,
            onChanged: (v) => _set('enabled', v),
            highlight: true,
          ),
          const SizedBox(height: 24),

          const SettingsSectionLabel('Location'),
          SettingsFieldGrid(
            children: [
              NumberSetting(
                label: 'Default radius',
                suffix: 'm',
                value: _int('default_radius_m', 100),
                help: 'Used for new work locations (30–1000 m). 100–200 m suits most offices.',
                onChanged: (v) => _set('default_radius_m', v),
              ),
              _SelectField(
                label: 'Zone applies to',
                value: '${f['zone_applies_to'] ?? 'BOTH'}',
                options: const [
                  ('BOTH', 'Clock-in and clock-out'),
                  ('IN_ONLY', 'Clock-in only (clock-out anywhere)'),
                ],
                help: 'The location is always saved, even when clock-out is allowed anywhere.',
                onChanged: (v) => _set('zone_applies_to', v),
              ),
              NumberSetting(
                label: 'GPS accuracy limit',
                suffix: 'm',
                value: _int('max_accuracy_m', 100),
                help: 'A weaker signal is refused with "move to an open area and try again".',
                onChanged: (v) => _set('max_accuracy_m', v),
              ),
              _OptionalNumber(
                label: 'Earliest clock-in before shift',
                suffix: 'min',
                value: _intOrNull('earliest_before_shift_min'),
                placeholder: 'Any time',
                help: 'Leave empty to allow clock-in at any time. Can be changed per employee.',
                onChanged: (v) => _set('earliest_before_shift_min', v),
              ),
            ],
          ),
          const SizedBox(height: 24),

          const SettingsSectionLabel('Fraud protection'),
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
              "The phone used for an employee's first punch is saved. Flagged punches still count, and appear on the "
              'Mobile Punches page for HR to accept or reject.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: _C.gray500),
            ),
          ),
          SettingsFieldGrid(
            columns: 3,
            children: [
              action('mock_action', 'Fake GPS app detected'),
              action('different_phone_action', 'Punch from a different phone'),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Phone used by two employees', style: TextStyle(fontSize: 12, color: _C.gray500)),
                  SizedBox(height: 6),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'Always blocked: one phone can belong to only one employee.',
                      style: TextStyle(fontSize: 13.5, color: _C.gray700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ToggleRow(
            title: 'Allow offline punches',
            description: 'A punch made without internet is sent when the phone is back online, with its original time, '
                'and flagged. Punches older than 24 hours are refused.',
            value: f['allow_offline'] == true,
            onChanged: (v) => _set('allow_offline', v),
          ),
          const SizedBox(height: 24),

          const SettingsSectionLabel('Live location'),
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
              'Turned on per employee. Location is shared only between clock-in and clock-out, and only after the '
              'employee accepts the notice below in the app.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: _C.gray500),
            ),
          ),
          SettingsFieldGrid(
            columns: 3,
            children: [
              NumberSetting(
                label: 'Update every',
                suffix: 'min',
                value: _int('tracking_interval_min', 5),
                help: '2 to 15 minutes.',
                onChanged: (v) => _set('tracking_interval_min', v),
              ),
              NumberSetting(
                label: 'Keep location history',
                suffix: 'days',
                value: _int('retention_days', 90),
                help: 'Older points are deleted automatically.',
                onChanged: (v) => _set('retention_days', v),
              ),
              _OptionalNumber(
                label: 'Alert when outside zone for',
                suffix: 'min',
                value: _intOrNull('leave_zone_alert_min'),
                placeholder: 'No alert',
                help: 'Notifies the team lead and HR. Leave empty for no alert.',
                onChanged: (v) => _set('leave_zone_alert_min', v),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ToggleRow(
            title: 'Employees can see their own route',
            description: "Shows the day's route to the employee in the app.",
            value: f['show_own_route'] == true,
            onChanged: (v) => _set('show_own_route', v),
          ),
          const SizedBox(height: 16),
          Text(
            'Notice shown to employees (version ${f['notice_version'] ?? 1})',
            style: const TextStyle(fontSize: 12, color: _C.gray500),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _notice,
            minLines: 4,
            maxLines: 10,
            maxLength: 4000,
            onChanged: (_) => setState(() => _saved = false),
            style: const TextStyle(fontSize: 14, height: 1.45, color: _C.gray900),
            decoration: settingsInputDecoration(),
          ),
          const Text(
            'Changing this text asks every tracked employee to accept it again.',
            style: TextStyle(fontSize: 11, color: _C.gray600),
          ),

          SettingsSaveRow(
            saving: _saving,
            saved: _saved,
            label: 'Save Mobile Punch Settings',
            savedText: 'Saved',
            onSave: _save,
          ),
        ],
      ),
    );
  }
}

// ── Small pieces ────────────────────────────────────────────────────────────

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
    this.highlight = false,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: highlight ? (value ? _C.emerald50 : Colors.white) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlight && value ? _C.emerald200 : _C.gray200),
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _C.gray900)),
                  const SizedBox(height: 2),
                  Text(description, style: const TextStyle(fontSize: 12, height: 1.4, color: _C.gray500)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.help,
  });

  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: _C.gray500)),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          value: options.any((o) => o.$1 == value) ? value : options.first.$1,
          isExpanded: true,
          decoration: settingsInputDecoration(),
          style: const TextStyle(fontSize: 14, color: _C.gray900),
          items: [
            for (final (v, text) in options)
              DropdownMenuItem(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
        if (help != null) ...[
          const SizedBox(height: 4),
          Text(help!, style: const TextStyle(fontSize: 11, color: _C.gray600)),
        ],
      ],
    );
  }
}

/// A whole-number field that can be left empty (null).
class _OptionalNumber extends StatefulWidget {
  const _OptionalNumber({
    required this.label,
    required this.value,
    required this.placeholder,
    required this.onChanged,
    this.suffix,
    this.help,
  });

  final String label;
  final int? value;
  final String placeholder;
  final ValueChanged<int?> onChanged;
  final String? suffix;
  final String? help;

  @override
  State<_OptionalNumber> createState() => _OptionalNumberState();
}

class _OptionalNumberState extends State<_OptionalNumber> {
  late final _controller = TextEditingController(text: widget.value == null ? '' : '${widget.value}');

  @override
  void didUpdateWidget(covariant _OptionalNumber old) {
    super.didUpdateWidget(old);
    if (int.tryParse(_controller.text.trim()) != widget.value) {
      _controller.text = widget.value == null ? '' : '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 12, color: _C.gray500)),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 14, color: _C.gray900),
          decoration: settingsInputDecoration(suffix: widget.suffix).copyWith(
            hintText: widget.placeholder,
            hintStyle: const TextStyle(fontSize: 14, color: _C.gray400),
          ),
          onChanged: (v) => widget.onChanged(int.tryParse(v.trim())),
        ),
        if (widget.help != null) ...[
          const SizedBox(height: 4),
          Text(widget.help!, style: const TextStyle(fontSize: 11, color: _C.gray600)),
        ],
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.red50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.red200),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _C.red600),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13, color: _C.red600))),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}