// HR / admin side of mobile punch (web services/mobileService.ts, backend
// core/mobile_views.py "/core/mobile/admin/..."). Company settings, work
// locations, each employee's mobile punch setup, the review list of mobile
// punches, and live tracking.

import 'package:hrm_app/api/api_client.dart';

int _int(dynamic v, [int fallback = 0]) => v is num ? v.round() : int.tryParse('$v') ?? fallback;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
double _double(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
double? _doubleOrNull(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
String _str(dynamic v) => v == null ? '' : '$v';
bool _bool(dynamic v) => v == true;
Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];
List<String> _strings(dynamic v) => [for (final e in (v is List ? v : const [])) '$e'];

// ── Models ──────────────────────────────────────────────────────────────────

/// A work location as HR sees it.
class AdminLocation {
  const AdminLocation({
    required this.id,
    required this.name,
    required this.address,
    required this.branchId,
    required this.branchName,
    required this.latitude,
    required this.longitude,
    required this.radiusM,
    required this.locationRadiusM,
    required this.radiusOverrideM,
    required this.isActive,
    required this.personal,
    required this.employeeCount,
  });

  final int id;
  final String name;
  final String address;
  final int? branchId;
  final String branchName;
  final double latitude;
  final double longitude;

  /// Effective radius (the employee's own when listed for an employee).
  final int radiusM;

  /// The location's own radius.
  final int locationRadiusM;
  final int? radiusOverrideM;
  final bool isActive;

  /// Pinned just for one employee.
  final bool personal;
  final int employeeCount;

  factory AdminLocation.fromJson(Map<String, dynamic> j) => AdminLocation(
        id: _int(j['id']),
        name: _str(j['name']),
        address: _str(j['address']),
        branchId: _intOrNull(j['branch_id']),
        branchName: _str(j['branch_name']),
        latitude: _double(j['latitude']),
        longitude: _double(j['longitude']),
        radiusM: _int(j['radius_m'], 100),
        locationRadiusM: _int(j['location_radius_m'] ?? j['radius_m'], 100),
        radiusOverrideM: _intOrNull(j['radius_override_m']),
        isActive: j['is_active'] != false,
        personal: _bool(j['personal']),
        employeeCount: _int(j['employee_count']),
      );
}

/// A phone an employee has punched from.
class MobileDeviceInfo {
  const MobileDeviceInfo({
    required this.id,
    required this.platform,
    required this.model,
    required this.appVersion,
    required this.isPrimary,
    required this.shared,
    required this.firstSeenAt,
    required this.lastSeenAt,
    this.tag = '',
  });

  final int id;

  /// Short code that tells phones apart (e.g. "4F2A"), shown as #tag.
  final String tag;
  final String platform;
  final String model;
  final String appVersion;

  /// The registered phone.
  final bool isPrimary;

  /// Also used by another employee.
  final bool shared;
  final String firstSeenAt; // ISO, UTC
  final String lastSeenAt;

  factory MobileDeviceInfo.fromJson(Map<String, dynamic> j) => MobileDeviceInfo(
        id: _int(j['id']),
        platform: _str(j['platform']),
        model: _str(j['model']),
        appVersion: _str(j['app_version']),
        isPrimary: _bool(j['is_primary']),
        shared: _bool(j['shared']),
        firstSeenAt: _str(j['first_seen_at']),
        lastSeenAt: _str(j['last_seen_at']),
        tag: _str(j['tag']),
      );
}

/// One mobile punch in the employee's recent list.
class RecentMobilePunch {
  const RecentMobilePunch({
    required this.id,
    required this.punchType,
    required this.timestamp,
    required this.result,
    required this.blockLabel,
    required this.flags,
    required this.flagLabels,
    required this.locationName,
  });

  final int id;
  final String punchType;
  final String timestamp; // company wall clock
  final String result;
  final String blockLabel;
  final List<String> flags;
  final List<String> flagLabels;
  final String locationName;

  factory RecentMobilePunch.fromJson(Map<String, dynamic> j) => RecentMobilePunch(
        id: _int(j['id']),
        punchType: _str(j['punch_type']),
        timestamp: _str(j['timestamp']),
        result: _str(j['result']),
        blockLabel: _str(j['block_label']),
        flags: _strings(j['flags']),
        flagLabels: _strings(j['flag_labels']),
        locationName: _str(j['location_name']),
      );
}

/// Employee profile › Mobile Punch.
class EmployeeMobile {
  const EmployeeMobile({
    required this.employeeId,
    required this.enabled,
    required this.mode,
    required this.liveTracking,
    required this.earliestBeforeShiftMin,
    required this.noticeAccepted,
    required this.noticeAcceptedAt,
    required this.portalEnabled,
    required this.locations,
    required this.devices,
    required this.recentPunches,
    required this.companyEnabled,
    required this.companyDefaultRadiusM,
    required this.companyEarliestBeforeShiftMin,
    this.inLocation,
    this.outLocation,
  });

  final int employeeId;
  final bool enabled;

  /// ZONE or ANYWHERE.
  final String mode;

  /// Anywhere mode: where the day's first clock-in must be (null = anywhere).
  final AdminLocation? inLocation;

  /// Anywhere mode: where clock-outs must be (null = anywhere).
  final AdminLocation? outLocation;
  final bool liveTracking;
  final int? earliestBeforeShiftMin;
  final bool noticeAccepted;
  final String? noticeAcceptedAt;
  final bool portalEnabled;
  final List<AdminLocation> locations;
  final List<MobileDeviceInfo> devices;
  final List<RecentMobilePunch> recentPunches;
  final bool companyEnabled;
  final int companyDefaultRadiusM;
  final int? companyEarliestBeforeShiftMin;

  EmployeeMobile withDevices(List<MobileDeviceInfo> d) => EmployeeMobile(
        employeeId: employeeId,
        enabled: enabled,
        mode: mode,
        liveTracking: liveTracking,
        earliestBeforeShiftMin: earliestBeforeShiftMin,
        noticeAccepted: noticeAccepted,
        noticeAcceptedAt: noticeAcceptedAt,
        portalEnabled: portalEnabled,
        locations: locations,
        devices: d,
        recentPunches: recentPunches,
        companyEnabled: companyEnabled,
        companyDefaultRadiusM: companyDefaultRadiusM,
        companyEarliestBeforeShiftMin: companyEarliestBeforeShiftMin,
        inLocation: inLocation,
        outLocation: outLocation,
      );

  factory EmployeeMobile.fromJson(Map<String, dynamic> j) {
    final c = _map(j['company']);
    return EmployeeMobile(
      employeeId: _int(j['employee_id']),
      enabled: _bool(j['enabled']),
      mode: _str(j['mode']).isEmpty ? 'ZONE' : _str(j['mode']),
      liveTracking: _bool(j['live_tracking']),
      earliestBeforeShiftMin: _intOrNull(j['earliest_before_shift_min']),
      noticeAccepted: _bool(j['notice_accepted']),
      noticeAcceptedAt: j['notice_accepted_at'] == null ? null : _str(j['notice_accepted_at']),
      portalEnabled: _bool(j['portal_enabled']),
      locations: [for (final l in _list(j['locations'])) AdminLocation.fromJson(l)],
      devices: [for (final d in _list(j['devices'])) MobileDeviceInfo.fromJson(d)],
      recentPunches: [for (final p in _list(j['recent_punches'])) RecentMobilePunch.fromJson(p)],
      companyEnabled: _bool(c['enabled']),
      companyDefaultRadiusM: _int(c['default_radius_m'], 100),
      companyEarliestBeforeShiftMin: _intOrNull(c['earliest_before_shift_min']),
      inLocation: j['in_location'] is Map ? AdminLocation.fromJson(_map(j['in_location'])) : null,
      outLocation: j['out_location'] is Map ? AdminLocation.fromJson(_map(j['out_location'])) : null,
    );
  }
}

/// Where a mobile punch was made (attendance logs' "mobile" field).
class MobileLogInfo {
  const MobileLogInfo({
    required this.locationName,
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.flags,
    required this.review,
  });

  final String locationName;
  final double? latitude;
  final double? longitude;
  final int? accuracyM;
  final List<String> flags;

  /// NONE, ACCEPTED or REJECTED.
  final String review;

  bool get hasPoint => latitude != null && longitude != null;
  bool get flagged => flags.isNotEmpty && review == 'NONE';

  static MobileLogInfo? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return MobileLogInfo(
      locationName: _str(j['location_name']),
      latitude: _doubleOrNull(j['latitude']),
      longitude: _doubleOrNull(j['longitude']),
      accuracyM: _intOrNull(j['accuracy_m']),
      flags: _strings(j['flags']),
      review: _str(j['review']).isEmpty ? 'NONE' : _str(j['review']),
    );
  }
}

