// Port of components/mobile/LocationFormModal.tsx: add or edit a work
// location. Search or tap on the map (or paste "lat, lng" from Google Maps),
// set the radius, name it, and pick the branch.
//
// Used by Configuration › Work Locations (with a branch picker) and by the
// employee's Mobile Punch tab ("pin a location just for them", no branch).

import 'package:flutter/material.dart';

import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';

const _gray200 = Color(0xFFE5E7EB);
const _gray500 = Color(0xFF6B7280);
const _gray700 = Color(0xFF374151);
const _gray900 = Color(0xFF111827);
const _indigo500 = Color(0xFF6366F1);
const _indigo600 = Color(0xFF4F46E5);
const _red600 = Color(0xFFDC2626);

/// Opens the form. [onSubmit] gets the body (name, address, latitude, longitude,
/// radius_m, branch_id when [branches] is given, is_active) and should throw with
/// a message on failure. Resolves true when saved.
Future<bool> showLocationForm(
  BuildContext context, {
  required String title,
  AdminLocation? initial,
  List<BranchOption>? branches,
  int? defaultBranchId,
  required int defaultRadius,
  required Future<void> Function(Map<String, dynamic> body) onSubmit,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 720),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _LocationForm(
      title: title,
      initial: initial,
      branches: branches,
      defaultBranchId: defaultBranchId,
      defaultRadius: defaultRadius,
      onSubmit: onSubmit,
    ),
  );
  return saved == true;
}

class _LocationForm extends StatefulWidget {
  const _LocationForm({
    required this.title,
    required this.initial,
    required this.branches,
    required this.defaultBranchId,
    required this.defaultRadius,
    required this.onSubmit,
  });

  final String title;
  final AdminLocation? initial;
  final List<BranchOption>? branches;
  final int? defaultBranchId;
  final int defaultRadius;
  final Future<void> Function(Map<String, dynamic> body) onSubmit;

  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _address = TextEditingController(text: widget.initial?.address ?? '');
  late final _coords = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial!.latitude}, ${widget.initial!.longitude}',
  );
  late double? _lat = widget.initial?.latitude;
  late double? _lng = widget.initial?.longitude;
  late double _radius =
      (widget.initial?.locationRadiusM ?? widget.initial?.radiusM ?? widget.defaultRadius).clamp(30, 1000).toDouble();
  late int? _branchId = widget.initial?.branchId ??
      widget.defaultBranchId ??
      ((widget.branches?.length ?? 0) == 1 ? widget.branches!.first.id : null);
  late bool _active = widget.initial?.isActive ?? true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _coords.dispose();
    super.dispose();
  }

  void _place(double lat, double lng) {
    final la = (lat * 1e6).round() / 1e6;
    final ln = (lng * 1e6).round() / 1e6;
    setState(() {
      _lat = la;
      _lng = ln;
      _coords.text = '$la, $ln';
    });
  }

  /// Accepts "25.18624, 55.27961" pasted from Google Maps.
  void _applyCoords(String text) {
    final m = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[,\s]\s*(-?\d+(?:\.\d+)?)\s*$').firstMatch(text);
    if (m == null) return;
    final la = double.parse(m.group(1)!);
    final ln = double.parse(m.group(2)!);
    if (la.abs() <= 90 && ln.abs() <= 180) {
      setState(() {
        _lat = la;
        _lng = ln;
      });
    }
  }

  Future<void> _submit() async {
    String? error;
    if (_name.text.trim().isEmpty) {
      error = 'Give the location a name.';
    } else if (_lat == null || _lng == null) {
      error = 'Choose the location on the map.';
    } else if (widget.branches != null && _branchId == null) {
      error = 'Choose a branch.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit({
        'name': _name.text.trim(),
        'address': _address.text.trim(),
        'latitude': _lat,
        'longitude': _lng,
        'radius_m': _radius.round(),
        if (widget.branches != null) 'branch_id': _branchId,
        'is_active': _active,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) setState(() => _error = _message(err));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _message(Object err) {
    try {
      final data = (err as dynamic).response?.data;
      if (data is Map && data['detail'] is String) return data['detail'] as String;
    } catch (_) {}
    return 'Could not save the location.';
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF9CA3AF)),
        isDense: true,
        filled: true,
        fillColor: const Color(0xFFF9FAFB),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _gray200)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _indigo500)),
      );

  Widget _label(String text, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _gray700)),
          const SizedBox(height: 5),
          child,
        ],
      );

  @override
  Widget build(BuildContext context) {
    final branches = widget.branches;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.92,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.title,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _gray900)),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: _gray500),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  LocationMap(
                    height: 260,
                    edit: MapEditPoint(lat: _lat, lng: _lng, radius: _radius),
                    onEditChange: _place,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text('Radius', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _gray700)),
                      const Spacer(),
                      Text('${_radius.round()} m',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _indigo600)),
                    ],
                  ),
                  Slider(
                    value: _radius,
                    min: 30,
                    max: 1000,
                    divisions: 97,
                    label: '${_radius.round()} m',
                    activeColor: _indigo600,
                    semanticFormatterCallback: (v) => '${v.round()} metres',
                    onChanged: (v) => setState(() => _radius = v),
                  ),
                  const SizedBox(height: 6),
                  _label(
                    'Location name',
                    TextField(
                      controller: _name,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.words,
                      decoration: _decoration('e.g. Head Office').copyWith(counterText: ''),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _label(
                    'Latitude, longitude',
                    TextField(
                      controller: _coords,
                      keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                      onChanged: _applyCoords,
                      decoration: _decoration('Paste from Google Maps'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _label(
                    'Address (optional)',
                    TextField(
                      controller: _address,
                      maxLength: 255,
                      decoration: _decoration('').copyWith(counterText: ''),
                    ),
                  ),
                  if (branches != null) ...[
                    const SizedBox(height: 12),
                    _label(
                      'Branch',
                      DropdownButtonFormField<int>(
                        value: branches.any((b) => b.id == _branchId) ? _branchId : null,
                        isExpanded: true,
                        hint: const Text('Choose branch'),
                        decoration: _decoration(''),
                        items: [for (final b in branches) DropdownMenuItem(value: b.id, child: Text(b.name))],
                        onChanged: (v) => setState(() => _branchId = v),
                      ),
                    ),
                  ],
                  if (widget.initial != null)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _active,
                      title: const Text('Active', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: const Text('Inactive locations stay saved but nobody can punch there.',
                          style: TextStyle(fontSize: 12)),
                      onChanged: (v) => setState(() => _active = v),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _red600)),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _gray700,
                          side: const BorderSide(color: _gray200),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _indigo600,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _saving ? null : _submit,
                        child: Text(_saving ? 'Saving...' : 'Save location',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}