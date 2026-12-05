// Port of services/shiftService.ts

import 'package:hrm_app/api/api_client.dart';

int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
String _str(dynamic v) => v == null ? '' : '$v';
String? _strOrNull(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';

const shiftDays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// One day of a shift template.
class ShiftDay {
  const ShiftDay({required this.working, this.start, this.end});

  final bool working;
  final String? start; // "HH:MM:SS"
  final String? end;
}

class ShiftTemplate {
  const ShiftTemplate({
    required this.id,
    required this.name,
    required this.isActive,
    required this.days,
    this.isFlexible = false,
    this.flexRequiredMinutes,
    this.raw = const {},
  });

  final int id;
  final String name;
  final bool isActive;

  /// Flexible timetable: each day's start / end is the window, and
  /// [flexRequiredMinutes] is the day's work target. No late marks.
  final bool isFlexible;
  final int? flexRequiredMinutes;

  /// Keyed by "mon" ... "sun".
  final Map<String, ShiftDay> days;
  final Map<String, dynamic> raw;

  factory ShiftTemplate.fromJson(Map<String, dynamic> j) => ShiftTemplate(
        id: _int(j['id']),
        name: _str(j['name']),
        isActive: j['is_active'] != false,
        isFlexible: j['is_flexible'] == true,
        flexRequiredMinutes: j['flex_required_minutes'] == null ? null : _int(j['flex_required_minutes']),
        days: {
          for (final d in shiftDays)
            d: ShiftDay(
              working: j['${d}_working'] == true,
              start: _strOrNull(j['${d}_start']),
              end: _strOrNull(j['${d}_end']),
            ),
        },
        raw: j,
      );
}

/// "8h" / "7.5h" for a flexible template's required time.
String flexHours(int? minutes) {
  final h = ((minutes ?? 0) / 60 * 100).round() / 100;
  return '${h == h.roundToDouble() ? h.toInt() : h}h';
}

class EmployeeShift {
  const EmployeeShift({
    required this.id,
    required this.employee,
    required this.employeeName,
    required this.shift,
    required this.shiftName,
    required this.effectiveFrom,
    required this.effectiveTo,
    required this.createdAt,
  });

  final int id;
  final int employee;
  final String employeeName;
  final int shift; // template id
  final String shiftName;
  final String effectiveFrom; // YYYY-MM-DD
  final String? effectiveTo;
  final String createdAt;

  factory EmployeeShift.fromJson(Map<String, dynamic> j) => EmployeeShift(
        id: _int(j['id']),
        employee: _int(j['employee']),
        employeeName: _str(j['employee_name']),
        shift: _int(j['shift']),
        shiftName: _str(j['shift_name']),
        effectiveFrom: _str(j['effective_from']),
        effectiveTo: _strOrNull(j['effective_to']),
        createdAt: _str(j['created_at']),
      );
}

List<Map<String, dynamic>> _rows(dynamic data) {
  final list = data is Map ? data['results'] : data;
  return list is List ? [for (final e in list) if (e is Map) Map<String, dynamic>.from(e)] : const [];
}

class ShiftService {
  // ── Shift templates ───────────────────────────────────────────────────────

  Future<List<ShiftTemplate>> getTemplates({int? branchId}) async {
    final res = await api.get('/core/attendance/shifts/', queryParameters: {
      't': DateTime.now().millisecondsSinceEpoch,
      if (branchId != null) 'branch_id': branchId,
    });
    return [for (final r in _rows(res.data)) ShiftTemplate.fromJson(r)];
  }

  Future<ShiftTemplate> createTemplate(Map<String, dynamic> data, {int? branchId}) async {
    final res = await api.post('/core/attendance/shifts/', data: {...data, 'branch_id': branchId});
    return ShiftTemplate.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<ShiftTemplate> updateTemplate(int id, Map<String, dynamic> data) async {
    final res = await api.put('/core/attendance/shifts/$id/', data: data);
    return ShiftTemplate.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteTemplate(int id) async {
    await api.delete('/core/attendance/shifts/$id/');
  }

  // ── Employee shift assignments ────────────────────────────────────────────

  Future<List<EmployeeShift>> getEmployeeShifts(int employeeId) async {
    final res = await api.get('/core/employees/admin/$employeeId/shifts/', queryParameters: {
      't': DateTime.now().millisecondsSinceEpoch,
    });
    return [for (final r in _rows(res.data)) EmployeeShift.fromJson(r)];
  }

  Future<void> assignShift(int employeeId, {required int shift, required String effectiveFrom, String? effectiveTo}) async {
    await api.post('/core/employees/admin/$employeeId/shifts/', data: {
      'shift': shift,
      'effective_from': effectiveFrom,
      'effective_to': effectiveTo,
    });
  }

  Future<void> updateShift(
    int employeeId,
    int assignmentId, {
    required int shift,
    required String effectiveFrom,
    String? effectiveTo,
  }) async {
    await api.put('/core/employees/admin/$employeeId/shifts/$assignmentId/', data: {
      'shift': shift,
      'effective_from': effectiveFrom,
      'effective_to': effectiveTo,
    });
  }

  Future<void> removeShift(int employeeId, int assignmentId) async {
    await api.delete('/core/employees/admin/$employeeId/shifts/$assignmentId/');
  }

  // ── Bulk Shift Assign ─────────────────────────────────────────────────────

  /// Employees with their shift today. [shift] is a template name, or "none".
  Future<BulkShiftList> bulkAssignList({
    String q = '',
    int? branchId,
    int? departmentId,
    String shift = '',
    int page = 1,
    int pageSize = 50,
  }) async {
    final res = await api.get('/core/attendance/shifts/bulk-assign/', queryParameters: {
      if (q.isNotEmpty) 'q': q,
      if (branchId != null) 'branch_id': branchId,
      if (departmentId != null) 'department_id': departmentId,
      if (shift.isNotEmpty) 'shift': shift,
      'page': page,
      'page_size': pageSize,
    });
    return BulkShiftList.fromJson(res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const {});
  }

  /// One template for many employees from a date, in batches of 500. Returns how many.
  Future<int> bulkAssign(List<int> employeeIds, {required int shiftId, required String effectiveFrom, String? effectiveTo}) async {
    var updated = 0;
    for (var i = 0; i < employeeIds.length; i += 500) {
      final end = i + 500 < employeeIds.length ? i + 500 : employeeIds.length;
      final res = await api.post('/core/attendance/shifts/bulk-assign/', data: {
        'employee_ids': employeeIds.sublist(i, end),
        'shift_id': shiftId,
        'effective_from': effectiveFrom,
        'effective_to': effectiveTo,
      });
      updated += _int(res.data is Map ? (res.data as Map)['updated'] : 0);
    }
    return updated;
  }
}

/// One employee on the Bulk Shift Assign page.
class BulkShiftRow {
  const BulkShiftRow({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.departmentName,
    required this.shiftName,
    required this.effectiveFrom,
    required this.effectiveTo,
  });

  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final String departmentName;

  /// Empty when the branch schedule applies.
  final String shiftName;
  final String effectiveFrom;
  final String effectiveTo;

  factory BulkShiftRow.fromJson(Map<String, dynamic> j) => BulkShiftRow(
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        branchName: _str(j['branch_name']),
        departmentName: _str(j['department_name']),
        shiftName: _str(j['shift_name']),
        effectiveFrom: _str(j['effective_from']),
        effectiveTo: _str(j['effective_to']),
      );
}

class BulkShiftList {
  const BulkShiftList({required this.count, required this.results, required this.ids});

  final int count;
  final List<BulkShiftRow> results;

  /// Every matching employee id (all pages), for "select all".
  final List<int> ids;

  factory BulkShiftList.fromJson(Map<String, dynamic> j) => BulkShiftList(
        count: _int(j['count']),
        results: [for (final r in _rows(j['results'])) BulkShiftRow.fromJson(r)],
        ids: [for (final v in (j['ids'] is List ? j['ids'] as List : const [])) _int(v)],
      );
}

final shiftService = ShiftService();