/// A mobile punch in the HR review list.
class AdminMobilePunch {
  const AdminMobilePunch({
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
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.isMock,
    required this.review,
    required this.reviewComment,
    required this.reviewedBy,
    required this.phone,
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.canReview,
  });

  final int id;
  final String punchType;
  final String timestamp; // company wall clock
  final String result; // ACCEPTED or BLOCKED
  final String message;
  final String blockLabel;
  final List<String> flags;
  final List<String> flagLabels;
  final String locationName;
  final int? distanceM;
  final double? latitude;
  final double? longitude;
  final int? accuracyM;
  final bool isMock;
  final String review; // NONE, ACCEPTED, REJECTED
  final String reviewComment;
  final String? reviewedBy;
  final String? phone;
  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final bool canReview;

  bool get hasPoint => latitude != null && longitude != null;

  factory AdminMobilePunch.fromJson(Map<String, dynamic> j) => AdminMobilePunch(
        id: _int(j['id']),
        punchType: _str(j['punch_type']),
        timestamp: _str(j['timestamp']),
        result: _str(j['result']),
        message: _str(j['message']),
        blockLabel: _str(j['block_label']),
        flags: _strings(j['flags']),
        flagLabels: _strings(j['flag_labels']),
        locationName: _str(j['location_name']),
        distanceM: _intOrNull(j['distance_m']),
        latitude: _doubleOrNull(j['latitude']),
        longitude: _doubleOrNull(j['longitude']),
        accuracyM: _intOrNull(j['accuracy_m']),
        isMock: _bool(j['is_mock']),
        review: _str(j['review']).isEmpty ? 'NONE' : _str(j['review']),
        reviewComment: _str(j['review_comment']),
        reviewedBy: j['reviewed_by'] == null ? null : _str(j['reviewed_by']),
        phone: j['phone'] == null ? null : _str(j['phone']),
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        branchName: _str(j['branch_name']),
        canReview: _bool(j['can_review']),
      );
}

