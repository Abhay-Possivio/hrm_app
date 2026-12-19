// Port of features/admin/employees/EmployeeMobilePunchTab.tsx
// (Employee profile › Mobile Punch): everything HR sets up for one employee
// to punch from the app: on/off, where they may punch, their work locations
// (with a personal radius or a location just for them), earliest clock-in,
// live location, their registered phone, and their recent mobile punches.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/mobile/location_form.dart';
import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "05 Oct 2026" or "05 Oct 2026, 09:14 AM" from a server ISO time (shown in local time).
String _localDate(String iso, {bool withTime = false}) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final date = '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
  if (!withTime) return date;
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$date, ${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// A location assigned to this employee, with their own radius (or null).
class _Link {
  _Link(this.location, this.radiusOverride);

  final AdminLocation location;
  int? radiusOverride;
}

class EmployeeMobilePunchTab extends StatefulWidget {
  const EmployeeMobilePunchTab({super.key, required this.employeeId, required this.employeeName});

  final int employeeId;
  final String employeeName;

  @override
  State<EmployeeMobilePunchTab> createState() => _EmployeeMobilePunchTabState();
}

class _EmployeeMobilePunchTabState extends State<EmployeeMobilePunchTab> {
  EmployeeMobile? _data;
  String? _loadError;
  List<AdminLocation> _companyLocations = const [];

  bool _enabled = false;
  String _mode = 'ZONE';
  bool _live = false;

  /// Fixed clock-in / clock-out place in Anywhere mode (0 = anywhere).
  int _inLoc = 0;
  int _outLoc = 0;
  final _earliest = TextEditingController();
  List<_Link> _links = [];
  bool _saving = false;

  String get _firstName => widget.employeeName.split(' ').first;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _earliest.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final d = await mobileAdminService.getEmployee(widget.employeeId);
      if (!mounted) return;
      _apply(d);
    } catch (err) {
      if (mounted) setState(() => _loadError = apiError(err, 'Could not load mobile punch'));
    }
    try {
      final locs = await mobileAdminService.listLocations();
      if (mounted) setState(() => _companyLocations = locs);
    } catch (_) {}
  }

  void _apply(EmployeeMobile d) {
    setState(() {
      _data = d;
      _enabled = d.enabled;
      _mode = d.mode;
      _live = d.liveTracking;
      _inLoc = d.inLocation?.id ?? 0;
      _outLoc = d.outLocation?.id ?? 0;
      _earliest.text = d.earliestBeforeShiftMin == null ? '' : '${d.earliestBeforeShiftMin}';
      _links = [for (final l in d.locations) _Link(l, l.radiusOverrideM)];
    });
  }

  /// Company locations plus this employee's personal ones, for the fixed places.
  Widget _fixedPlaces(EmployeeMobile d) {
    final all = <AdminLocation>[..._companyLocations];
    for (final l in [for (final x in _links) x.location, if (d.inLocation != null) d.inLocation!, if (d.outLocation != null) d.outLocation!]) {
      if (!all.any((c) => c.id == l.id)) all.add(l);
    }
    final options = <(int, String)>[
      (0, 'Anywhere'),
      for (final c in all)
        (c.id, '${c.name} (${c.radiusM} m)${c.personal ? ' · personal' : ''}${!c.isActive ? ' · inactive' : ''}'),
    ];
    return _Section(
      title: 'Fixed clock-in / clock-out place (optional)',
      description: "Leave both on 'Anywhere' for full field freedom. If a clock-in place is set, only the first "
          'clock-in of the day must be there; later punches can be anywhere. If a clock-out place is set, '
          'clock-outs must be there. The location of every punch is saved.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledSelect<int>(
            label: 'Clock-in place (first punch of the day)',
            value: _inLoc,
            options: options,
            onChanged: (v) => setState(() => _inLoc = v ?? 0),
          ),
          const SizedBox(height: 10),
          LabeledSelect<int>(
            label: 'Clock-out place',
            value: _outLoc,
            options: options,
            onChanged: (v) => setState(() => _outLoc = v ?? 0),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_enabled && _mode == 'ZONE' && _links.isEmpty) {
      showToast(context, "Add at least one work location, or choose 'Anywhere'.", error: true);
      return;
    }
    final earliestText = _earliest.text.trim();
    final earliest = earliestText.isEmpty ? null : int.tryParse(earliestText);
    if (earliestText.isNotEmpty && (earliest == null || earliest < 0 || earliest > 720)) {
      showToast(context, 'Earliest clock-in must be between 0 and 720 minutes.', error: true);
      return;
    }
    for (final l in _links) {
      final r = l.radiusOverride;
      if (r != null && (r < 30 || r > 1000)) {
        showToast(context, 'The radius for ${l.location.name} must be between 30 and 1000 m.', error: true);
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final d = await mobileAdminService.saveEmployee(widget.employeeId, {
        'enabled': _enabled,
        'mode': _mode,
        'live_tracking': _live,
        'in_location_id': _inLoc == 0 ? null : _inLoc,
        'out_location_id': _outLoc == 0 ? null : _outLoc,
        'earliest_before_shift_min': earliest,
        'locations': [
          for (final l in _links) {'location_id': l.location.id, 'radius_override_m': l.radiusOverride},
        ],
      });
      if (!mounted) return;
      _apply(d);
      showToast(context, 'Mobile punch settings saved');
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pinPersonal() async {
    final d = _data;
    if (d == null) return;
    await showLocationForm(
      context,
      title: 'Location just for ${widget.employeeName}',
      defaultRadius: d.companyDefaultRadiusM,
      onSubmit: (body) async {
        final updated = await mobileAdminService.addPersonalLocation(widget.employeeId, body);
        if (!mounted) return;
        final known = {for (final l in _links) l.location.id};
        setState(() {
          _links = [
            ..._links,
            for (final l in updated.locations)
              if (!known.contains(l.id)) _Link(l, null),
          ];
        });
        showToast(context, 'Location added');
      },
    );
  }

  Future<void> _resetPhone() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset phone'),
        content: Text(
          'The next punch from ${widget.employeeName} will save their new phone. Use this when they changed phones.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _K.red600),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset phone'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final d = await mobileAdminService.resetPhone(widget.employeeId);
      if (!mounted) return;
      setState(() => _data = _data?.withDevices(d.devices));
      showToast(context, 'Phone reset. The next punch saves the new phone.');
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not reset the phone'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      if (_loadError != null) {
        return _Notice(
          tone: _Tone.red,
          icon: Icons.error_outline_rounded,
          text: _loadError!,
          action: 'Retry',
          onAction: _load,
        );
      }
      return const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()));
    }

    final available = _companyLocations.where((c) => !_links.any((l) => l.location.id == c.id)).toList();
    final zones = [
      for (final l in _links)
        MapZone(
          lat: l.location.latitude,
          lng: l.location.longitude,
          radius: (l.radiusOverride ?? l.location.locationRadiusM).toDouble(),
          label: l.location.name,
          color: l.radiusOverride != null ? _K.amber600 : _K.indigo600,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!d.companyEnabled) ...[
          _Notice(
            tone: _Tone.amber,
            icon: Icons.info_outline_rounded,
            text: 'Mobile punch is switched off for the company. Turn it on in Configuration › Mobile Punch.',
            action: 'Open',
            onAction: () => context.go('/admin/attendance/settings'),
          ),
          const SizedBox(height: 10),
        ],
        if (!d.portalEnabled) ...[
          _Notice(
            tone: _Tone.amber,
            icon: Icons.info_outline_rounded,
            text: '${widget.employeeName} has no portal account yet. The app signs in with the portal account, '
                'so create one first.',
          ),
          const SizedBox(height: 10),
        ],

        _Section(
          title: 'Allow mobile punch',
          description: '${widget.employeeName} can clock in and out from the mobile app.',
          trailing: Switch(value: _enabled, onChanged: (v) => setState(() => _enabled = v)),
        ),

        if (_enabled) ...[
          _Section(
            title: 'Where can they punch?',
            child: Column(
              children: [
                _ModeCard(
                  selected: _mode == 'ZONE',
                  title: 'Only at work locations',
                  text: 'The punch button is disabled outside the circles.',
                  onTap: () => setState(() => _mode = 'ZONE'),
                ),
                const SizedBox(height: 8),
                _ModeCard(
                  selected: _mode == 'ANYWHERE',
                  title: 'Anywhere (field staff)',
                  text: 'Can punch from any place; the location is still saved.',
                  onTap: () => setState(() => _mode = 'ANYWHERE'),
                ),
              ],
            ),
          ),
          if (_mode == 'ANYWHERE') _fixedPlaces(d),
          _Section(
            title: 'Work locations',
            description: _mode == 'ZONE'
                ? 'The employee can punch inside any of these circles. Change the radius just for this employee if needed.'
                : "Optional in 'Anywhere' mode: punches near these places show the location name.",
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_links.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text('No locations assigned yet.',
                        style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: _K.gray400)),
                  ),
                for (final l in _links)
                  _LinkRow(
                    key: ValueKey('link-${l.location.id}'),
                    link: l,
                    firstName: _firstName,
                    onRadius: (v) => setState(() => l.radiusOverride = v),
                    onRemove: () => setState(() => _links = _links.where((x) => x != l).toList()),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (available.isNotEmpty)
                      PopupMenuButton<AdminLocation>(
                        tooltip: 'Add a company location',
                        onSelected: (loc) => setState(() => _links = [..._links, _Link(loc, null)]),
                        itemBuilder: (_) => [
                          for (final c in available)
                            PopupMenuItem(value: c, child: Text('${c.name} (${c.radiusM} m)')),
                        ],
                        child: const _PillButton(icon: Icons.add_location_alt_outlined, label: 'Add company location'),
                      ),
                    InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: _pinPersonal,
                      child: _PillButton(icon: Icons.push_pin_outlined, label: 'Pin a location just for $_firstName'),
                    ),
                  ],
                ),
                if (zones.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  LocationMap(
                    key: ValueKey(zones.map((z) => '${z.lat},${z.lng},${z.radius}').join('|')),
                    zones: zones,
                    height: 220,
                  ),
                ],
              ],
            ),
          ),
          _Section(
            title: 'Earliest clock-in before shift',
            description: 'Leave empty to use the company setting '
                '(${d.companyEarliestBeforeShiftMin == null ? 'any time' : '${d.companyEarliestBeforeShiftMin} minutes'}).',
            child: TextField(
              controller: _earliest,
              keyboardType: TextInputType.number,
              decoration: _inputDecoration('Company setting').copyWith(suffixText: 'min'),
            ),
          ),
          _Section(
            title: 'Live location',
            description: 'Shares the location every few minutes, only between clock-in and clock-out.',
            trailing: Switch(value: _live, onChanged: (v) => setState(() => _live = v)),
            child: _live
                ? _Notice(
                    tone: d.noticeAccepted ? _Tone.green : _Tone.amber,
                    icon: d.noticeAccepted ? Icons.check_circle_outline_rounded : Icons.hourglass_empty_rounded,
                    text: d.noticeAccepted && d.noticeAcceptedAt != null
                        ? 'Notice accepted in the app on ${_localDate(d.noticeAcceptedAt!, withTime: true)}'
                        : 'Waiting for the employee to accept the notice in the app. Nothing is shared until then.',
                  )
                : null,
          ),
        ],

        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _K.indigo600,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_saving ? 'Saving...' : 'Save mobile punch', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ),

        // Registered phone
        _Section(
          title: 'Registered phone',
          description: 'Saved automatically at the first punch. Punches from another phone are flagged.',
          trailing: d.devices.any((x) => x.isPrimary)
              ? TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: _K.red600),
                  onPressed: _resetPhone,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset phone'),
                )
              : null,
          child: d.devices.isEmpty
              ? const Text('No phone yet. It will be saved at the first punch.',
                  style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: _K.gray400))
              : Column(children: [for (final dev in d.devices) _DeviceRow(device: dev)]),
        ),

        // Recent mobile punches
        _Section(
          title: 'Recent mobile punches',
          trailing: TextButton(
            style: TextButton.styleFrom(foregroundColor: _K.indigo600),
            onPressed: () => context.go('/admin/mobile-punches?employee_id=${widget.employeeId}'),
            child: const Text('View all', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          child: d.recentPunches.isEmpty
              ? const Text('No mobile punches yet.',
                  style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: _K.gray400))
              : Column(children: [for (final p in d.recentPunches) _PunchRow(punch: p)]),
        ),
      ],
    );
  }
}

