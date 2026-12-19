// Port of components/mobile/LocationMap.tsx: a map that shows work-location
// circles, markers (optionally tappable) and a route line, and (in edit mode)
// lets HR place a location by tapping the map or searching an address.
//
// Tiles and address search default to the public OpenStreetMap servers (fine
// for light use). In production point them at your own proxy, like the web
// (deploy/nginx-security.conf), so OpenStreetMap never sees which HR user looks
// at which area:
//   flutter build ... --dart-define=MAP_TILE_URL=https://your.server/tiles/{z}/{x}/{y}.png
//                     --dart-define=MAP_SEARCH_URL=https://your.server/geo/search
// Search runs only on submit, as Nominatim's usage policy asks.
//
// In edit mode there is also "Use my location", which places the pin at the
// phone's GPS position (handy when HR is standing at the site).
//
// Like the web, every map has a Map / Satellite / Satellite + roads switch at
// the top right (the choice is remembered on the phone) and a scale bar.
// Satellite photos come from Esri World Imagery; point them at your proxy too:
//                     --dart-define=MAP_ESRI_URL=https://your.server/esri

import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hrm_app/mobile/geo.dart';

const mapTileUrl = String.fromEnvironment('MAP_TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
const _searchUrl = String.fromEnvironment('MAP_SEARCH_URL', defaultValue: 'https://nominatim.openstreetmap.org/search');

/// The app's package name, which identifies the app to the tile and search servers.
const mapUserAgentPackage = 'com.vivcom.hrm_app';

const _defaultCenter = LatLng(25.2048, 55.2708); // Dubai, like the web

// Satellite photos (Esri World Imagery) plus a road / place-name overlay.
const _esriBase =
    String.fromEnvironment('MAP_ESRI_URL', defaultValue: 'https://server.arcgisonline.com/ArcGIS/rest/services');
const _satUrl = '$_esriBase/World_Imagery/MapServer/tile/{z}/{y}/{x}';
const _roadsUrl = '$_esriBase/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}';
const _placesUrl = '$_esriBase/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';

/// Tiles stop at 19; one more level enlarges them so a single building fills the view.
const mapMaxZoom = 20.0;

enum MapLayerKind { street, satellite, hybrid }

const _layerKey = 'hrm.map.layer';

/// The chosen map layer, shared by every map and remembered on the phone.
final mapLayer = _MapLayerNotifier();

class _MapLayerNotifier extends ValueNotifier<MapLayerKind> {
  _MapLayerNotifier() : super(MapLayerKind.street) {
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_layerKey);
      if (v == 'satellite') value = MapLayerKind.satellite;
      if (v == 'hybrid') value = MapLayerKind.hybrid;
    }).catchError((_) {});
  }

  void choose(MapLayerKind k) {
    value = k;
    SharedPreferences.getInstance().then((p) => p.setString(_layerKey, k.name)).catchError((_) => false);
  }
}