class MobilePunchList {
  const MobilePunchList({required this.results, required this.count, required this.flaggedCount});

  final List<AdminMobilePunch> results;
  final int count;

  /// Flagged punches still waiting for HR (whatever tab is open).
  final int flaggedCount;
}

/// Latest position of a tracked employee.
class LivePoint {
  const LivePoint({
    required this.lat,
    required this.lng,
    required this.t,
    required this.accuracyM,
    required this.battery,
    required this.minutesAgo,
    this.source = 'LIVE',
  });

  final double lat;
  final double lng;
  final String t;
  final int? accuracyM;
  final int? battery;
  final int minutesAgo;

  /// LIVE (a live-location update) or PUNCH (the clock-in position, no live update yet).
  final String source;

  bool get fromPunch => source == 'PUNCH';
}

class LiveEmployee {
  const LiveEmployee({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.clockedIn,
    required this.lastPoint,
    this.mode = 'ZONE',
  });

  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final bool clockedIn;
  final LivePoint? lastPoint;

  /// ZONE or ANYWHERE (field staff).
  final String mode;

  factory LiveEmployee.fromJson(Map<String, dynamic> j) {
    final p = j['last_point'] is Map ? _map(j['last_point']) : null;
    return LiveEmployee(
      employeeId: _int(j['employee_id']),
      employeeCode: _str(j['employee_code']),
      employeeName: _str(j['employee_name']),
      branchName: _str(j['branch_name']),
      clockedIn: _bool(j['clocked_in']),
      mode: _str(j['mode']).isEmpty ? 'ZONE' : _str(j['mode']),
      lastPoint: p == null
          ? null
          : LivePoint(
              lat: _double(p['lat']),
              lng: _double(p['lng']),
              t: _str(p['t']),
              accuracyM: _intOrNull(p['accuracy_m']),
              battery: _intOrNull(p['battery']),
              minutesAgo: _int(p['minutes_ago']),
              source: _str(p['source']).isEmpty ? 'LIVE' : _str(p['source']),
            ),
    );
  }
}

