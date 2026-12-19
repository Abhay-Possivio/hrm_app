// Port of services/leaveService.ts

import 'package:hrm_app/api/api_client.dart';

int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
String _str(dynamic v) => v == null ? '' : '$v';
String? _strOrNull(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';
bool _bool(dynamic v) => v == true || v == 1 || v == 'true';

/// The endpoints return either a plain list or a paginated {"results": [...]}.
List<Map<String, dynamic>> _rows(dynamic data) {
  final list = data is Map ? data['results'] : data;
  return list is List ? [for (final e in list) if (e is Map) Map<String, dynamic>.from(e)] : const [];
}

class LeaveType {
  const LeaveType({required this.id, required this.name, required this.description, required this.isActive, this.code});

  final int id;
  final String name;
  final String description;
  final bool isActive;
  final String? code;

  factory LeaveType.fromJson(Map<String, dynamic> j) => LeaveType(
        id: _int(j['id']),
        name: _str(j['name']),
        description: _str(j['description']),
        isActive: j['is_active'] == null || _bool(j['is_active']),
        code: _strOrNull(j['code']),
      );
}

class LeaveRequest {
  const LeaveRequest({
    required this.id,
    required this.employee,
    required this.employeeName,
    this.employeeCode,
    required this.leaveType,
    required this.leaveTypeName,
    this.leaveTypeDisplay,
    required this.startDate,
    required this.endDate,
    this.daysRequested,
    required this.reason,
    required this.status,
    required this.statusDisplay,
    required this.hrComment,
    this.processedBy,
    this.processedAt,
    required this.createdAt,
    this.hasTeamLead = false,
    this.teamLeadName,
    this.tlStatus,
    this.tlComment,
    this.recordedByHr = false,
    this.processedByName,
  });

  final int id;
  final int employee;
  final String employeeName;
  final String? employeeCode;
  final int leaveType;
  final String leaveTypeName;
  final String? leaveTypeDisplay;
  final String startDate; // YYYY-MM-DD
  final String endDate;
  final int? daysRequested;
  final String reason;

  /// PENDING | TL_APPROVED | APPROVED | DECLINED | CANCELLED
  final String status;
  final String statusDisplay;
  final String hrComment;
  final int? processedBy;
  final String? processedAt;
  final String createdAt;
  final bool hasTeamLead;
  final String? teamLeadName;

  /// PENDING | APPROVED | DECLINED
  final String? tlStatus;
  final String? tlComment;

  /// Entered by HR on the employee's behalf.
  final bool recordedByHr;
  final String? processedByName;

  factory LeaveRequest.fromJson(Map<String, dynamic> j) => LeaveRequest(
        id: _int(j['id']),
        employee: _int(j['employee']),
        employeeName: _str(j['employee_name']),
        employeeCode: _strOrNull(j['employee_code']),
        leaveType: _int(j['leave_type']),
        leaveTypeName: _str(j['leave_type_name']),
        leaveTypeDisplay: _strOrNull(j['leave_type_display']),
        startDate: _str(j['start_date']),
        endDate: _str(j['end_date']),
        daysRequested: _intOrNull(j['days_requested']),
        reason: _str(j['reason']),
        status: _str(j['status']),
        statusDisplay: _str(j['status_display']),
        hrComment: _str(j['hr_comment']),
        processedBy: _intOrNull(j['processed_by']),
        processedAt: _strOrNull(j['processed_at']),
        createdAt: _str(j['created_at']),
        hasTeamLead: _bool(j['has_team_lead']),
        teamLeadName: _strOrNull(j['team_lead_name']),
        tlStatus: _strOrNull(j['tl_status']),
        tlComment: _strOrNull(j['tl_comment']),
        recordedByHr: _bool(j['recorded_by_hr']),
        processedByName: _strOrNull(j['processed_by_name']),
      );
}

double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// Days left of one leave type (`balance` is null when the type has no limit).
class LeaveTypeBalance {
  const LeaveTypeBalance({required this.id, required this.name, required this.isAnnual, this.balance});

  final int id;
  final String name;
  final bool isAnnual;
  final LeaveTypeBalanceDays? balance;

  factory LeaveTypeBalance.fromJson(Map<String, dynamic> j) {
    final b = j['balance'];
    return LeaveTypeBalance(
      id: _int(j['id']),
      name: _str(j['name']),
      isAnnual: _bool(j['is_annual']),
      balance: b is Map ? LeaveTypeBalanceDays.fromJson(Map<String, dynamic>.from(b)) : null,
    );
  }
}

class LeaveTypeBalanceDays {
  const LeaveTypeBalanceDays({
    required this.rule,
    required this.year,
    required this.entitled,
    required this.used,
    required this.pending,
    required this.remaining,
    required this.overCarryLimit,
  });

  /// accrual: annual leave built up from the joining date; yearly: per calendar year.
  final String rule;
  final int? year;
  final double entitled;
  final double used;
  final double pending;
  final double remaining;

  /// Unused days above the carry-forward limit at the last year end (HR plans or encashes them).
  final double overCarryLimit;

  factory LeaveTypeBalanceDays.fromJson(Map<String, dynamic> j) => LeaveTypeBalanceDays(
        rule: _str(j['rule']),
        year: _intOrNull(j['year']),
        entitled: _num(j['entitled']),
        used: _num(j['used']),
        pending: _num(j['pending']),
        remaining: _num(j['remaining']),
        overCarryLimit: _num(j['over_carry_limit']),
      );
}

/// "12" or "12.5": whole days without decimals.
String fmtLeaveDays(double d) => d == d.roundToDouble() ? '${d.round()}' : d.toStringAsFixed(1);

/// A leave type as Leave Settings shows it.
class LeaveTypeSetting {
  const LeaveTypeSetting({
    required this.id,
    required this.name,
    required this.isActive,
    required this.isPaid,
    required this.isAnnual,
    required this.daysPerYear,
  });

  final int id;
  final String name;
  final bool isActive;
  final bool isPaid;
  final bool isAnnual;

  /// null = no limit
  final int? daysPerYear;

  factory LeaveTypeSetting.fromJson(Map<String, dynamic> j) => LeaveTypeSetting(
        id: _int(j['id']),
        name: _str(j['name']),
        isActive: _bool(j['is_active']),
        isPaid: _bool(j['is_paid']),
        isAnnual: _bool(j['is_annual']),
        daysPerYear: _intOrNull(j['days_per_year']),
      );
}

/// GET /core/leaves/settings/. `policy` is the annual leave policy as the server sends it
/// (cycle, accrual, wait_months, first_year_days_per_month, count_weekly_offs, count_holidays,
/// carry_forward_percent, negative_days).
class LeaveSettings {
  const LeaveSettings({required this.canEdit, required this.payroll, required this.types, required this.policy});

  final bool canEdit;
  final bool payroll;
  final List<LeaveTypeSetting> types;
  final Map<String, dynamic> policy;
}

class LeaveService {
  /// Days left of each leave type (the signed-in employee's own without [employeeId]).
  Future<List<LeaveTypeBalance>> fetchBalances({int? employeeId}) async {
    final res = await api.get('/core/leaves/balances/',
        queryParameters: {if (employeeId != null) 'employee_id': employeeId});
    return [for (final r in _rows(res.data)) LeaveTypeBalance.fromJson(r)];
  }

  Future<LeaveSettings> fetchSettings() async {
    final res = await api.get('/core/leaves/settings/');
    final d = Map<String, dynamic>.from(res.data as Map);
    return LeaveSettings(
      canEdit: _bool(d['can_edit']),
      payroll: _bool(d['payroll']),
      types: [for (final r in _rows(d['types'])) LeaveTypeSetting.fromJson(r)],
      policy: d['policy'] is Map ? Map<String, dynamic>.from(d['policy'] as Map) : <String, dynamic>{},
    );
  }

  /// PUT the annual leave policy (changed fields, or {'reset': true} for the UAE defaults).
  Future<Map<String, dynamic>> savePolicy(Map<String, dynamic> body) async {
    final res = await api.put('/core/leaves/settings/policy/', data: body);
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<LeaveTypeSetting> updateSetting(int id, {int? daysPerYear, required bool isActive}) async {
    final res = await api.patch('/core/leaves/settings/',
        data: {'id': id, 'days_per_year': daysPerYear, 'is_active': isActive});
    return LeaveTypeSetting.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<LeaveTypeSetting> addLeaveType({required String name, int? daysPerYear, required bool isPaid}) async {
    final res = await api.post('/core/leaves/settings/',
        data: {'name': name, 'days_per_year': daysPerYear, 'is_paid': isPaid});
    return LeaveTypeSetting.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// The employee withdraws their own request while it is still waiting.
  Future<void> cancelLeaveRequest(int id) async {
    await api.delete('/core/leaves/requests/$id/');
  }

  Future<List<LeaveType>> fetchLeaveTypes() async {
    final res = await api.get('/core/leaves/types/');
    return [for (final r in _rows(res.data)) LeaveType.fromJson(r)];
  }

  Future<List<LeaveRequest>> fetchLeaveRequests({int? page, bool? myOwn, String? status}) async {
    final res = await api.get('/core/leaves/requests/', queryParameters: {
      if (page != null) 'page': page,
      if (myOwn != null) 'my_own': myOwn,
      if (status != null) 'status': status,
    });
    return [for (final r in _rows(res.data)) LeaveRequest.fromJson(r)];
  }

  /// One page of leave requests with the total count (for paging).
  Future<({List<LeaveRequest> results, int count})> fetchLeaveRequestPage({int page = 1, String? status}) async {
    final res = await api.get('/core/leaves/requests/', queryParameters: {
      'page': page,
      if (status != null) 'status': status,
    });
    final data = res.data;
    final count = data is Map ? _int(data['count']) : _rows(data).length;
    return (results: [for (final r in _rows(data)) LeaveRequest.fromJson(r)], count: count);
  }

  /// HR records an already-approved leave for an employee who didn't apply.
  Future<void> recordLeave({
    required int employeeId,
    required int leaveType,
    required String startDate,
    required String endDate,
    required String reason,
  }) async {
    await api.post('/core/leaves/requests/record/', data: {
      'employee_id': employeeId,
      'leave_type': leaveType,
      'start_date': startDate,
      'end_date': endDate,
      'reason': reason,
    });
  }

  Future<LeaveRequest> fetchLeaveRequestDetail(int id) async {
    final res = await api.get('/core/leaves/requests/$id/');
    return LeaveRequest.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<LeaveRequest> createLeaveRequest({
    required int leaveType,
    required String startDate,
    required String endDate,
    required String reason,
  }) async {
    final res = await api.post('/core/leaves/requests/', data: {
      'leave_type': leaveType,
      'start_date': startDate,
      'end_date': endDate,
      'reason': reason,
    });
    return LeaveRequest.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// HR decision. [status] is "APPROVED" or "DECLINED".
  Future<LeaveRequest> updateLeaveRequestStatus(int id, String status, String hrComment) async {
    final res = await api.patch('/core/leaves/requests/$id/', data: {'status': status, 'hr_comment': hrComment});
    return LeaveRequest.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}

final leaveService = LeaveService();