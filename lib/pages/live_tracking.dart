// Port of features/admin/mobile/LiveTrackingPage.tsx: live positions of
// clocked-in employees, and any one employee's route for a day. HR / admin
// only (/admin/tracking): team leads no longer have a tracking view. Every
// view is recorded in the audit trail on the server.
//
// The live view refreshes every minute (paused while the app is in the
// background). Phones: map on top, people below. Wide screens: people beside
// the map.
//
// Compact layout: one-line header (icon · title · privacy note · refresh), 320 px people panel with
// a clocked-in count, 8 px status dots and two-line rows; tighter map footnote.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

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
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo700 = Color(0xFF4338CA);
  static const sky500 = Color(0xFF0EA5E9);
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

  /// "Zoom to": the map zooms right in on this spot (a new key repeats it).
  ({double lat, double lng, int key})? _focus;
  final _mapKey = GlobalKey();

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
    // Keeps running while one employee is open, so their exact position stays current.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _loadLive(silent: true));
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
      _focus = null;
    });
    _loadRoute();
  }

  void _back() {
    setState(() {
      _selected = null;
      _route = null;
      _focus = null;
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
        final phone = constraints.maxWidth < 640;
        final pad = phone ? 12.0 : 20.0;
        final mapHeight = wide ? 560.0 : (MediaQuery.sizeOf(context).height * 0.42).clamp(240.0, 400.0).toDouble();

        final header = Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _K.indigo50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _K.indigo100),
              ),
              child: const Icon(Icons.navigation_outlined, size: 18, color: _K.indigo600),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Live Tracking',
                      style: TextStyle(
                          fontSize: phone ? 17 : 19, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: _K.gray900),
                    ),
                  ),
                  const Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 12, color: _K.gray400),
                      SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Locations are shared only while employees are clocked in. Every view is recorded in the audit trail.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Refresh',
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: _K.gray200),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              visualDensity: VisualDensity.compact,
              onPressed: _selected == null ? () => _loadLive() : _loadRoute,
              icon: _loading && _selected == null
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 18, color: _K.gray600),
            ),
          ],
        );

        final panel = _selected == null ? _peoplePanel() : _routePanel();
        final map = KeyedSubtree(key: _mapKey, child: _map(mapHeight));
        const footnote = Padding(
          padding: EdgeInsets.only(top: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_rounded, size: 12, color: _K.gray400),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Live view refreshes every minute. Blue = live position (ring = GPS accuracy), green = clock-in '
                  'position, grey = no update for over 20 minutes. Switch to Satellite at the top right of the map '
                  'to see the actual buildings.',
                  style: TextStyle(fontSize: 10.5, height: 1.35, color: _K.gray500),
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
              const SizedBox(height: 12),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: panel),
                    const SizedBox(width: 12),
                    Expanded(child: Column(children: [map, footnote])),
                  ],
                )
              else ...[
                map,
                footnote,
                const SizedBox(height: 10),
                panel,
              ],
            ],
          ),
        );
      },
    );
  }

  /// Where the selected employee is: today, the live position (refreshed every minute);
  /// another day, the last point of that day.
  ({double lat, double lng, int? accuracyM, String when})? _here() {
    final sel = _selected;
    if (sel == null) return null;
    final live = _people.where((p) => p.employeeId == sel.employeeId).firstOrNull ?? sel;
    final lp = live.lastPoint;
    if (_day == _today() && lp != null) {
      return (
        lat: lp.lat,
        lng: lp.lng,
        accuracyM: lp.accuracyM,
        when: '${lp.fromPunch ? 'Clock-in position · ' : ''}${_ago(lp.minutesAgo)}',
      );
    }
    final drawn = _route?.drawn;
    if (drawn == null || drawn.isEmpty) return null;
    final last = drawn.last;
    return (lat: last.lat, lng: last.lng, accuracyM: last.accuracyM, when: 'Last update ${fmtWallTime(last.t)}');
  }

  void _zoomTo(double lat, double lng) {
    setState(() => _focus = (lat: lat, lng: lng, key: DateTime.now().millisecondsSinceEpoch));
    // On phones the map is above this panel: bring it into view.
    final ctx = _mapKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  }

  Future<void> _copyCoords(String coords) async {
    try {
      await Clipboard.setData(ClipboardData(text: coords));
      if (mounted) showToast(context, 'Coordinates copied');
    } catch (_) {
      if (mounted) showToast(context, 'Could not copy', error: true);
    }
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    var ok = false;
    try {
      ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) showToast(context, 'Could not open Google Maps', error: true);
  }

  Widget _exactPosition(({double lat, double lng, int? accuracyM, String when}) here) {
    final coords = '${here.lat.toStringAsFixed(6)}, ${here.lng.toStringAsFixed(6)}';
    Widget action(String label, IconData icon, VoidCallback onTap, {bool primary = false}) => Material(
          color: primary ? _K.indigo600 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: primary ? null : Border.all(color: _K.gray200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: primary ? Colors.white : _K.gray600),
                  const SizedBox(width: 5),
                  Text(label,
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600, color: primary ? Colors.white : _K.gray900)),
                ],
              ),
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _K.indigo50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _K.indigo100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('EXACT POSITION',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _K.indigo700)),
          const SizedBox(height: 2),
          SelectableText(coords,
              style: const TextStyle(fontSize: 13, fontFamily: 'monospace', color: _K.gray900)),
          const SizedBox(height: 2),
          Text(
            '${here.when}${here.accuracyM != null && here.accuracyM! > 0 ? ' · accurate to ±${here.accuracyM} m' : ''}',
            style: const TextStyle(fontSize: 11, color: _K.gray500),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              action('Zoom to', Icons.center_focus_strong_outlined, () => _zoomTo(here.lat, here.lng), primary: true),
              action('Copy', Icons.copy_rounded, () => _copyCoords(coords)),
              action('Google Maps', Icons.open_in_new_rounded, () => _openGoogleMaps(here.lat, here.lng)),
            ],
          ),
        ],
      ),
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
      final drawn = r.drawn;
      final here = _here();
      return LocationMap(
        key: ValueKey('route-${person.employeeId}-${r.date}'),
        height: height,
        focus: _focus,
        zones: [
          for (final l in r.locations)
            MapZone(
              lat: l.latitude,
              lng: l.longitude,
              radius: l.radiusM.toDouble(),
              label: r.roles[l.id] != null ? '${l.name} · ${r.roles[l.id]}' : l.name,
              color: r.roles[l.id] != null ? _K.emerald600 : _K.indigo600,
            ),
          // Dashed on the web: how far off the reading may be.
          if (here != null && (here.accuracyM ?? 0) > 10)
            MapZone(lat: here.lat, lng: here.lng, radius: here.accuracyM!.toDouble(), color: _K.sky500),
        ],
        route: [for (final p in drawn) (lat: p.lat, lng: p.lng)],
        pins: [
          for (final p in r.punches)
            if (p.lat != null && p.lng != null)
              MapPin(
                lat: p.lat!,
                lng: p.lng!,
                label: '${p.punchType} ${fmtWallTime(p.timestamp)}',
                color: p.punchType == 'IN' ? _K.emerald600 : _K.amber600,
              ),
          if (here != null)
            MapPin(
              lat: here.lat,
              lng: here.lng,
              label: '${here.when}${here.accuracyM != null && here.accuracyM! > 0 ? ' (±${here.accuracyM} m)' : ''}',
              color: _K.indigo600,
              big: true,
            ),
        ],
      );
    }

    final onMap = _filtered.where((p) => p.lastPoint != null).toList();
    return LocationMap(
      key: ValueKey('live-${onMap.isNotEmpty}'),
      height: height,
      // A ring shows how rough a live reading is (only when it is worse than 30 m).
      zones: [
        for (final p in onMap)
          if (!p.lastPoint!.fromPunch && (p.lastPoint!.accuracyM ?? 0) > 30)
            MapZone(
              lat: p.lastPoint!.lat,
              lng: p.lastPoint!.lng,
              radius: p.lastPoint!.accuracyM!.toDouble(),
              color: _K.gray400,
            ),
      ],
      pins: [
        for (final p in onMap)
          MapPin(
            lat: p.lastPoint!.lat,
            lng: p.lastPoint!.lng,
            label: p.lastPoint!.fromPunch
                ? '${p.employeeName} · clock-in position · ${_ago(p.lastPoint!.minutesAgo)}'
                : '${p.employeeName} · ${_ago(p.lastPoint!.minutesAgo)}',
            color: p.lastPoint!.minutesAgo > _staleMinutes
                ? _K.gray400
                : p.lastPoint!.fromPunch
                    ? _K.emerald600
                    : _K.indigo600,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text.rich(TextSpan(
              text: 'People',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900),
              children: [
                TextSpan(
                  text: '  ${_people.where((p) => p.clockedIn).length} clocked in · ${_people.length} total',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: _K.gray500),
                ),
              ],
            )),
          ),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search employee...',
              hintStyle: const TextStyle(fontSize: 13, color: _K.gray400),
              prefixIcon: const Icon(Icons.search_rounded, size: 17, color: _K.gray400),
              isDense: true,
              filled: true,
              fillColor: _K.gray50,
              contentPadding: const EdgeInsets.symmetric(vertical: 9),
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
          const SizedBox(height: 6),
          if (_loading && _people.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50),
            )
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Text(
                "No employees with live location. Turn it on in the employee's profile (Mobile Punch tab).",
                style: TextStyle(fontSize: 12, color: _K.gray500),
              ),
            )
          else
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: _K.gray100, indent: 26),
              _PersonRow(person: list[i], onTap: () => _select(list[i])),
            ],
        ],
      ),
    );
  }

  // ── One person's route ──────────────────────────────────────────────────

  Widget _routePanel() {
    final p = _selected!;
    final r = _route;
    final isToday = _day == _today();
    final here = _here();
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'All employees',
                onPressed: _back,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                icon: const Icon(Icons.arrow_back_rounded, size: 18, color: _K.indigo600),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.employeeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
                    Text('${p.employeeCode} · ${p.branchName}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                ),
                Expanded(
                  child: InkWell(
                    onTap: _pickDay,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        isToday ? 'Today, ${formatDDMMMYYYY(_day)}' : '${formatEEE(_day)}, ${formatDDMMMYYYY(_day)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next day',
                  onPressed: isToday ? null : () => _shiftDay(1),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (here != null) _exactPosition(here),
          if (_routeLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50),
            )
          else if (r != null) ...[
            Text(
              '${r.drawn.length} location update${r.drawn.length == 1 ? '' : 's'} · '
              '${r.punches.length} punch${r.punches.length == 1 ? '' : 'es'}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray600),
            ),
            if (r.points.length > r.drawn.length)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${r.points.length - r.drawn.length} rough reading${r.points.length - r.drawn.length == 1 ? '' : 's'} '
                  '(weak GPS) left off the map.',
                  style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                ),
              ),
            if (r.mode == 'ANYWHERE')
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  r.roles.isEmpty
                      ? 'Field staff: can punch from anywhere.'
                      : 'Field staff: can punch from anywhere, except the places marked in green.',
                  style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                ),
              ),
            const SizedBox(height: 6),
            if (r.points.isEmpty && r.punches.isEmpty)
              const Text('No location data for this day.',
                  style: TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: _K.gray400))
            else
              for (final s in r.punches)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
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
        ? (last == null
            ? 'Clocked in · waiting for location'
            : last.fromPunch
                ? 'Clock-in position · ${_ago(last.minutesAgo)}'
                : 'Updated ${_ago(last.minutesAgo)}${last.accuracyM != null ? ' · ±${last.accuracyM} m' : ''}')
        : 'Not clocked in';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.employeeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
                  Text(status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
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
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray100),
      ),
      child: child,
    );
  }
}