class RouteStop {
  const RouteStop({required this.punchType, required this.timestamp, required this.locationName, this.lat, this.lng});

  final String punchType;
  final String timestamp;
  final String locationName;
  final double? lat;
  final double? lng;
}

/// One employee's route for a day (HR / team lead view).
class EmployeeRoute {
  const EmployeeRoute({
    required this.date,
    required this.points,
    required this.punches,
    required this.locations,
    this.roles = const {},
    this.mode = 'ZONE',
  });

  final String date;

  /// (lat, lng, time, accuracy, rough) in time order. Rough readings (weak GPS) are not drawn.
  final List<({double lat, double lng, String t, int? accuracyM, bool rough})> points;
  final List<RouteStop> punches;
  final List<AdminLocation> locations;

  /// Location id → "Clock-in place" / "Clock-out place" (Anywhere mode).
  final Map<int, String> roles;

  /// ZONE or ANYWHERE.
  final String mode;

  /// The points drawn on the map.
  List<({double lat, double lng, String t, int? accuracyM, bool rough})> get drawn => [
        for (final p in points)
          if (!p.rough) p,
      ];

  factory EmployeeRoute.fromJson(Map<String, dynamic> j) => EmployeeRoute(
        date: _str(j['date']),
        points: [
          for (final p in _list(j['points']))
            (
              lat: _double(p['lat']),
              lng: _double(p['lng']),
              t: _str(p['t']),
              accuracyM: _intOrNull(p['accuracy_m']),
              rough: p['rough'] == true,
            ),
        ],
        punches: [
          for (final p in _list(j['punches']))
            RouteStop(
              punchType: _str(p['punch_type']),
              timestamp: _str(p['timestamp']),
              locationName: _str(p['location_name']),
              lat: _doubleOrNull(p['lat']),
              lng: _doubleOrNull(p['lng']),
            ),
        ],
        locations: [for (final l in _list(j['locations'])) AdminLocation.fromJson(l)],
        roles: {
          for (final l in _list(j['locations']))
            if (_str(l['role']).isNotEmpty) _int(l['id']): _str(l['role']),
        },
        mode: _str(j['mode']).isEmpty ? 'ZONE' : _str(j['mode']),
      );
}

// ── Calls ───────────────────────────────────────────────────────────────────

/// One employee on the Mobile Punch Setup page.
class MobileSetupRow {
  const MobileSetupRow({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.departmentName,
    required this.portalEnabled,
    required this.enabled,
    required this.mode,
    required this.liveTracking,
    required this.locations,
    required this.phone,
  });

  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final String departmentName;

  /// Has an app / portal login.
  final bool portalEnabled;
  final bool enabled;

  /// ZONE or ANYWHERE.
  final String mode;
  final bool liveTracking;

  /// (id, name) of each work location.
  final List<(int, String)> locations;

  /// "Model · #tag" of the phone in use, or empty.
  final String phone;

  factory MobileSetupRow.fromJson(Map<String, dynamic> j) => MobileSetupRow(
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        branchName: _str(j['branch_name']),
        departmentName: _str(j['department_name']),
        portalEnabled: _bool(j['portal_enabled']),
        enabled: _bool(j['enabled']),
        mode: _str(j['mode']).isEmpty ? 'ZONE' : _str(j['mode']),
        liveTracking: _bool(j['live_tracking']),
        locations: [for (final l in _list(j['locations'])) (_int(l['id']), _str(l['name']))],
        phone: _str(j['phone']),
      );
}

