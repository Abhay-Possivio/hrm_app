// My Route (Mobile_App_API_Guide §5, GET tracking/my-route/): the
// employee's own route for a day, on a map, with their app punches.
// Only reachable when config's show_own_route is true; the server also
// answers 403 when the company hides routes.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:hrm_app/mobile/mobile_controller.dart';
import 'package:hrm_app/services/mobile_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

/// Map tiles. The public OpenStreetMap servers are fine for testing; for
/// production use a tile provider plan (see the setup notes).
const _tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Your app's package name (identifies the app to the tile server).
const _userAgentPackage = 'com.vivcom.hrm_app';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const amber500 = Color(0xFFF59E0B);
  static const amber600 = Color(0xFFD97706);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
}

class MyRoutePage extends StatefulWidget {
  const MyRoutePage({super.key});

  @override
  State<MyRoutePage> createState() => _MyRoutePageState();
}

class _MyRoutePageState extends State<MyRoutePage> {
  late DateTime _day = _today();
  MyRoute? _route;
  bool _loading = true;
  String? _error;
  int _loadId = 0;

  static DateTime _today() {
    final t = MobileController.instance.serverNow ?? DateTime.now();
    return DateTime(t.year, t.month, t.day);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await mobileService.myRoute(toDateKey(_day));
      if (mounted && id == _loadId) setState(() => _route = r);
    } catch (err) {
      if (!mounted || id != _loadId) return;
      setState(() {
        _route = null;
        _error = statusOf(err) == 403
            ? "Your company doesn't show route history."
            : isNetworkError(err)
                ? 'No internet connection.'
                : apiError(err, 'Could not load your route.');
      });
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  void _shift(int days) {
    final next = _day.add(Duration(days: days));
    if (next.isAfter(_today())) return;
    setState(() => _day = next);
    _load();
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
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = _route;
    final isToday = _day == _today();

    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = constraints.maxWidth >= 640 ? 24.0 : 16.0;
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            const Text('My route', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _K.gray900)),
            const SizedBox(height: 4),
            const Text(
              'Where your location was shared while you were clocked in.',
              style: TextStyle(fontSize: 13, color: _K.gray500),
            ),
            const SizedBox(height: 14),

            // Day picker
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _K.gray200),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous day',
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _pickDay,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          isToday ? 'Today, ${formatDDMMMYYYY(_day)}' : '${formatEEE(_day)}, ${formatDDMMMYYYY(_day)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next day',
                    onPressed: isToday ? null : () => _shift(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (_loading)
              const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              _Empty(icon: Icons.route_outlined, text: _error!, onRetry: _load)
            else if (r == null || (r.points.isEmpty && r.punches.every((p) => p.lat == null)))
              const _Empty(icon: Icons.location_off_outlined, text: 'No location was recorded on this day.')
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: constraints.maxWidth >= 640 ? 420 : 340,
                  child: _RouteMap(key: ValueKey(r.date), route: r),
                ),
              ),
              const SizedBox(height: 12),
              _Summary(route: r),
            ],
          ],
        );
      },
    );
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({super.key, required this.route});

  final MyRoute route;

  @override
  Widget build(BuildContext context) {
    final path = [for (final p in route.points) LatLng(p.lat, p.lng)];
    final punches = [for (final p in route.punches) if (p.lat != null && p.lng != null) p];
    final all = [...path, for (final p in punches) LatLng(p.lat!, p.lng!)];

    Marker dot(LatLng at, Color color, IconData icon, String tooltip) => Marker(
          point: at,
          width: 30,
          height: 30,
          child: Tooltip(
            message: tooltip,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
              ),
              child: Icon(icon, size: 15, color: Colors.white),
            ),
          ),
        );

    return FlutterMap(
      options: MapOptions(
        initialCenter: all.first,
        initialZoom: 15,
        initialCameraFit: all.length > 1
            ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(all), padding: const EdgeInsets.all(36), maxZoom: 17)
            : null,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(urlTemplate: _tileUrl, userAgentPackageName: _userAgentPackage),
        if (path.length > 1)
          PolylineLayer(
            polylines: [Polyline(points: path, strokeWidth: 4, color: _K.indigo500)],
          ),
        MarkerLayer(
          markers: [
            for (final p in route.points.skip(1).take(route.points.length > 2 ? route.points.length - 2 : 0))
              Marker(
                point: LatLng(p.lat, p.lng),
                width: 10,
                height: 10,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: _K.indigo500, width: 2),
                  ),
                ),
              ),
            for (final p in punches)
              dot(
                LatLng(p.lat!, p.lng!),
                p.punchType == 'IN' ? _K.emerald500 : _K.amber500,
                p.punchType == 'IN' ? Icons.login_rounded : Icons.logout_rounded,
                '${p.punchType == 'IN' ? 'Clocked in' : 'Clocked out'} at ${fmtWallTime(p.timestamp)}',
              ),
          ],
        ),
        const RichAttributionWidget(
          attributions: [TextSourceAttribution('OpenStreetMap contributors')],
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.route});

  final MyRoute route;

  @override
  Widget build(BuildContext context) {
    final pts = route.points;
    Widget stat(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _K.gray900)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(12), border: Border.all(color: _K.gray100)),
          child: Row(
            children: [
              stat('Locations shared', '${pts.length}'),
              stat('First', pts.isEmpty ? '—' : fmtWallTime(pts.first.t)),
              stat('Last', pts.isEmpty ? '—' : fmtWallTime(pts.last.t)),
            ],
          ),
        ),
        if (route.punches.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final p in route.punches)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    p.punchType == 'IN' ? Icons.login_rounded : Icons.logout_rounded,
                    size: 18,
                    color: p.punchType == 'IN' ? _K.emerald600 : _K.amber600,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${p.punchType == 'IN' ? 'Clocked in' : 'Clocked out'} at ${fmtWallTime(p.timestamp)}'
                      '${p.locationName.isNotEmpty ? ' · ${p.locationName}' : ''}',
                      style: const TextStyle(fontSize: 13, color: _K.gray600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
      decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(16), border: Border.all(color: _K.gray100)),
      child: Column(
        children: [
          Icon(icon, size: 34, color: _K.gray400),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: _K.gray500)),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _K.indigo600),
              onPressed: onRetry,
              child: const Text('Try again', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}