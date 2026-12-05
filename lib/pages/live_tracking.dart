// Port of features/admin/mobile/LiveTrackingPage.tsx: live positions of
// clocked-in employees, and any one employee's route for a day. HR / admin
// only (/admin/tracking): team leads no longer have a tracking view. Every
// view is recorded in the audit trail on the server.
//
// The live view refreshes every minute (paused while the app is in the
// background). Phones: map on top, people below. Wide screens: people beside
// the map.

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
}

/// Markers older than this are greyed out.
const _staleMinutes = 20;

String _ago(int min) {
  if (min < 1) return 'just now';
  if (min < 60) return '$min min ago';
  return '${min ~/ 60} h ${min % 60} min ago';
}

class LiveTrackingPage extends StatefulWidget {
  const LiveTrackingPage({super.key, required this.scope});

  /// "all" = HR / admin (their branches), "team" = team lead (their team).
  final String scope;

  @override
  State<LiveTrackingPage> createState() => _LiveTrackingPageState();
}

class _LiveTrackingPageState extends State<LiveTrackingPage> with WidgetsBindingObserver {
  List<LiveEmployee> _people = const [];
  bool _loading = true;
  String _search = '';
  Timer? _timer;

  LiveEmployee? _selected;
  late DateTime _day = _today();
  EmployeeRoute? _route;
  bool _routeLoading = false;
  int _routeId = 0;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLive();
    _startTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadLive();
      _startTimer();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_selected == null) _loadLive(silent: true);
    });
  }

  Future<void> _loadLive({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final list = await mobileAdminService.live();
      if (mounted) setState(() => _people = list);
    } catch (err) {
      if (mounted && !silent) showToast(context, apiError(err, 'Could not load live locations'), error: true);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _loadRoute() async {
    final person = _selected;
    if (person == null) return;
    final id = ++_routeId;
    setState(() {
      _routeLoading = true;
      _route = null;
    });
    try {
      final r = await mobileAdminService.route(person.employeeId, toDateKey(_day));
      if (mounted && id == _routeId) setState(() => _route = r);
    } catch (err) {
      if (mounted && id == _routeId) showToast(context, apiError(err, 'Could not load the route'), error: true);
    } finally {
      if (mounted && id == _routeId) setState(() => _routeLoading = false);
    }
  }

  void _select(LiveEmployee p) {
    setState(() {
      _selected = p;
      _day = _today();
    });
    _loadRoute();
  }

  void _back() {
    setState(() {
      _selected = null;
      _route = null;
    });
    _loadLive(silent: true);
  }

  void _shiftDay(int days) {
    final next = _day.add(Duration(days: days));
    if (next.isAfter(_today())) return;
    setState(() => _day = next);
    _loadRoute();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: _today().subtract(const Duration(days: 180)),
      lastDate: _today(),
    );
    if (picked == null) return;
    setState(() => _day = picked);
    _loadRoute();
  }

  List<LiveEmployee> get _filtered {
    final q = _search.trim().toLowerCase();
    final list = _people
        .where((p) => q.isEmpty || p.employeeName.toLowerCase().contains(q) || p.employeeCode.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        if (a.clockedIn != b.clockedIn) return a.clockedIn ? -1 : 1;
        return a.employeeName.toLowerCase().compareTo(b.employeeName.toLowerCase());
      });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1024;
        final pad = constraints.maxWidth >= 640 ? 24.0 : 14.0;
        final mapHeight = wide ? 600.0 : (MediaQuery.sizeOf(context).height * 0.42).clamp(260.0, 420.0).toDouble();

        final header = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.navigation_outlined, size: 22, color: _K.indigo600),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Live Tracking',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _K.gray900),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 14, color: _K.gray400),
                      SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Locations are shared only while employees are clocked in. Every view is recorded in the audit trail.',
                          style: TextStyle(fontSize: 12.5, color: _K.gray500),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Refresh',
              style: IconButton.styleFrom(backgroundColor: Colors.white, side: const BorderSide(color: _K.gray200)),
              onPressed: _selected == null ? () => _loadLive() : _loadRoute,
              icon: const Icon(Icons.refresh_rounded, color: _K.gray600),
            ),
          ],
        );

        final panel = _selected == null ? _peoplePanel() : _routePanel();
        final map = _map(mapHeight);
        const footnote = Padding(
          padding: EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Icon(Icons.schedule_rounded, size: 13, color: _K.gray400),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Live view refreshes every minute. Grey dots have not updated for over 20 minutes.',
                  style: TextStyle(fontSize: 11.5, color: _K.gray500),
                ),
              ),
            ],
          ),
        );

        return RefreshIndicator(
          onRefresh: _selected == null ? () => _loadLive() : _loadRoute,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              header,
              const SizedBox(height: 14),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 360, child: panel),
                    const SizedBox(width: 16),
                    Expanded(child: Column(children: [map, footnote])),
                  ],
                )
              else ...[
                map,
                footnote,
                const SizedBox(height: 12),
                panel,
              ],
            ],
          ),
        );
      },
    );
  }

  // ── Map ─────────────────────────────────────────────────────────────────

  Widget _map(double height) {
    final person = _selected;
    if (person != null) {
      final r = _route;
      if (r == null) {
        return SizedBox(
          height: height,
          child: Container(
            decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(14)),
            child: Center(child: _routeLoading ? const CircularProgressIndicator() : const SizedBox.shrink()),
          ),
        );
      }
      final last = r.points.isEmpty ? null : r.points.last;
      return LocationMap(
        key: ValueKey('route-${person.employeeId}-${r.date}'),
        height: height,
        zones: [
          for (final l in r.locations)
            MapZone(lat: l.latitude, lng: l.longitude, radius: l.radiusM.toDouble(), label: l.name),
        ],
        route: [for (final p in r.points) (lat: p.lat, lng: p.lng)],
        pins: [
          for (final p in r.punches)
            if (p.lat != null && p.lng != null)
              MapPin(
                lat: p.lat!,
                lng: p.lng!,
                label: '${p.punchType} ${fmtWallTime(p.timestamp)}',
                color: p.punchType == 'IN' ? _K.emerald600 : _K.amber600,
              ),
          if (last != null)
            MapPin(lat: last.lat, lng: last.lng, label: 'Last update ${fmtWallTime(last.t)}', color: _K.indigo600, big: true),
        ],
      );
    }

    final onMap = _filtered.where((p) => p.lastPoint != null).toList();
    return LocationMap(
      key: ValueKey('live-${onMap.isNotEmpty}'),
      height: height,
      pins: [
        for (final p in onMap)
          MapPin(
            lat: p.lastPoint!.lat,
            lng: p.lastPoint!.lng,
            label: '${p.employeeName} · ${_ago(p.lastPoint!.minutesAgo)}',
            color: p.lastPoint!.minutesAgo > _staleMinutes ? _K.gray400 : _K.indigo600,
            big: true,
            onTap: () => _select(p),
          ),
      ],
    );
  }

  // ── People list ─────────────────────────────────────────────────────────

  Widget _peoplePanel() {
    final list = _filtered;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            onChanged: (v) => setState(() => _search = v),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search employee...',
              hintStyle: const TextStyle(fontSize: 14, color: _K.gray400),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _K.gray400),
              isDense: true,
              filled: true,
              fillColor: _K.gray50,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _K.gray200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _K.indigo500),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_loading && _people.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20, horizontal: 8),
              child: Text(
                "No employees with live location. Turn it on in the employee's profile (Mobile Punch tab).",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: _K.gray500),
              ),
            )
          else
            for (final p in list) _PersonRow(person: p, onTap: () => _select(p)),
        ],
      ),
    );
  }

  // ── One person's route ──────────────────────────────────────────────────

  Widget _routePanel() {
    final p = _selected!;
    final r = _route;
    final isToday = _day == _today();
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: _K.indigo600, padding: EdgeInsets.zero),
              onPressed: _back,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('All employees', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
          Text(p.employeeName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _K.gray900)),
          Text('${p.employeeCode} · ${p.branchName}', style: const TextStyle(fontSize: 12, color: _K.gray500)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: _K.gray50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _K.gray200),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  onPressed: () => _shiftDay(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: InkWell(
                    onTap: _pickDay,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        isToday ? 'Today, ${formatDDMMMYYYY(_day)}' : '${formatEEE(_day)}, ${formatDDMMMYYYY(_day)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  onPressed: isToday ? null : () => _shiftDay(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_routeLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Loading...', style: TextStyle(fontSize: 13, color: _K.gray400)),
            )
          else if (r != null) ...[
            Text(
              '${r.points.length} location update${r.points.length == 1 ? '' : 's'} · '
              '${r.punches.length} punch${r.punches.length == 1 ? '' : 'es'}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray600),
            ),
            const SizedBox(height: 8),
            if (r.points.isEmpty && r.punches.isEmpty)
              const Text('No location data for this day.',
                  style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: _K.gray400))
            else
              for (final s in r.punches)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: s.punchType == 'IN' ? _K.emerald50 : _K.amber50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: s.punchType == 'IN' ? _K.emerald200 : _K.amber200),
                        ),
                        child: Text(
                          s.punchType,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: s.punchType == 'IN' ? _K.emerald700 : _K.amber700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(fmtWallTime(s.timestamp),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(s.locationName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: _K.gray500)),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.onTap});

  final LiveEmployee person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final last = p.lastPoint;
    final fresh = p.clockedIn && last != null && last.minutesAgo <= _staleMinutes;
    final dot = fresh ? _K.emerald500 : (p.clockedIn ? _K.amber600 : _K.gray300);
    final status = p.clockedIn
        ? (last != null ? 'Updated ${_ago(last.minutesAgo)}' : 'Clocked in · waiting for location')
        : 'Not clocked in';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.employeeName, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _K.gray900)),
                  Text(status, style: const TextStyle(fontSize: 12, color: _K.gray500)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, size: 18, color: _K.gray300),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
      ),
      child: child,
    );
  }
}