/// A page of the Mobile Punch Setup list, with every matching id and the counts.
class MobileSetupList {
  const MobileSetupList({
    required this.count,
    required this.results,
    required this.ids,
    required this.total,
    required this.on,
    required this.live,
    required this.noLogin,
  });

  final int count;
  final List<MobileSetupRow> results;

  /// Ids of every employee matching the filters (all pages).
  final List<int> ids;
  final int total;
  final int on;
  final int live;
  final int noLogin;

  factory MobileSetupList.fromJson(Map<String, dynamic> j) {
    final counts = _map(j['counts']);
    final results = [for (final r in _list(j['results'])) MobileSetupRow.fromJson(r)];
    return MobileSetupList(
      count: _int(j['count'], results.length),
      results: results,
      ids: [for (final v in (j['ids'] is List ? j['ids'] as List : const [])) _int(v)],
      total: _int(counts['total']),
      on: _int(counts['on']),
      live: _int(counts['live']),
      noLogin: _int(counts['no_login']),
    );
  }
}

class MobileAdminService {
  /// Company settings as a plain map, so fields this app doesn't know survive a save.
  Future<Map<String, dynamic>> getSettings() async =>
      _map((await api.get('/core/mobile/admin/settings/')).data);

  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> body) async =>
      _map((await api.put('/core/mobile/admin/settings/', data: body)).data);

  Future<List<AdminLocation>> listLocations({int? branchId, bool includeInactive = false}) async {
    final res = await api.get('/core/mobile/admin/locations/', queryParameters: {
      if (branchId != null) 'branch_id': branchId,
      if (includeInactive) 'include_inactive': 1,
    });
    return [for (final l in _list(_map(res.data)['results'])) AdminLocation.fromJson(l)];
  }

  /// [body]: name, address, latitude, longitude, radius_m, branch_id, is_active.
  Future<AdminLocation> createLocation(Map<String, dynamic> body) async =>
      AdminLocation.fromJson(_map((await api.post('/core/mobile/admin/locations/', data: body)).data));

  Future<AdminLocation> updateLocation(int id, Map<String, dynamic> body) async =>
      AdminLocation.fromJson(_map((await api.patch('/core/mobile/admin/locations/$id/', data: body)).data));

  Future<void> deleteLocation(int id) async {
    await api.delete('/core/mobile/admin/locations/$id/');
  }

  Future<EmployeeMobile> getEmployee(int employeeId) async =>
      EmployeeMobile.fromJson(_map((await api.get('/core/mobile/admin/employees/$employeeId/')).data));

  /// [body]: enabled, mode, live_tracking, earliest_before_shift_min,
  /// locations: [{location_id, radius_override_m}].
  Future<EmployeeMobile> saveEmployee(int employeeId, Map<String, dynamic> body) async =>
      EmployeeMobile.fromJson(_map((await api.put('/core/mobile/admin/employees/$employeeId/', data: body)).data));

  /// A location just for this employee (at most 10).
  Future<EmployeeMobile> addPersonalLocation(int employeeId, Map<String, dynamic> body) async => EmployeeMobile.fromJson(
      _map((await api.post('/core/mobile/admin/employees/$employeeId/locations/', data: body)).data));

  /// Forget the registered phone; the next punch registers the new one.
  Future<EmployeeMobile> resetPhone(int employeeId) async =>
      EmployeeMobile.fromJson(_map((await api.post('/core/mobile/admin/employees/$employeeId/reset-phone/')).data));

  /// [scope]: "all" (HR) or "team" (team lead, read only).
  /// [filter]: "flagged", "blocked" or "all". Range of up to 62 days.
  Future<MobilePunchList> listPunches({
    required String scope,
    required String filter,
    required String from,
    required String to,
    String q = '',
    int? employeeId,
    int page = 1,
    int pageSize = 20,
  }) async {
    final res = await api.get('/core/mobile/admin/punches/', queryParameters: {
      'scope': scope,
      'filter': filter,
      'from': from,
      'to': to,
      if (q.isNotEmpty) 'q': q,
      if (employeeId != null) 'employee_id': employeeId,
      'page': page,
      'page_size': pageSize,
    });
    final j = _map(res.data);
    return MobilePunchList(
      results: [for (final p in _list(j['results'])) AdminMobilePunch.fromJson(p)],
      count: _int(j['count']),
      flaggedCount: _int(j['flagged_count']),
    );
  }

  /// [action]: "accept", "reject" or "trust_phone".
  Future<void> review(int punchId, String action, {String comment = ''}) async {
    await api.post('/core/mobile/admin/punches/$punchId/review/', data: {'action': action, 'comment': comment});
  }

  /// Employees with live location on (HR: their branches; team lead: their team).
  Future<List<LiveEmployee>> live() async {
    final res = await api.get('/core/mobile/admin/tracking/live/');
    return [for (final e in _list(_map(res.data)['results'])) LiveEmployee.fromJson(e)];
  }

  /// One employee's route for a day (audited on the server).
  Future<EmployeeRoute> route(int employeeId, String date) async {
    final res = await api.get('/core/mobile/admin/tracking/route/', queryParameters: {'employee_id': employeeId, 'date': date});
    return EmployeeRoute.fromJson(_map(res.data));
  }

  /// Bulk Edit › Mobile: apply to many employees. Leave a value null to keep it
  /// as is. [addLocationIds] are added (or replace theirs when [replaceLocations]).
  /// Returns how many employees were updated.
  Future<int> bulk({
    required List<int> employeeIds,
    bool? enabled,
    String? mode,
    bool? liveTracking,
    List<int> addLocationIds = const [],
    bool replaceLocations = false,
  }) async {
    final res = await api.post('/core/mobile/admin/bulk/', data: {
      'employee_ids': employeeIds,
      if (enabled != null) 'enabled': enabled,
      if (mode != null) 'mode': mode,
      if (liveTracking != null) 'live_tracking': liveTracking,
      if (addLocationIds.isNotEmpty || replaceLocations) ...{
        'add_location_ids': addLocationIds,
        'replace_locations': replaceLocations,
      },
    });
    return _int(_map(res.data)['updated']);
  }

  /// One change for many employees, sent in batches of 500 (the most the server takes).
  Future<int> bulkAll(
    List<int> employeeIds, {
    bool? enabled,
    String? mode,
    bool? liveTracking,
    List<int> addLocationIds = const [],
    bool replaceLocations = false,
  }) async {
    var updated = 0;
    for (var i = 0; i < employeeIds.length; i += 500) {
      final end = i + 500 < employeeIds.length ? i + 500 : employeeIds.length;
      updated += await bulk(
        employeeIds: employeeIds.sublist(i, end),
        enabled: enabled,
        mode: mode,
        liveTracking: liveTracking,
        addLocationIds: addLocationIds,
        replaceLocations: replaceLocations,
      );
    }
    return updated;
  }

  /// Employees with their mobile punch setup (Mobile Punch Setup page).
  /// [status]: '', on, off, live or no_login.
  Future<MobileSetupList> listEmployees({
    String q = '',
    String status = '',
    int? branchId,
    int? departmentId,
    int? locationId,
    int page = 1,
    int pageSize = 50,
  }) async {
    final res = await api.get('/core/mobile/admin/employees/', queryParameters: {
      if (q.isNotEmpty) 'q': q,
      if (status.isNotEmpty) 'status': status,
      if (branchId != null) 'branch_id': branchId,
      if (departmentId != null) 'department_id': departmentId,
      if (locationId != null) 'location_id': locationId,
      'page': page,
      'page_size': pageSize,
    });
    return MobileSetupList.fromJson(_map(res.data));
  }
}

final mobileAdminService = MobileAdminService();