/// The base tiles for the chosen layer. Put it first in a FlutterMap's children.
class MapTiles extends StatelessWidget {
  const MapTiles({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MapLayerKind>(
        valueListenable: mapLayer,
        builder: (context, layer, _) => Stack(
          children: [
            if (layer == MapLayerKind.street)
              TileLayer(
                key: const ValueKey('street'),
                urlTemplate: mapTileUrl,
                userAgentPackageName: mapUserAgentPackage,
                maxNativeZoom: 19,
                maxZoom: mapMaxZoom,
              )
            else
              TileLayer(
                key: const ValueKey('sat'),
                urlTemplate: _satUrl,
                userAgentPackageName: mapUserAgentPackage,
                maxNativeZoom: 19,
                maxZoom: mapMaxZoom,
              ),
            // Esri draws road names only to level 18 and place names to 16; past one level of
            // enlargement they are hidden, so the labels never blow up over the photo.
            if (layer == MapLayerKind.hybrid) ...[
              TileLayer(
                key: const ValueKey('roads'),
                urlTemplate: _roadsUrl,
                userAgentPackageName: mapUserAgentPackage,
                maxNativeZoom: 18,
                maxZoom: 19,
              ),
              TileLayer(
                key: const ValueKey('places'),
                urlTemplate: _placesUrl,
                userAgentPackageName: mapUserAgentPackage,
                maxNativeZoom: 16,
                maxZoom: 17,
              ),
            ],
          ],
        ),
      );
}

/// Credits for the chosen layer. Put it last in a FlutterMap's children.
class MapCredits extends StatelessWidget {
  const MapCredits({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MapLayerKind>(
        valueListenable: mapLayer,
        builder: (context, layer, _) => RichAttributionWidget(
          key: ValueKey(layer == MapLayerKind.street),
          attributions: [
            layer == MapLayerKind.street
                ? const TextSourceAttribution('OpenStreetMap contributors')
                : const TextSourceAttribution('Imagery © Esri, Maxar, Earthstar Geographics'),
          ],
        ),
      );
}

/// Map / Satellite / Satellite + roads buttons.
class MapLayerSwitch extends StatelessWidget {
  const MapLayerSwitch({super.key});

  static const _labels = {
    MapLayerKind.street: 'Map',
    MapLayerKind.satellite: 'Satellite',
    MapLayerKind.hybrid: 'Satellite + roads',
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MapLayerKind>(
        valueListenable: mapLayer,
        builder: (context, layer, _) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE5E7EB)),
            boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final k in MapLayerKind.values)
                Semantics(
                  button: true,
                  selected: layer == k,
                  child: InkWell(
                    onTap: () => mapLayer.choose(k),
                    child: Container(
                      color: layer == k ? _indigo : null,
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                      child: Text(
                        _labels[k]!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: layer == k ? Colors.white : const Color(0xFF374151),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// A metric scale bar (bottom left). Put it in a FlutterMap's children.
class MapScaleBar extends StatelessWidget {
  const MapScaleBar({super.key});

  static String _fmt(double m) => m >= 1000 ? '${(m / 1000).round()} km' : '${m.round()} m';

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    // Metres per screen pixel at the centre of the map (256-pixel tiles).
    final mpp = 156543.03392 * math.cos(camera.center.latitude * math.pi / 180) / math.pow(2, camera.zoom);
    if (!mpp.isFinite || mpp <= 0) return const SizedBox.shrink();
    // The longest round length (1, 2 or 5 × 10ⁿ m) that fits in 90 pixels.
    var metres = 1.0;
    for (var p = 0; p < 8; p++) {
      for (final f in const [1, 2, 5]) {
        final m = f * math.pow(10, p).toDouble();
        if (m / mpp <= 90) metres = m;
      }
    }
    final width = metres / mpp;
    return Align(
      alignment: Alignment.bottomLeft,
      child: IgnorePointer(
        child: Container(
          margin: const EdgeInsets.only(left: 8, bottom: 8),
          padding: const EdgeInsets.fromLTRB(4, 1, 4, 0),
          width: width + 8,
          decoration: const BoxDecoration(
            color: Color(0xB3FFFFFF),
            border: Border(
              left: BorderSide(color: Color(0xFF374151), width: 2),
              right: BorderSide(color: Color(0xFF374151), width: 2),
              bottom: BorderSide(color: Color(0xFF374151), width: 2),
            ),
          ),
          child: Text(_fmt(metres),
              maxLines: 1, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
        ),
      ),
    );
  }
}
const _indigo = Color(0xFF4F46E5);

class MapZone {
  const MapZone({required this.lat, required this.lng, required this.radius, this.label, this.color = _indigo});

  final double lat;
  final double lng;
  final double radius; // metres
  final String? label;
  final Color color;
}

class MapPin {
  const MapPin({required this.lat, required this.lng, this.label, this.color = _indigo, this.onTap, this.big = false});

  final double lat;
  final double lng;
  final String? label;
  final Color color;
  final VoidCallback? onTap;

  /// Larger dot (e.g. people on the live map).
  final bool big;
}

/// The point being edited (null lat/lng = not placed yet).
class MapEditPoint {
  const MapEditPoint({required this.lat, required this.lng, required this.radius});

  final double? lat;
  final double? lng;
  final double radius;
}

class LocationMap extends StatefulWidget {
  const LocationMap({
    super.key,
    this.zones = const [],
    this.pins = const [],
    this.route = const [],
    this.edit,
    this.onEditChange,
    this.height = 280,
    this.focus,
  });

  final List<MapZone> zones;
  final List<MapPin> pins;

  /// A path drawn as a line (lat, lng in time order).
  final List<({double lat, double lng})> route;

  /// Edit mode: shows the point + its radius, a search box, and moves on tap.
  final MapEditPoint? edit;
  final void Function(double lat, double lng)? onEditChange;
  final double height;

  /// Zoom right in on this spot; a new `key` repeats the zoom on the same spot.
  final ({double lat, double lng, int key})? focus;

  @override
  State<LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends State<LocationMap> {
  final _map = MapController();

  /// Set when the pin moved by tapping the map (the map then stays where it is).
  bool _placedOnMap = false;
  bool _locating = false;
  ({String text, bool warn})? _note;

  @override
  void didUpdateWidget(covariant LocationMap old) {
    super.didUpdateWidget(old);
    final f = widget.focus;
    if (f != null && f.key != old.focus?.key) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _map.move(LatLng(f.lat, f.lng), 19);
        } catch (_) {}
      });
    }
    // A pin set from outside the map (coordinates typed or pasted) moves the map to it.
    final e = widget.edit;
    if (e?.lat == null || e?.lng == null) return;
    if (e!.lat == old.edit?.lat && e.lng == old.edit?.lng) return;
    if (_placedOnMap) {
      _placedOnMap = false;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _flyTo(e.lat!, e.lng!));
    }
  }

  void _pick(double lat, double lng) {
    _placedOnMap = true;
    widget.onEditChange?.call(lat, lng);
  }

  /// "Use my location": put the pin at the phone's position.
  Future<void> _locate() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _note = null;
    });
    try {
      final access = await locationAccess(request: true);
      if (access != LocationAccess.ok) {
        setState(() => _note = (
              text: access == LocationAccess.serviceOff
                  ? 'Location is turned off on this phone. Turn it on, or search the address instead.'
                  : 'Location permission is off. Allow it in Settings, or search the address instead.',
              warn: true,
            ));
        return;
      }
      final p = await freshFix();
      if (!mounted) return;
      final acc = p.accuracy.round();
      widget.onEditChange?.call(p.latitude, p.longitude); // moves the map via didUpdateWidget
      setState(() => _note = acc > 100
          ? (text: 'Approximate location (±$acc m). Tap the map to set the exact spot.', warn: true)
          : (text: 'Your location (±$acc m). Tap the map to adjust.', warn: false));
    } catch (_) {
      if (mounted) {
        setState(() => _note = (text: 'Could not get your location. Search the address or tap the map instead.', warn: true));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  List<LatLng> get _fitPoints => [
        for (final z in widget.zones) LatLng(z.lat, z.lng),
        for (final p in widget.pins) LatLng(p.lat, p.lng),
        for (final r in widget.route) LatLng(r.lat, r.lng),
        if (widget.edit?.lat != null && widget.edit?.lng != null) LatLng(widget.edit!.lat!, widget.edit!.lng!),
      ];

  void _flyTo(double lat, double lng) {
    try {
      _map.move(LatLng(lat, lng), 16);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final pts = _fitPoints;
    final edit = widget.edit;
    final editPoint = (edit?.lat != null && edit?.lng != null) ? LatLng(edit!.lat!, edit.lng!) : null;

    final map = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: pts.isNotEmpty ? pts.first : _defaultCenter,
                initialZoom: pts.isNotEmpty ? 15 : 11,
                maxZoom: mapMaxZoom,
                initialCameraFit: pts.length > 1
                    ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(48), maxZoom: 17)
                    : null,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                onTap: widget.onEditChange == null
                    ? null
                    : (_, point) => _pick(point.latitude, point.longitude),
              ),
              children: [
                const MapTiles(),
                CircleLayer(
                  circles: [
                    for (final z in widget.zones)
                      CircleMarker(
                        point: LatLng(z.lat, z.lng),
                        radius: z.radius,
                        useRadiusInMeter: true,
                        color: z.color.withValues(alpha: 0.12),
                        borderColor: z.color,
                        borderStrokeWidth: 2,
                      ),
                    if (editPoint != null)
                      CircleMarker(
                        point: editPoint,
                        radius: edit!.radius,
                        useRadiusInMeter: true,
                        color: _indigo.withValues(alpha: 0.15),
                        borderColor: _indigo,
                        borderStrokeWidth: 2,
                      ),
                  ],
                ),
                if (widget.route.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [for (final r in widget.route) LatLng(r.lat, r.lng)],
                        strokeWidth: 4,
                        color: _indigo.withValues(alpha: 0.75),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    for (final z in widget.zones)
                      if (z.label != null)
                        Marker(
                          point: LatLng(z.lat, z.lng),
                          width: 160,
                          height: 26,
                          child: Center(child: _Label(text: z.label!, color: z.color)),
                        ),
                    for (final p in widget.pins)
                      Marker(
                        point: LatLng(p.lat, p.lng),
                        width: p.big ? 30 : 22,
                        height: p.big ? 30 : 22,
                        child: Semantics(
                          button: p.onTap != null,
                          label: p.label,
                          child: GestureDetector(
                            onTap: p.onTap,
                            child: Tooltip(
                              message: p.label ?? '',
                              triggerMode: p.onTap == null ? TooltipTriggerMode.tap : TooltipTriggerMode.longPress,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.color,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2.5),
                                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (editPoint != null)
                      Marker(
                        point: editPoint,
                        width: 36,
                        height: 36,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on, size: 36, color: _indigo),
                      ),
                  ],
                ),
                const MapScaleBar(),
                const MapCredits(),
              ],
            ),
            const Positioned(top: 8, right: 8, child: MapLayerSwitch()),
          ],
        ),
      ),
    );

