// Overtime claims (web services/hrService.ts › overtimeRequestService,
// backend core/overtime_request_views.py). An employee claims a day's
// recorded overtime with the work done and the site; the team lead
// recommends it (when the employee has one) and HR gives the final approval,
// which makes the overtime payable.

import 'package:hrm_app/api/api_client.dart';

String _str(dynamic v) => v == null ? '' : '$v';
String? _strOrNull(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';
int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];

/// Status → the text shown on badges.
const overtimeRequestLabel = {
  'PENDING': 'Waiting for team lead',
  'TL_APPROVED': 'Waiting for HR',
  'APPROVED': 'Approved',
  'DECLINED': 'Declined',
  'CANCELLED': 'Cancelled',
};

class OvertimeRequest {
  const OvertimeRequest({
    required this.id,
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.departmentName,
    required this.teamLeadName,
    required this.date,
    required this.minutes,
    required this.approvedMinutes,
    required this.workDone,
    required this.site,
    required this.status,
    required this.statusDisplay,
    required this.tlStatus,
    required this.tlComment,
    required this.tlProcessedBy,
    required this.hrComment,
    required this.processedBy,
    required this.canCancel,
    required this.canApproveTl,
    required this.canApproveHr,
  });

  final int id;
  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final String departmentName;
  final String? teamLeadName;

  /// yyyy-MM-dd
  final String date;

  /// Overtime claimed (the recorded minutes of that day).
  final int minutes;

  /// What HR approved, when it differs.
  final int? approvedMinutes;
  final String workDone;
  final String site;

  /// PENDING, TL_APPROVED, APPROVED, DECLINED or CANCELLED
  final String status;
  final String statusDisplay;

  /// PENDING, APPROVED, DECLINED or NOT_REQUIRED
  final String tlStatus;
  final String tlComment;
  final String? tlProcessedBy;
  final String hrComment;
  final String? processedBy;
  final bool canCancel;
  final bool canApproveTl;
  final bool canApproveHr;

  String get label => overtimeRequestLabel[status] ?? statusDisplay;

  factory OvertimeRequest.fromJson(Map<String, dynamic> j) => OvertimeRequest(
        id: _int(j['id']),
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        branchName: _str(j['branch_name']),
        departmentName: _str(j['department_name']),
        teamLeadName: _strOrNull(j['team_lead_name']),
        date: _str(j['date']),
        minutes: _int(j['minutes']),
        approvedMinutes: _intOrNull(j['approved_minutes']),
        workDone: _str(j['work_done']),
        site: _str(j['site']),
        status: _str(j['status']),
        statusDisplay: _str(j['status_display']),
        tlStatus: _str(j['tl_status']),
        tlComment: _str(j['tl_comment']),
        tlProcessedBy: _strOrNull(j['tl_processed_by']),
        hrComment: _str(j['hr_comment']),
        processedBy: _strOrNull(j['processed_by']),
        canCancel: j['can_cancel'] == true,
        canApproveTl: j['can_approve_tl'] == true,
        canApproveHr: j['can_approve_hr'] == true,
      );
}

class OvertimeRequestList {
  const OvertimeRequestList({required this.count, required this.results, required this.openCount});

  final int count;
  final List<OvertimeRequest> results;

  /// Requests still waiting for someone (for the "Open" tab).
  final int openCount;
}

/// A day of recorded overtime the employee may claim.
class ClaimableOvertimeDay {
  const ClaimableOvertimeDay({
    required this.date,
    required this.calculatedMinutes,
    required this.approvedMinutes,
    required this.requestStatus,
    required this.canClaim,
  });

  final String date;
  final int calculatedMinutes;
  final int approvedMinutes;
  final String? requestStatus;
  final bool canClaim;

  factory ClaimableOvertimeDay.fromJson(Map<String, dynamic> j) => ClaimableOvertimeDay(
        date: _str(j['date']),
        calculatedMinutes: _int(j['calculated_minutes']),
        approvedMinutes: _int(j['approved_minutes']),
        requestStatus: _strOrNull(j['request_status']),
        canClaim: j['can_claim'] == true,
      );
}

class ClaimableOvertime {
  const ClaimableOvertime({
    required this.requiresApproval,
    required this.autoApproveMinutes,
    required this.hasTeamLead,
    required this.days,
  });

  /// False when overtime is approved automatically (nothing to claim).
  final bool requiresApproval;
  final int autoApproveMinutes;
  final bool hasTeamLead;
  final List<ClaimableOvertimeDay> days;

  factory ClaimableOvertime.fromJson(Map<String, dynamic> j) => ClaimableOvertime(
        requiresApproval: j['requires_approval'] != false,
        autoApproveMinutes: _int(j['auto_approve_minutes']),
        hasTeamLead: j['has_team_lead'] == true,
        days: [for (final d in _list(j['days'])) ClaimableOvertimeDay.fromJson(d)],
      );
}

class OvertimeRequestService {
  /// [scope]: mine, team or all. [status]: OPEN, APPROVED, DECLINED or ALL.
  Future<OvertimeRequestList> list({
    required String scope,
    String status = 'ALL',
    String q = '',
    int page = 1,
    int pageSize = 20,
  }) async {
    final res = await api.get('/core/attendance/overtime-requests/', queryParameters: {
      'scope': scope,
      if (status.isNotEmpty) 'status': status,
      if (q.isNotEmpty) 'q': q,
      'page': page,
      'page_size': pageSize,
    });
    final j = _map(res.data);
    final results = [for (final r in _list(j['results'])) OvertimeRequest.fromJson(r)];
    return OvertimeRequestList(
      count: j['count'] == null ? results.length : _int(j['count']),
      results: results,
      openCount: _int(j['open_count']),
    );
  }

  /// The last 60 days of recorded overtime, and whether each day can be claimed.
  Future<ClaimableOvertime> claimable() async =>
      ClaimableOvertime.fromJson(_map((await api.get('/core/attendance/overtime-requests/claimable/')).data));

  Future<void> create({required String date, required String workDone, required String site}) async {
    await api.post('/core/attendance/overtime-requests/', data: {'date': date, 'work_done': workDone, 'site': site});
  }

  /// [action]: approve, decline or cancel. [minutes] lets HR approve part of the claim.
  Future<void> act(int id, String action, {String comment = '', int? minutes}) async {
    await api.patch('/core/attendance/overtime-requests/$id/', data: {
      'action': action,
      'comment': comment,
      if (minutes != null) 'minutes': minutes,
    });
  }
}

final overtimeRequestService = OvertimeRequestService();
