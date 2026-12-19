// The mobile punch & live tracking API (/core/mobile/..., backend
// core/mobile_views.py). Every call carries the device headers.

import 'package:dio/dio.dart';

import 'package:hrm_app/api/api_client.dart';
import 'package:hrm_app/mobile/device_identity.dart';

int _int(dynamic v, [int fallback = 0]) => v is num ? v.round() : int.tryParse('$v') ?? fallback;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
double _double(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
double? _doubleOrNull(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
String _str(dynamic v) => v == null ? '' : '$v';
String? _strOrNull(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';
bool _bool(dynamic v) => v == true;
Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const {};
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];

// ── Models ──────────────────────────────────────────────────────────────────

class WorkLocation {
  const WorkLocation({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.radiusM,
    this.isActive = true,
  });

  final int id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;

  /// This employee's effective radius.
  final int radiusM;

  /// A switched-off location cannot be used for punching.
  final bool isActive;

  factory WorkLocation.fromJson(Map<String, dynamic> j) => WorkLocation(
        id: _int(j['id']),
        name: _str(j['name']),
        address: _str(j['address']),
        latitude: _double(j['latitude']),
        longitude: _double(j['longitude']),
        radiusM: _int(j['radius_m'], 100),
        isActive: j['is_active'] != false,
      );
}

class LastPunch {
  const LastPunch({required this.punchType, required this.timestamp, required this.locationName});

  final String punchType;
  final String timestamp; // company wall clock
  final String locationName;
}

class LiveTrackingInfo {
  const LiveTrackingInfo({
    required this.enabled,
    required this.noticeRequired,
    required this.noticeText,
    required this.noticeVersion,
    required this.intervalMin,
    required this.active,
  });

  final bool enabled;
  final bool noticeRequired;
  final String noticeText;
  final int noticeVersion;
  final int intervalMin;

  /// Location should be shared right now (clocked in, notice accepted).
  final bool active;

  factory LiveTrackingInfo.fromJson(Map<String, dynamic> j) => LiveTrackingInfo(
        enabled: _bool(j['enabled']),
        noticeRequired: _bool(j['notice_required']),
        noticeText: _str(j['notice_text']),
        noticeVersion: _int(j['notice_version'], 1),
        intervalMin: _int(j['interval_min'], 5),
        active: _bool(j['active']),
      );
}

/// GET config/: what the app may do right now.
class MobileConfig {
  const MobileConfig({
    required this.enabled,
    required this.disabledReason,
    required this.employeeName,
    required this.employeeCode,
    required this.mode,
    required this.locations,
    this.inLocation,
    this.outLocation,
    required this.zoneAppliesTo,
    required this.maxAccuracyM,
    required this.earliestClockIn,
    required this.clockedIn,
    required this.punchStatus,
    required this.lastPunch,
    required this.phoneRegistered,
    required this.isThisPhone,
    required this.live,
    required this.showOwnRoute,
    required this.serverTime,
  });

  final bool enabled;
  final String disabledReason;
  final String employeeName;
  final String employeeCode;

  /// ZONE (only at work locations) or ANYWHERE.
  final String mode;
  final List<WorkLocation> locations;

  /// Anywhere mode only: the day's first clock-in must be here (null = anywhere).
  final WorkLocation? inLocation;

  /// Anywhere mode only: clock-outs must be here (null = anywhere).
  final WorkLocation? outLocation;

  /// BOTH or IN_ONLY (clock-out allowed anywhere).
  final String zoneAppliesTo;
  final int maxAccuracyM;
  final String? earliestClockIn;
  final bool clockedIn;
  final String punchStatus;
  final LastPunch? lastPunch;
  final bool phoneRegistered;
  final bool isThisPhone;
  final LiveTrackingInfo live;
  final bool showOwnRoute;
  final String serverTime;

  factory MobileConfig.fromJson(Map<String, dynamic> j) {
    final emp = _map(j['employee']);
    final last = j['last_punch'] is Map ? _map(j['last_punch']) : null;
    final phone = _map(j['phone']);
    return MobileConfig(
      enabled: _bool(j['enabled']),
      disabledReason: _str(j['disabled_reason']),
      employeeName: _str(emp['name']),
      employeeCode: _str(emp['employee_code']),
      mode: _str(j['mode']).isEmpty ? 'ZONE' : _str(j['mode']),
      locations: [for (final l in _list(j['locations'])) WorkLocation.fromJson(l)],
      inLocation: j['in_location'] is Map ? WorkLocation.fromJson(_map(j['in_location'])) : null,
      outLocation: j['out_location'] is Map ? WorkLocation.fromJson(_map(j['out_location'])) : null,
      zoneAppliesTo: _str(j['zone_applies_to']).isEmpty ? 'BOTH' : _str(j['zone_applies_to']),
      maxAccuracyM: _int(j['max_accuracy_m'], 100),
      earliestClockIn: _strOrNull(j['earliest_clock_in']),
      clockedIn: _bool(j['clocked_in']),
      punchStatus: _str(j['punch_status']),
      lastPunch: last == null
          ? null
          : LastPunch(
              punchType: _str(last['punch_type']),
              timestamp: _str(last['timestamp']),
              locationName: _str(last['location_name']),
            ),
      phoneRegistered: _bool(phone['registered']),
      isThisPhone: _bool(phone['is_this_phone']),
      live: LiveTrackingInfo.fromJson(_map(j['live_tracking'])),
      showOwnRoute: j['show_own_route'] != false,
      serverTime: _str(j['server_time']),
    );
  }
}

/// A punch as the app sends it (also what the offline queue stores).
class PunchRequest {
  const PunchRequest({
    required this.clientUuid,
    required this.punchType,
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.capturedAt,
    required this.isMock,
    required this.user,
  });

  final String clientUuid;
  final String punchType;
  final double latitude;
  final double longitude;
  final double accuracyM;

  /// When the button was tapped, ISO with the phone's offset.
  final String capturedAt;
  final bool isMock;

  /// Username the punch belongs to (a queued punch is only sent for them).
  final String user;

  Map<String, dynamic> toBody() => {
        'client_uuid': clientUuid,
        'punch_type': punchType,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyM.round(),
        'captured_at': capturedAt,
        'is_mock': isMock,
      };

  Map<String, dynamic> toJson() => {...toBody(), 'user': user};

  factory PunchRequest.fromJson(Map<String, dynamic> j) => PunchRequest(
        clientUuid: _str(j['client_uuid']),
        punchType: _str(j['punch_type']),
        latitude: _double(j['latitude']),
        longitude: _double(j['longitude']),
        accuracyM: _double(j['accuracy_m']),
        capturedAt: _str(j['captured_at']),
        isMock: _bool(j['is_mock']),
        user: _str(j['user']),
      );
}

/// POST punch/ answer (200 for both ACCEPTED and BLOCKED).
class PunchAnswer {
  const PunchAnswer({
    required this.result,
    required this.message,
    required this.punchType,
    required this.punchTime,
    required this.locationName,
    required this.distanceM,
    required this.flagged,
  });

  final String result;
  final String message;
  final String punchType;
  final String punchTime;
  final String locationName;
  final int? distanceM;
  final bool flagged;

  bool get accepted => result == 'ACCEPTED';

  factory PunchAnswer.fromJson(Map<String, dynamic> j) => PunchAnswer(
        result: _str(j['result']),
        message: _str(j['message']),
        punchType: _str(j['punch_type']),
        punchTime: _str(j['punch_time']),
        locationName: _str(j['location_name']),
        distanceM: _intOrNull(j['distance_m']),
        flagged: _bool(j['flagged']),
      );
}

/// GET punches/: one of the employee's own mobile punches.
class MyMobilePunch {
  const MyMobilePunch({
    required this.id,
    required this.punchType,
    required this.timestamp,
    required this.result,
    required this.message,
    required this.blockLabel,
    required this.flags,
    required this.flagLabels,
    required this.locationName,
    required this.distanceM,
    required this.review,
    required this.reviewComment,
  });

  final int id;
  final String punchType;
  final String timestamp;

  /// ACCEPTED or BLOCKED.
  final String result;
  final String message;
  final String blockLabel;
  final List<String> flags;
  final List<String> flagLabels;
  final String locationName;
  final int? distanceM;

  /// NONE, ACCEPTED (by HR) or REJECTED (by HR).
  final String review;
  final String reviewComment;

  factory MyMobilePunch.fromJson(Map<String, dynamic> j) => MyMobilePunch(
        id: _int(j['id']),
        punchType: _str(j['punch_type']),
        timestamp: _str(j['timestamp']),
        result: _str(j['result']),
        message: _str(j['message']),
        blockLabel: _str(j['block_label']),
        flags: [for (final f in (j['flags'] as List? ?? const [])) '$f'],
        flagLabels: [for (final f in (j['flag_labels'] as List? ?? const [])) '$f'],
        locationName: _str(j['location_name']),
        distanceM: _intOrNull(j['distance_m']),
        review: _str(j['review']).isEmpty ? 'NONE' : _str(j['review']),
        reviewComment: _str(j['review_comment']),
      );
}

class RoutePoint {
  const RoutePoint({required this.t, required this.lat, required this.lng, this.accuracyM, this.battery});

  final String t;
  final double lat;
  final double lng;
  final int? accuracyM;
  final int? battery;
}

class RoutePunch {
  const RoutePunch({
    required this.punchType,
    required this.timestamp,
    required this.locationName,
    required this.lat,
    required this.lng,
    required this.flags,
  });

  final String punchType;
  final String timestamp;
  final String locationName;
  final double? lat;
  final double? lng;
  final List<String> flags;
}

/// GET tracking/my-route/: the employee's own route for a day.
class MyRoute {
  const MyRoute({required this.date, required this.points, required this.punches});

  final String date;
  final List<RoutePoint> points;
  final List<RoutePunch> punches;

  factory MyRoute.fromJson(Map<String, dynamic> j) => MyRoute(
        date: _str(j['date']),
        points: [
          // Rough readings (weak GPS, saved before the server filtered them) would draw jumps of kilometres.
          for (final p in _list(j['points']))
            if (p['rough'] != true)
              RoutePoint(
                t: _str(p['t']),
                lat: _double(p['lat']),
                lng: _double(p['lng']),
                accuracyM: _intOrNull(p['accuracy_m']),
                battery: _intOrNull(p['battery']),
              ),
        ],
        punches: [
          for (final p in _list(j['punches']))
            RoutePunch(
              punchType: _str(p['punch_type']),
              timestamp: _str(p['timestamp']),
              locationName: _str(p['location_name']),
              lat: _doubleOrNull(p['lat']),
              lng: _doubleOrNull(p['lng']),
              flags: [for (final f in (p['flags'] as List? ?? const [])) '$f'],
            ),
        ],
      );
}

class PointsAnswer {
  const PointsAnswer({required this.accepted, required this.trackingActive, required this.intervalMin});

  final int accepted;

  /// False = stop tracking now.
  final bool trackingActive;
  final int? intervalMin;
}

// ── Calls ───────────────────────────────────────────────────────────────────

class MobileService {
  Future<Options> _options() async => Options(headers: await DeviceIdentity.headers());

  Future<MobileConfig> config() async {
    final res = await api.get('/core/mobile/config/', options: await _options());
    return MobileConfig.fromJson(_map(res.data));
  }

  Future<PunchAnswer> punch(PunchRequest p) async {
    final res = await api.post('/core/mobile/punch/', data: p.toBody(), options: await _options());
    return PunchAnswer.fromJson(_map(res.data));
  }

  /// Accept the live-location notice. A 400 means the text changed: reload config.
  Future<void> acceptNotice(int version) async {
    await api.post('/core/mobile/tracking/notice/', data: {'notice_version': version}, options: await _options());
  }

  /// Up to 100 points per call.
  Future<PointsAnswer> sendPoints(List<Map<String, dynamic>> points) async {
    final res = await api.post('/core/mobile/tracking/points/', data: {'points': points}, options: await _options());
    final j = _map(res.data);
    return PointsAnswer(
      accepted: _int(j['accepted']),
      trackingActive: _bool(j['tracking_active']),
      intervalMin: _intOrNull(j['interval_min']),
    );
  }

  /// Own mobile punches (default the last 7 days, at most 62).
  Future<List<MyMobilePunch>> myPunches({required String from, required String to}) async {
    final res = await api.get(
      '/core/mobile/punches/',
      queryParameters: {'from': from, 'to': to},
      options: await _options(),
    );
    return [for (final p in _list(_map(res.data)['results'])) MyMobilePunch.fromJson(p)];
  }

  /// Own route for a day; 403 when the company hides routes.
  Future<MyRoute> myRoute(String date) async {
    final res = await api.get(
      '/core/mobile/tracking/my-route/',
      queryParameters: {'date': date},
      options: await _options(),
    );
    return MyRoute.fromJson(_map(res.data));
  }
}

final mobileService = MobileService();

/// True when the request never reached the server (no internet, timeout).
bool isNetworkError(Object err) => err is DioException && err.response == null;

/// HTTP status of a failed call, or null.
int? statusOf(Object err) => err is DioException ? err.response?.statusCode : null;