// ── Pieces ──────────────────────────────────────────────────────────────────

InputDecoration _inputDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: _K.gray400),
      isDense: true,
      filled: true,
      fillColor: _K.gray50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _K.gray200)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: _K.indigo500)),
    );

class _Section extends StatelessWidget {
  const _Section({required this.title, this.description, this.trailing, this.child});

  final String title;
  final String? description;
  final Widget? trailing;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
                    if (description != null) ...[
                      const SizedBox(height: 2),
                      Text(description!, style: const TextStyle(fontSize: 12, height: 1.4, color: _K.gray500)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          if (child != null) ...[const SizedBox(height: 12), child!],
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.selected, required this.title, required this.text, required this.onTap});

  final bool selected;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: selected ? _K.indigo500 : _K.gray200, width: selected ? 1.5 : 1),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _K.indigo50 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                    size: 20, color: selected ? _K.indigo600 : _K.gray400),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _K.gray900)),
                      Text(text, style: const TextStyle(fontSize: 12, color: _K.gray500)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatefulWidget {
  const _LinkRow({super.key, required this.link, required this.firstName, required this.onRadius, required this.onRemove});

  final _Link link;
  final String firstName;
  final ValueChanged<int?> onRadius;
  final VoidCallback onRemove;

  @override
  State<_LinkRow> createState() => _LinkRowState();
}

class _LinkRowState extends State<_LinkRow> {
  late final _radius = TextEditingController(text: widget.link.radiusOverride?.toString() ?? '');

  @override
  void dispose() {
    _radius.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.link.location;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: _K.gray50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _K.gray100),
      ),
      child: Row(
        children: [
          const Icon(Icons.place_rounded, size: 18, color: _K.indigo500),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _K.gray900)),
                Text(
                  '${l.personal ? 'Just for this employee' : l.branchName} · location radius ${l.locationRadiusM} m'
                  '${l.isActive ? '' : ' · inactive'}',
                  style: TextStyle(fontSize: 11.5, color: l.isActive ? _K.gray500 : _K.red600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 84,
            child: TextField(
              controller: _radius,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
              decoration: _inputDecoration('${l.locationRadiusM}').copyWith(
                suffixText: 'm',
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              ),
              onChanged: (v) => widget.onRadius(int.tryParse(v.trim())),
            ),
          ),
          IconButton(
            tooltip: 'Remove ${l.name}',
            onPressed: widget.onRemove,
            icon: const Icon(Icons.close_rounded, size: 18, color: _K.gray500),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: _K.indigo200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: _K.indigo600),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.indigo600)),
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({required this.device});

  final MobileDeviceInfo device;

  @override
  Widget build(BuildContext context) {
    final d = device;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(12), border: Border.all(color: _K.gray100)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.smartphone_rounded, size: 20, color: _K.gray500),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: d.model.isEmpty ? 'Phone' : d.model,
                      style: const TextStyle(fontWeight: FontWeight.w600, color: _K.gray900),
                    ),
                    if (d.tag.isNotEmpty)
                      TextSpan(
                        text: ' #${d.tag}',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: _K.gray500),
                      ),
                    TextSpan(
                      text: ' · ${d.platform.isEmpty ? 'unknown' : d.platform}${d.appVersion.isNotEmpty ? ' · app ${d.appVersion}' : ''}',
                      style: const TextStyle(color: _K.gray500),
                    ),
                  ]),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  'First used ${_localDate(d.firstSeenAt)} · last used ${_localDate(d.lastSeenAt, withTime: true)}',
                  style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    d.isPrimary
                        ? const _Tag(text: 'Registered', bg: _K.emerald50, fg: _K.emerald700, border: _K.emerald200)
                        : const _Tag(text: 'Other phone', bg: _K.amber50, fg: _K.amber700, border: _K.amber200),
                    if (d.shared)
                      const _Tag(
                        text: 'Used by another employee',
                        bg: _K.red50,
                        fg: _K.red700,
                        border: _K.red200,
                        icon: Icons.warning_amber_rounded,
                      ),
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

