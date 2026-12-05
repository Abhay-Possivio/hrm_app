// Port of features/admin/attendance/settings/WorkLocationsList.tsx
// (Configuration › Work Locations): the places employees may punch from,
// on a map and in a list. Follows the Configuration branch picker.
//
// The web shows a table; on phones each location is a card.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/mobile/location_form.dart';
import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/components/settings/settings_widgets.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/toast.dart';

typedef _C = SettingsColors;

class WorkLocationsList extends StatefulWidget {
  const WorkLocationsList({super.key, required this.branchId, required this.branches});

  /// Only this branch's locations (null = all).
  final int? branchId;
  final List<BranchOption> branches;

  @override
  State<WorkLocationsList> createState() => _WorkLocationsListState();
}

class _WorkLocationsListState extends State<WorkLocationsList> {
  List<AdminLocation> _items = const [];
  bool _loading = true;
  String? _error;
  int _defaultRadius = 100;

  @override
  void initState() {
    super.initState();
    _load();
    mobileAdminService.getSettings().then((s) {
      final r = s['default_radius_m'];
      if (mounted && r is num) setState(() => _defaultRadius = r.round());
    }).catchError((_) {});
  }

  @override
  void didUpdateWidget(covariant WorkLocationsList old) {
    super.didUpdateWidget(old);
    if (old.branchId != widget.branchId) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await mobileAdminService.listLocations(branchId: widget.branchId, includeInactive: true);
      if (mounted) setState(() => _items = list);
    } catch (err) {
      if (mounted) setState(() => _error = apiError(err, 'Could not load work locations'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([AdminLocation? loc]) async {
    final saved = await showLocationForm(
      context,
      title: loc == null ? 'Add work location' : 'Edit work location',
      initial: loc,
      branches: widget.branches,
      defaultBranchId: widget.branchId,
      defaultRadius: _defaultRadius,
      onSubmit: (body) async {
        if (loc == null) {
          await mobileAdminService.createLocation(body);
        } else {
          await mobileAdminService.updateLocation(loc.id, body);
        }
      },
    );
    if (saved && mounted) {
      showToast(context, loc == null ? 'Location added' : 'Location saved');
      _load();
    }
  }

  Future<void> _delete(AdminLocation loc) async {
    final ok = await confirmAction(
      context,
      title: 'Delete work location',
      message: loc.employeeCount > 0
          ? '${loc.name} is assigned to ${loc.employeeCount} employee${loc.employeeCount == 1 ? '' : 's'}. '
              'They will no longer be able to punch there. Past punches keep the location name.'
          : 'Delete ${loc.name}? Past punches keep the location name.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await mobileAdminService.deleteLocation(loc.id);
      if (!mounted) return;
      showToast(context, 'Location deleted');
      _load();
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Could not delete the location'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _items.where((l) => l.isActive).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Places where employees can punch from the mobile app.',
                style: TextStyle(fontSize: 13, color: _C.gray500),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _C.indigo600,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add location'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (active.isNotEmpty) ...[
          LocationMap(
            key: ValueKey('map-${widget.branchId}-${active.map((l) => '${l.id}:${l.radiusM}').join(',')}'),
            height: 260,
            zones: [
              for (final l in active)
                MapZone(lat: l.latitude, lng: l.longitude, radius: l.radiusM.toDouble(), label: '${l.name} · ${l.radiusM} m'),
            ],
          ),
          const SizedBox(height: 14),
        ],

        if (_loading && _items.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()))
        else if (_error != null && _items.isEmpty)
          _Message(icon: Icons.cloud_off_outlined, text: _error!, action: 'Retry', onAction: _load)
        else if (_items.isEmpty)
          const _Message(
            icon: Icons.place_outlined,
            text: 'No work locations yet. Add your office or site to let employees punch from the app.',
          )
        else ...[
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          for (final l in _items) _LocationCard(location: l, onEdit: () => _edit(l), onDelete: () => _delete(l)),
        ],
      ],
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.location, required this.onEdit, required this.onDelete});

  final AdminLocation location;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = location;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.gray200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: l.isActive ? _C.indigo50 : _C.gray100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.place_rounded, size: 18, color: l.isActive ? _C.indigo600 : _C.gray400),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(l.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _C.gray900)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: l.isActive ? _C.emerald50 : _C.gray50,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: l.isActive ? _C.emerald200 : _C.gray200),
                      ),
                      child: Text(
                        l.isActive ? 'Active' : 'Inactive',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: l.isActive ? _C.emerald600 : _C.gray500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (l.address.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(l.address,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _C.gray500)),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _Meta(icon: Icons.apartment_rounded, text: l.branchName.isEmpty ? '—' : l.branchName),
                    _Meta(icon: Icons.radio_button_checked_rounded, text: '${l.radiusM} m'),
                    _Meta(
                      icon: Icons.groups_outlined,
                      text: '${l.employeeCount} employee${l.employeeCount == 1 ? '' : 's'}',
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit ${l.name}',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 19, color: _C.gray500),
          ),
          IconButton(
            tooltip: 'Delete ${l.name}',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, size: 19, color: _C.red500),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: _C.gray400),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: _C.gray600)),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action, this.onAction});

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: _C.gray50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.gray100),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: _C.gray400),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: _C.gray500)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}