    if (widget.onEditChange == null) return map;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AddressSearch(onPick: (lat, lng) {
          _pick(lat, lng);
          _flyTo(lat, lng);
        }),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: _indigo, visualDensity: VisualDensity.compact),
            onPressed: _locating ? null : _locate,
            icon: _locating
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Use my location', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 4),
        map,
        const SizedBox(height: 4),
        Text(
          _note?.text ?? 'Tap the map to place the location.',
          style: TextStyle(fontSize: 11.5, color: _note?.warn == true ? const Color(0xFF92400E) : const Color(0xFF6B7280)),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

// ── Address search (OpenStreetMap Nominatim) ────────────────────────────────

class _Place {
  const _Place(this.name, this.lat, this.lng);

  final String name;
  final double lat;
  final double lng;
}

final _nominatim = Dio(BaseOptions(
  connectTimeout: const Duration(seconds: 10),
  receiveTimeout: const Duration(seconds: 10),
  headers: {'User-Agent': 'BTrillions HRM ($mapUserAgentPackage)', 'Accept': 'application/json'},
));

class _AddressSearch extends StatefulWidget {
  const _AddressSearch({required this.onPick});

  final void Function(double lat, double lng) onPick;

  @override
  State<_AddressSearch> createState() => _AddressSearchState();
}

class _AddressSearchState extends State<_AddressSearch> {
  final _text = TextEditingController();
  bool _busy = false;
  List<_Place>? _results;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _text.text.trim();
    if (q.length < 3 || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await _nominatim.get(_searchUrl, queryParameters: {'format': 'json', 'limit': 5, 'q': q});
      final list = res.data is List ? res.data as List : const [];
      final places = <_Place>[
        for (final r in list)
          if (r is Map)
            _Place('${r['display_name'] ?? ''}', double.tryParse('${r['lat']}') ?? 0, double.tryParse('${r['lon']}') ?? 0),
      ];
      if (mounted) setState(() => _results = places);
    } catch (_) {
      if (mounted) setState(() => _error = 'Search failed. Check the connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _text,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _run(),
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Search an address or place...',
            hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF9CA3AF)),
            isDense: true,
            filled: true,
            fillColor: const Color(0xFFF9FAFB),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            suffixIcon: IconButton(
              tooltip: 'Search address',
              onPressed: _run,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search_rounded),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _indigo),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_error!, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626))),
          ),
        if (results != null)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: results.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No places found.', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                  )
                : Column(
                    children: [
                      for (final p in results)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.place_outlined, size: 18),
                          title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                          onTap: () {
                            setState(() => _results = null);
                            widget.onPick(p.lat, p.lng);
                          },
                        ),
                    ],
                  ),
          ),
      ],
    );
  }
}