class _PunchRow extends StatelessWidget {
  const _PunchRow({required this.punch});

  final RecentMobilePunch punch;

  @override
  Widget build(BuildContext context) {
    final p = punch;
    final day = parseDateOnly(p.timestamp);
    final isIn = p.punchType == 'IN';
    final status = p.result == 'BLOCKED'
        ? _Tag(text: 'Blocked · ${p.blockLabel}', bg: _K.red50, fg: _K.red700, border: _K.red200)
        : p.flags.isNotEmpty
            ? _Tag(text: p.flagLabels.join(', '), bg: _K.amber50, fg: _K.amber700, border: _K.amber200)
            : const _Tag(text: 'OK', bg: _K.emerald50, fg: _K.emerald700, border: _K.emerald200);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _K.gray100))),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(day == null ? '' : formatDDMMM(day), style: const TextStyle(fontSize: 12, color: _K.gray500)),
          ),
          Container(
            width: 34,
            padding: const EdgeInsets.symmetric(vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isIn ? _K.emerald50 : _K.amber50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(p.punchType,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: isIn ? _K.emerald700 : _K.amber700)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 70,
            child: Text(fmtWallTime(p.timestamp),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray700)),
          ),
          Expanded(
            child: Row(
              children: [
                const Icon(Icons.near_me_outlined, size: 13, color: _K.gray400),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(p.locationName.isEmpty ? '—' : p.locationName,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _K.gray600)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Flexible(child: Align(alignment: Alignment.centerRight, child: status)),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.bg, required this.fg, required this.border, this.icon});

  final String text;
  final Color bg;
  final Color fg;
  final Color border;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: fg), const SizedBox(width: 3)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          ),
        ],
      ),
    );
  }
}

enum _Tone { amber, red, green }

class _Notice extends StatelessWidget {
  const _Notice({required this.tone, required this.icon, required this.text, this.action, this.onAction});

  final _Tone tone;
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      _Tone.amber => (_K.amber50, _K.amber700, _K.amber200),
      _Tone.red => (_K.red50, _K.red700, _K.red200),
      _Tone.green => (_K.emerald50, _K.emerald700, _K.emerald200),
    };
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, action != null ? 4 : 12, 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
      child: Row(
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.4, color: fg))),
          if (action != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: fg, visualDensity: VisualDensity.compact),
              onPressed: onAction,
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}