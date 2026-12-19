// Payroll (web services/payrollService.ts, backend core/payroll*_views.py).
// Covers an employee's salary and payment details (employee profile › Salary),
// scheduled payments, salary templates, payroll runs and payslips, Salaries,
// salary changes, requests (leave salary, withheld salaries), settings,
// loans, gratuity, final settlements, reports and the employee's own pay
// screens: My Salary, My Payslips and Leave Salary.
// Amounts come from the API as strings, e.g. "4650.00".

import 'package:dio/dio.dart';

import 'package:hrm_app/api/api_client.dart';
import 'package:hrm_app/services/portal_logins.dart';
import 'package:hrm_app/utils/file_share.dart';

String _str(dynamic v) => v == null ? '' : '$v';
int _int(dynamic v, [int fallback = 0]) => v is num ? v.round() : int.tryParse('$v') ?? fallback;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
double? _numOrNull(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
String? _date(dynamic v) {
  final s = _str(v);
  if (s.isEmpty) return null;
  return s.length >= 10 ? s.substring(0, 10) : s;
}

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];

// ── Formatting ──────────────────────────────────────────────────────────────

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "AED 4,650.00" (or "4,650.00" without a currency).
String fmtMoney(Object? amount, [String currency = '']) {
  final n = amount is num ? amount.toDouble() : double.tryParse('${amount ?? 0}') ?? 0;
  final negative = n < 0;
  final fixed = n.abs().toStringAsFixed(2);
  final whole = fixed.substring(0, fixed.length - 3);
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  final s = '${negative ? '-' : ''}$buf${fixed.substring(fixed.length - 3)}';
  return currency.isEmpty ? s : '$currency $s';
}

/// "December 2026"
String monthLabel(int year, int month) =>
    month >= 1 && month <= 12 ? '${_monthNames[month - 1]} $year' : '$month/$year';

/// 12.0 → "12", 12.5 → "12.5"
String fmtDays(num? n) {
  if (n == null) return '';
  return n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

double amountOf(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

const nationalityGroups = <(String, String)>[
  ('EXPAT', 'Expatriate'),
  ('NATIONAL', 'National'),
  ('GCC', 'GCC national'),
];

// ── Models ──────────────────────────────────────────────────────────────────

/// A salary component: Basic, Housing, Transport, ...
class PayComponent {
  const PayComponent({
    required this.id,
    required this.name,
    required this.code,
    required this.kind,
    required this.calc,
    required this.percent,
    required this.formula,
    required this.isBasic,
    required this.isActive,
  });

  final int id;
  final String name;
  final String code;

  /// EARNING, DEDUCTION or BENEFIT
  final String kind;

  /// FIXED, PERCENT_BASIC or FORMULA
  final String calc;
  final String percent;
  final String formula;
  final bool isBasic;
  final bool isActive;

  factory PayComponent.fromJson(Map<String, dynamic> j) => PayComponent(
        id: _int(j['id']),
        name: _str(j['name']),
        code: _str(j['code']),
        kind: _str(j['kind']),
        calc: _str(j['calc']),
        percent: _str(j['percent']),
        formula: _str(j['formula']),
        isBasic: j['is_basic'] == true,
        isActive: j['is_active'] != false,
      );
}

/// A social insurance / pension scheme.
class SocialScheme {
  const SocialScheme({required this.id, required this.name, required this.country, required this.isActive});

  final int id;
  final String name;
  final String country;
  final bool isActive;

  factory SocialScheme.fromJson(Map<String, dynamic> j) => SocialScheme(
        id: _int(j['id']),
        name: _str(j['name']),
        country: _str(j['country']),
        isActive: j['is_active'] != false,
      );
}

/// Payment and social insurance details of one employee.
class PayProfile {
  const PayProfile({
    this.paymentMethod = 'BANK',
    this.bankName = '',
    this.iban = '',
    this.ibanProblem = '',
    this.routingCode = '',
    this.wpsPersonId = '',
    this.nationalityGroup = 'EXPAT',
    this.socialSchemeId,
    this.socialRegisteredOn,
    this.socialExempt = false,
    this.lastWorkingDay,
    this.probationEnd,
    this.leaveOpeningBalance = '0',
    this.leaveOpeningDate,
  });

  final String paymentMethod;
  final String bankName;
  final String iban;
  final String ibanProblem;
  final String routingCode;
  final String wpsPersonId;
  final String nationalityGroup;
  final int? socialSchemeId;
  final String? socialRegisteredOn;
  final bool socialExempt;
  final String? lastWorkingDay;
  final String? probationEnd;
  final String leaveOpeningBalance;
  final String? leaveOpeningDate;

  factory PayProfile.fromJson(Map<String, dynamic> j) => PayProfile(
        paymentMethod: _str(j['payment_method']).isEmpty ? 'BANK' : _str(j['payment_method']),
        bankName: _str(j['bank_name']),
        iban: _str(j['iban']),
        ibanProblem: _str(j['iban_problem']),
        routingCode: _str(j['routing_code']),
        wpsPersonId: _str(j['wps_person_id']),
        nationalityGroup: _str(j['nationality_group']).isEmpty ? 'EXPAT' : _str(j['nationality_group']),
        socialSchemeId: _intOrNull(j['social_scheme_id']),
        socialRegisteredOn: _date(j['social_registered_on']),
        socialExempt: j['social_exempt'] == true,
        lastWorkingDay: _date(j['last_working_day']),
        probationEnd: _date(j['probation_end']),
        leaveOpeningBalance: _str(j['leave_opening_balance']).isEmpty ? '0' : _str(j['leave_opening_balance']),
        leaveOpeningDate: _date(j['leave_opening_date']),
      );
}

/// Annual leave balance in days.
class LeaveBalance {
  const LeaveBalance({
    required this.opening,
    required this.openingDate,
    required this.accrued,
    required this.taken,
    required this.balance,
  });

  final double opening;
  final String openingDate;
  final double accrued;
  final double taken;
  final double balance;

  static LeaveBalance? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return LeaveBalance(
      opening: _numOrNull(j['opening']) ?? 0,
      openingDate: _str(j['opening_date']),
      accrued: _numOrNull(j['accrued']) ?? 0,
      taken: _numOrNull(j['taken']) ?? 0,
      balance: _numOrNull(j['balance']) ?? 0,
    );
  }
}

/// (component id, amount)
typedef SalaryLine = ({int componentId, String amount});

List<SalaryLine> _lines(dynamic v) =>
    [for (final l in _list(v)) (componentId: _int(l['component_id']), amount: _str(l['amount']))];

/// One salary in an employee's history (newest first).
class SalaryStructure {
  const SalaryStructure({
    required this.id,
    required this.effectiveFrom,
    required this.note,
    required this.payoutYear,
    required this.payoutMonth,
    required this.lines,
  });

  final int id;
  final String effectiveFrom;
  final String note;
  final int? payoutYear;
  final int? payoutMonth;
  final List<SalaryLine> lines;

  factory SalaryStructure.fromJson(Map<String, dynamic> j) => SalaryStructure(
        id: _int(j['id']),
        effectiveFrom: _date(j['effective_from']) ?? '',
        note: _str(j['note']),
        payoutYear: _intOrNull(j['payout_year']),
        payoutMonth: _intOrNull(j['payout_month']),
        lines: _lines(j['lines']),
      );
}

/// Employee profile › Salary.
class EmployeePayroll {
  const EmployeePayroll({
    required this.employeeId,
    required this.employeeName,
    required this.currency,
    required this.country,
    required this.profile,
    required this.structures,
    required this.leave,
    required this.pendingFrom,
    required this.revisionStatus,
    this.pendingBank,
    this.bankChange = '',
  });

  /// A change of payment method / bank / IBAN waiting for a second payroll user (second approval on).
  final PendingBankChange? pendingBank;

  /// After saving payment details: PENDING (waits for approval), APPLIED or ''.
  final String bankChange;

  final int employeeId;
  final String employeeName;
  final String currency;

  /// AE, SA, OM, BH, KW or QA
  final String country;
  final PayProfile profile;
  final List<SalaryStructure> structures;
  final LeaveBalance? leave;

  /// "Applies from" dates of salary changes waiting for approval.
  final List<String> pendingFrom;

  /// After saving a salary: APPLIED, or PENDING when it needs approval.
  final String revisionStatus;

  factory EmployeePayroll.fromJson(Map<String, dynamic> j) => EmployeePayroll(
        employeeId: _int(j['employee_id']),
        employeeName: _str(j['employee_name']),
        currency: _str(j['currency']),
        country: _str(j['country']),
        profile: PayProfile.fromJson(_map(j['profile'])),
        structures: [for (final s in _list(j['structures'])) SalaryStructure.fromJson(s)],
        leave: LeaveBalance.fromJson(j['leave']),
        pendingFrom: [for (final r in _list(j['pending_revisions'])) _date(r['effective_from']) ?? ''],
        revisionStatus: _str(j['revision_status']),
        pendingBank: j['pending_bank'] is Map ? PendingBankChange.fromJson(_map(j['pending_bank'])) : null,
        bankChange: _str(j['bank_change']),
      );
}

class PendingBankChange {
  const PendingBankChange({
    required this.paymentMethod,
    required this.bankName,
    required this.ibanMasked,
    required this.requestedBy,
  });

  final String paymentMethod;
  final String bankName;
  final String ibanMasked;
  final String requestedBy;

  factory PendingBankChange.fromJson(Map<String, dynamic> j) => PendingBankChange(
        paymentMethod: _str(j['payment_method']),
        bankName: _str(j['bank_name']),
        ibanMasked: _str(j['iban_masked']),
        requestedBy: _str(j['requested_by']),
      );
}

class SalaryTemplate {
  const SalaryTemplate({required this.id, required this.name, required this.lines});

  final int id;
  final String name;
  final List<SalaryLine> lines;

  factory SalaryTemplate.fromJson(Map<String, dynamic> j) =>
      SalaryTemplate(id: _int(j['id']), name: _str(j['name']), lines: _lines(j['lines']));
}

/// A payment (or deduction) only in chosen months, e.g. a yearly air ticket.
class ScheduledPay {
  const ScheduledPay({
    required this.id,
    required this.name,
    required this.kind,
    required this.amount,
    required this.firstYear,
    required this.firstMonth,
    required this.everyMonths,
    required this.isActive,
  });

  final int id;
  final String name;

  /// EARNING or DEDUCTION
  final String kind;
  final String amount;
  final int firstYear;
  final int firstMonth;

  /// 0 = only once
  final int everyMonths;
  final bool isActive;

  factory ScheduledPay.fromJson(Map<String, dynamic> j) => ScheduledPay(
        id: _int(j['id']),
        name: _str(j['name']),
        kind: _str(j['kind']),
        amount: _str(j['amount']),
        firstYear: _int(j['first_year']),
        firstMonth: _int(j['first_month'], 1),
        everyMonths: _int(j['every_months']),
        isActive: j['is_active'] != false,
      );
}

/// Employee portal › My Salary.
class MySalary {
  const MySalary({
    required this.currency,
    required this.effectiveFrom,
    required this.lines,
    required this.monthlyNet,
    required this.year,
    required this.months,
    required this.totals,
    required this.leaveBalance,
  });

  final String currency;
  final String? effectiveFrom;

  /// (name, kind, amount)
  final List<({String name, String kind, String amount})> lines;
  final String monthlyNet;
  final int year;
  final List<MySalaryMonth> months;

  /// gross, deductions, net, social_employee, social_employer
  final Map<String, String> totals;
  final double? leaveBalance;

  factory MySalary.fromJson(Map<String, dynamic> j) {
    final t = _map(j['totals']);
    return MySalary(
      currency: _str(j['currency']),
      effectiveFrom: _date(j['effective_from']),
      lines: [
        for (final l in _list(j['lines'])) (name: _str(l['name']), kind: _str(l['kind']), amount: _str(l['amount'])),
      ],
      monthlyNet: _str(j['monthly_net_before_attendance']),
      year: _int(j['year'], DateTime.now().year),
      months: [for (final m in _list(j['months'])) MySalaryMonth.fromJson(m)],
      totals: {for (final e in t.entries) e.key: _str(e.value)},
      leaveBalance: _numOrNull(j['leave_balance']),
    );
  }
}

class MySalaryMonth {
  const MySalaryMonth({
    required this.month,
    required this.offCycle,
    required this.prior,
    required this.gross,
    required this.deductions,
    required this.net,
    required this.socialEmployee,
    required this.socialEmployer,
  });

  final int month;

  /// An extra (off-cycle) payment.
  final bool offCycle;

  /// From the earlier payroll system.
  final bool prior;
  final String gross;
  final String deductions;
  final String net;
  final String socialEmployee;
  final String socialEmployer;

  factory MySalaryMonth.fromJson(Map<String, dynamic> j) => MySalaryMonth(
        month: _int(j['month'], 1),
        offCycle: j['off_cycle'] == true,
        prior: j['prior'] == true,
        gross: _str(j['gross']),
        deductions: _str(j['deductions']),
        net: _str(j['net']),
        socialEmployee: _str(j['social_employee']),
        socialEmployer: _str(j['social_employer']),
      );
}

class MyPayslip {
  const MyPayslip({
    required this.id,
    required this.year,
    required this.month,
    required this.currency,
    required this.gross,
    required this.deductions,
    required this.net,
  });

  final int id;
  final int year;
  final int month;
  final String currency;
  final String gross;
  final String deductions;
  final String net;

  factory MyPayslip.fromJson(Map<String, dynamic> j) => MyPayslip(
        id: _int(j['id']),
        year: _int(j['year']),
        month: _int(j['month'], 1),
        currency: _str(j['currency']),
        gross: _str(j['gross']),
        deductions: _str(j['deductions']),
        net: _str(j['net']),
      );
}

/// Salary of an annual leave paid before the leave starts.
class LeaveSalaryRequest {
  const LeaveSalaryRequest({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.leaveFrom,
    required this.leaveTo,
    required this.days,
    required this.note,
    required this.status,
    required this.amount,
    required this.payYear,
    required this.payMonth,
    required this.decisionNote,
    this.leaveBalance,
    this.paidRunId,
  });

  final int id;
  final int employeeId;
  final String employeeName;
  final String employeeCode;
  final String leaveFrom;
  final String leaveTo;
  final int days;
  final String note;

  /// PENDING, APPROVED, REJECTED, PAID or CANCELLED
  final String status;
  final String amount;
  final int? payYear;
  final int? payMonth;
  final String decisionNote;

  /// HR list only.
  final double? leaveBalance;
  final int? paidRunId;

  factory LeaveSalaryRequest.fromJson(Map<String, dynamic> j) => LeaveSalaryRequest(
        id: _int(j['id']),
        employeeId: _int(j['employee_id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        leaveFrom: _date(j['leave_from']) ?? '',
        leaveTo: _date(j['leave_to']) ?? '',
        days: _int(j['days']),
        note: _str(j['note']),
        status: _str(j['status']),
        amount: _str(j['amount']),
        payYear: _intOrNull(j['pay_year']),
        payMonth: _intOrNull(j['pay_month']),
        decisionNote: _str(j['decision_note']),
        leaveBalance: _numOrNull(j['leave_balance']),
        paidRunId: _intOrNull(j['paid_run_id']),
      );
}

/// Short tag shown next to a payslip line that did not come from the monthly salary.
const payslipLineTag = <String, String>{
  'ADJUSTMENT': 'one-off',
  'ARREARS': 'arrears',
  'SCHEDULED': 'scheduled',
  'LEAVE_ADVANCE': 'leave salary',
  'LEAVE_RECOVERY': 'leave salary',
  'RELEASE': 'released',
};

/// Row errors of a failed Excel upload ({detail, errors: ["Row 3: ..."]}).
List<String> importErrors(Object err) {
  if (err is DioException) {
    final data = err.response?.data;
    if (data is Map && data['errors'] is List) return [for (final e in data['errors'] as List) '$e'];
  }
  return const [];
}

/// One monthly (or off-cycle) payroll.
class PayrollRun {
  const PayrollRun({
    required this.id,
    required this.year,
    required this.month,
    required this.periodStart,
    required this.periodEnd,
    required this.status,
    required this.currency,
    required this.branchName,
    required this.employeeCount,
    required this.totalGross,
    required this.totalDeductions,
    required this.totalNet,
    required this.totalEmployerCost,
    required this.totalBenefits,
    required this.totalWithheld,
    required this.warningCount,
    required this.approvedBy,
    required this.preparedBy,
    required this.approveBlocked,
    required this.paidAt,
    required this.paidOn,
    required this.paidFrom,
    required this.publishedAt,
    required this.runType,
    required this.name,
    required this.bankAccountId,
  });

  final int id;
  final int year;
  final int month;
  final String periodStart;
  final String periodEnd;

  /// DRAFT, CALCULATED, APPROVED or PAID
  final String status;
  final String currency;
  final String branchName;
  final int employeeCount;
  final String totalGross;
  final String totalDeductions;
  final String totalNet;
  final String totalEmployerCost;
  final String totalBenefits;
  final String totalWithheld;
  final int warningCount;
  final String approvedBy;
  final String preparedBy;

  /// The current user prepared it, and another payroll user must approve it.
  final bool approveBlocked;
  final String paidAt;
  final String paidOn;
  final String paidFrom;
  final String publishedAt;

  /// REGULAR or OFF_CYCLE
  final String runType;
  final String name;
  final int? bankAccountId;

  bool get offCycle => runType == 'OFF_CYCLE';
  bool get editable => status == 'DRAFT' || status == 'CALCULATED';

  factory PayrollRun.fromJson(Map<String, dynamic> j) => PayrollRun(
        id: _int(j['id']),
        year: _int(j['year']),
        month: _int(j['month'], 1),
        periodStart: _date(j['period_start']) ?? '',
        periodEnd: _date(j['period_end']) ?? '',
        status: _str(j['status']),
        currency: _str(j['currency']),
        branchName: _str(j['branch_name']),
        employeeCount: _int(j['employee_count']),
        totalGross: _str(j['total_gross']),
        totalDeductions: _str(j['total_deductions']),
        totalNet: _str(j['total_net']),
        totalEmployerCost: _str(j['total_employer_cost']),
        totalBenefits: _str(j['total_benefits']),
        totalWithheld: _str(j['total_withheld']),
        warningCount: _int(j['warning_count']),
        approvedBy: _str(j['approved_by']),
        preparedBy: _str(j['prepared_by']),
        approveBlocked: j['approve_blocked'] == true,
        paidAt: _str(j['paid_at']),
        paidOn: _date(j['paid_on']) ?? '',
        paidFrom: _str(j['paid_from']),
        publishedAt: _str(j['published_at']),
        runType: _str(j['run_type']).isEmpty ? 'REGULAR' : _str(j['run_type']),
        name: _str(j['name']),
        bankAccountId: _intOrNull(j['bank_account_id']),
      );
}

class PayslipLine {
  const PayslipLine({required this.name, required this.kind, required this.amount, required this.source, this.adjustmentId});

  final String name;

  /// EARNING, DEDUCTION or BENEFIT
  final String kind;
  final String amount;
  final String source;

  /// Set for one-off items added on the payslip (they can be removed).
  final int? adjustmentId;

  factory PayslipLine.fromJson(Map<String, dynamic> j) => PayslipLine(
        name: _str(j['name']),
        kind: _str(j['kind']),
        amount: _str(j['amount']),
        source: _str(j['source']),
        adjustmentId: _intOrNull(j['adjustment_id']),
      );
}

class Payslip {
  const Payslip({
    required this.id,
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.departmentName,
    required this.designation,
    required this.gross,
    required this.deductions,
    required this.net,
    required this.employerContribution,
    required this.days,
    required this.warnings,
    required this.paymentMethod,
    required this.ibanMasked,
    required this.withheld,
    required this.holdReason,
    required this.lines,
  });

  final int id;
  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String departmentName;
  final String designation;
  final String gross;
  final String deductions;
  final String net;
  final String employerContribution;

  /// calendar, paid, absent, half, unpaid_leave, ot_normal_min, ot_rest_min, ot_holiday_min, ...
  final Map<String, num> days;
  final List<String> warnings;
  final String paymentMethod;
  final String ibanMasked;
  final bool withheld;
  final String holdReason;

  /// Only in the full payslip.
  final List<PayslipLine> lines;

  num day(String key) => days[key] ?? 0;

  int get overtimeMinutes => (day('ot_normal_min') + day('ot_rest_min') + day('ot_holiday_min')).round();

  factory Payslip.fromJson(Map<String, dynamic> j) => Payslip(
        id: _int(j['id']),
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        departmentName: _str(j['department_name']),
        designation: _str(j['designation']),
        gross: _str(j['gross']),
        deductions: _str(j['deductions']),
        net: _str(j['net']),
        employerContribution: _str(j['employer_contribution']),
        days: {
          for (final e in _map(j['days']).entries)
            if (e.value is num) e.key: e.value as num else if (num.tryParse('${e.value}') != null) e.key: num.parse('${e.value}'),
        },
        warnings: [for (final w in (j['warnings'] is List ? j['warnings'] as List : const [])) '$w'],
        paymentMethod: _str(j['payment_method']),
        ibanMasked: _str(j['iban_masked']),
        withheld: j['withheld'] == true,
        holdReason: _str(j['hold_reason']),
        lines: [for (final l in _list(j['lines'])) PayslipLine.fromJson(l)],
      );
}

/// A run and one payslip, as returned after changing a payslip.
typedef RunAndPayslip = ({PayrollRun run, Payslip payslip});

RunAndPayslip _runAndSlip(dynamic data) {
  final j = _map(data);
  return (run: PayrollRun.fromJson(_map(j['run'])), payslip: Payslip.fromJson(_map(j['payslip'])));
}

class PayrollDashboardData {
  const PayrollDashboardData({
    required this.currency,
    required this.months,
    required this.employees,
    required this.noSalary,
    required this.bankProblems,
    required this.pending,
    required this.ytdYear,
    required this.ytdGross,
  });

  final String currency;

  /// (year, month, net, employer cost)
  final List<({int year, int month, String net, String employer})> months;
  final int employees;
  final int noSalary;
  final int bankProblems;

  /// leave_salary, holds, revisions, draft_runs, documents
  final Map<String, int> pending;
  final int ytdYear;
  final String ytdGross;

  factory PayrollDashboardData.fromJson(Map<String, dynamic> j) {
    final ytd = _map(j['ytd']);
    return PayrollDashboardData(
      currency: _str(j['currency']),
      months: [
        for (final m in _list(j['months']))
          (year: _int(m['year']), month: _int(m['month'], 1), net: _str(m['net']), employer: _str(m['employer'])),
      ],
      employees: _int(j['employees']),
      noSalary: _int(j['no_salary']),
      bankProblems: _int(j['bank_problems']),
      pending: {for (final e in _map(j['pending']).entries) e.key: _int(e.value)},
      ytdYear: _int(ytd['year'], DateTime.now().year),
      ytdGross: _str(ytd['gross']),
    );
  }
}

/// A company account salaries are paid from (Payroll settings).
class CompanyBankAccount {
  const CompanyBankAccount({
    required this.id,
    required this.name,
    required this.bankName,
    required this.iban,
    required this.ibanMasked,
    required this.routingCode,
    required this.isDefault,
    required this.isActive,
  });

  final int id;
  final String name;
  final String bankName;
  final String iban;
  final String ibanMasked;
  final String routingCode;
  final bool isDefault;
  final bool isActive;

  factory CompanyBankAccount.fromJson(Map<String, dynamic> j) => CompanyBankAccount(
        id: _int(j['id']),
        name: _str(j['name']),
        bankName: _str(j['bank_name']),
        iban: _str(j['iban']),
        ibanMasked: _str(j['iban_masked']),
        routingCode: _str(j['routing_code']),
        isDefault: j['is_default'] == true,
        isActive: j['is_active'] != false,
      );
}

/// A report as a table (title, headers, rows).
class ReportTable {
  const ReportTable({required this.title, required this.headers, required this.rows});

  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  factory ReportTable.fromJson(Map<String, dynamic> j) => ReportTable(
        title: _str(j['title']),
        headers: [for (final h in (j['headers'] is List ? j['headers'] as List : const [])) '$h'],
        rows: [
          for (final r in (j['rows'] is List ? j['rows'] as List : const []))
            if (r is List) [for (final c in r) c == null ? '' : '$c'],
        ],
      );
}

/// Payroll › Salaries: one employee's current salary and payment details.
class SalaryRow {
  const SalaryRow({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.branchName,
    required this.departmentName,
    required this.hasSalary,
    required this.basic,
    required this.monthly,
    required this.salaryFrom,
    required this.paymentMethod,
    required this.ibanMasked,
    required this.bankProblem,
    required this.leaveBalance,
    required this.amounts,
  });

  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String branchName;
  final String departmentName;
  final bool hasSalary;
  final String basic;
  final String monthly;
  final String salaryFrom;
  final String paymentMethod;
  final String ibanMasked;
  final String bankProblem;
  final double? leaveBalance;

  /// Current fixed amount per component id.
  final Map<int, String> amounts;

  factory SalaryRow.fromJson(Map<String, dynamic> j) => SalaryRow(
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        branchName: _str(j['branch_name']),
        departmentName: _str(j['department_name']),
        hasSalary: j['has_salary'] == true,
        basic: _str(j['basic']),
        monthly: _str(j['monthly']),
        salaryFrom: _date(j['salary_from']) ?? '',
        paymentMethod: _str(j['payment_method']),
        ibanMasked: _str(j['iban_masked']),
        bankProblem: _str(j['bank_problem']),
        leaveBalance: _numOrNull(j['leave_balance']),
        amounts: {for (final e in _map(j['amounts']).entries) _int(e.key): _str(e.value)},
      );
}

/// A salary change (raise etc.), possibly waiting for approval.
class SalaryRevision {
  const SalaryRevision({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.effectiveFrom,
    required this.payoutYear,
    required this.payoutMonth,
    required this.note,
    required this.source,
    required this.status,
    required this.decisionNote,
    required this.createdAt,
    required this.createdBy,
    required this.decidedBy,
    required this.lines,
    required this.current,
  });

  final int id;
  final int employeeId;
  final String employeeName;
  final String employeeCode;
  final String effectiveFrom;
  final int? payoutYear;
  final int? payoutMonth;
  final String note;

  /// MANUAL, BULK or IMPORT
  final String source;

  /// PENDING, APPLIED or REJECTED
  final String status;
  final String decisionNote;
  final String createdAt;
  final String createdBy;
  final String decidedBy;

  /// (component id, name, amount)
  final List<({int componentId, String name, String amount})> lines;

  /// Amounts before the change, per component id (null when there was no salary).
  final Map<String, String>? current;

  factory SalaryRevision.fromJson(Map<String, dynamic> j) => SalaryRevision(
        id: _int(j['id']),
        employeeId: _int(j['employee_id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        effectiveFrom: _date(j['effective_from']) ?? '',
        payoutYear: _intOrNull(j['payout_year']),
        payoutMonth: _intOrNull(j['payout_month']),
        note: _str(j['note']),
        source: _str(j['source']),
        status: _str(j['status']),
        decisionNote: _str(j['decision_note']),
        createdAt: _str(j['created_at']),
        createdBy: _str(j['created_by']),
        decidedBy: _str(j['decided_by']),
        lines: [
          for (final l in _list(j['lines']))
            (componentId: _int(l['component_id']), name: _str(l['name']), amount: _str(l['amount'])),
        ],
        current: j['current'] is Map ? {for (final e in _map(j['current']).entries) e.key: _str(e.value)} : null,
      );
}

/// A salary held back from a payroll run.
class SalaryHold {
  const SalaryHold({
    required this.id,
    required this.employeeName,
    required this.employeeCode,
    required this.runId,
    required this.runLabel,
    required this.runStatus,
    required this.reason,
    required this.amount,
    required this.status,
    required this.releaseRunId,
  });

  final int id;
  final String employeeName;
  final String employeeCode;
  final int runId;
  final String runLabel;
  final String runStatus;
  final String reason;
  final String amount;

  /// HELD, RELEASE_PENDING or RELEASED
  final String status;
  final int? releaseRunId;

  factory SalaryHold.fromJson(Map<String, dynamic> j) => SalaryHold(
        id: _int(j['id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        runId: _int(j['run_id']),
        runLabel: _str(j['run_label']),
        runStatus: _str(j['run_status']),
        reason: _str(j['reason']),
        amount: _str(j['amount']),
        status: _str(j['status']),
        releaseRunId: _intOrNull(j['release_run_id']),
      );
}

const payrollCountries = <(String, String)>[
  ('AE', 'United Arab Emirates'),
  ('SA', 'Saudi Arabia'),
  ('OM', 'Oman'),
  ('BH', 'Bahrain'),
  ('KW', 'Kuwait'),
  ('QA', 'Qatar'),
];

const settlementReasons = <(String, String)>[
  ('RESIGNATION', 'Resignation'),
  ('TERMINATION', 'Termination by employer'),
  ('END_OF_CONTRACT', 'End of contract'),
  ('OTHER', 'Other'),
];

String settlementReasonLabel(String v) {
  for (final (value, label) in settlementReasons) {
    if (value == v) return label;
  }
  return v;
}

/// End-of-service gratuity rule.
class GratuityRule {
  const GratuityRule({
    required this.minYears,
    required this.tiers,
    required this.dayDivisor,
    required this.capMonths,
    required this.resignation,
  });

  final double minYears;

  /// (up to years or null for "after that", days per year)
  final List<({double? upToYears, double days})> tiers;
  final double dayDivisor;
  final double? capMonths;

  /// (from years, share 0..1)
  final List<(double, double)> resignation;

  GratuityRule copyWith({
    double? minYears,
    List<({double? upToYears, double days})>? tiers,
    double? dayDivisor,
    double? Function()? capMonths,
    List<(double, double)>? resignation,
  }) =>
      GratuityRule(
        minYears: minYears ?? this.minYears,
        tiers: tiers ?? this.tiers,
        dayDivisor: dayDivisor ?? this.dayDivisor,
        capMonths: capMonths != null ? capMonths() : this.capMonths,
        resignation: resignation ?? this.resignation,
      );

  static double _d(dynamic v, [double f = 0]) => v is num ? v.toDouble() : double.tryParse('$v') ?? f;

  factory GratuityRule.fromJson(Map<String, dynamic> j) => GratuityRule(
        minYears: _d(j['min_years']),
        tiers: [
          for (final t in _list(j['tiers'])) (upToYears: _numOrNull(t['up_to_years']), days: _d(t['days'])),
        ],
        dayDivisor: _d(j['day_divisor'], 30),
        capMonths: _numOrNull(j['cap_months']),
        resignation: [
          for (final r in (j['resignation'] is List ? j['resignation'] as List : const []))
            if (r is List && r.length >= 2) (_d(r[0]), _d(r[1])),
        ],
      );

  static num _n(double v) => v == v.roundToDouble() ? v.round() : v;

  Map<String, dynamic> toJson() => {
        'min_years': _n(minYears),
        'tiers': [
          for (final t in tiers) {'up_to_years': t.upToYears == null ? null : _n(t.upToYears!), 'days': _n(t.days)},
        ],
        'day_divisor': _n(dayDivisor),
        'cap_months': capMonths == null ? null : _n(capMonths!),
        'resignation': [for (final (from, share) in resignation) [_n(from), share]],
      };

  /// Same rule (compares the JSON form).
  bool sameAs(GratuityRule other) => '${toJson()}' == '${other.toJson()}';
}

/// Company payroll rules (Payroll › Settings). Kept as the raw JSON so saving
/// sends back exactly what came, with the changes on top.
class PayrollSettings {
  PayrollSettings(this.json);

  final Map<String, dynamic> json;

  String str(String key) => _str(json[key]);
  bool flag(String key) => json[key] == true;
  int integer(String key, [int fallback = 0]) => _int(json[key], fallback);

  String get country => str('country').isEmpty ? 'AE' : str('country');
  String get currency => str('currency');
  GratuityRule get gratuityRule => GratuityRule.fromJson(_map(json['gratuity_rule']));
  bool get gratuityCustomised => flag('gratuity_customised');
  Map<String, String> get accountCodes => {for (final e in _map(json['account_codes']).entries) e.key: _str(e.value)};
  Map<String, String> get accountLabels => {for (final e in _map(json['account_labels']).entries) e.key: _str(e.value)};

  /// False only when the server says it has no Arabic font.
  bool get arabicFontAvailable => json['arabic_font_available'] != false;
}

/// A salary component, all fields (Payroll › Settings).
class PayComponentFull {
  const PayComponentFull(this.json);

  final Map<String, dynamic> json;

  int get id => _int(json['id']);
  String get name => _str(json['name']);
  String get code => _str(json['code']);
  String get kind => _str(json['kind']);
  String get calc => _str(json['calc']);
  String get percent => _str(json['percent']);
  String get formula => _str(json['formula']);
  bool get isBasic => json['is_basic'] == true;
  bool get isActive => json['is_active'] != false;
  bool flag(String key) => json[key] == true;
}

/// A social insurance / pension scheme, all fields.
class SocialSchemeFull {
  const SocialSchemeFull(this.json);

  final Map<String, dynamic> json;

  int get id => _int(json['id']);
  String get name => _str(json['name']);
  String get country => _str(json['country']);
  String get appliesTo => _str(json['applies_to']);
  String get employeeRate => _str(json['employee_rate']);
  String get employerRate => _str(json['employer_rate']);
  String get maxBase => _str(json['max_base']);
  String get effectiveFrom => _date(json['effective_from']) ?? '';
  String get note => _str(json['note']);
  bool get isActive => json['is_active'] == true;
  bool get prorateByDays => json['prorate_by_days'] == true;
  bool get freezeUntilYearEnd => json['freeze_until_year_end'] == true;
}

/// How a leave type is paid.
class LeaveTypePay {
  const LeaveTypePay({
    required this.id,
    required this.name,
    required this.isPaid,
    required this.payTiers,
    required this.isAnnual,
    required this.unpaidInProbation,
  });

  final int id;
  final String name;
  final bool isPaid;

  /// (days, pay %) steps; empty = every day paid in full.
  final List<(int, int)> payTiers;
  final bool isAnnual;
  final bool unpaidInProbation;

  LeaveTypePay copyWith({bool? isPaid, List<(int, int)>? payTiers, bool? isAnnual, bool? unpaidInProbation}) => LeaveTypePay(
        id: id,
        name: name,
        isPaid: isPaid ?? this.isPaid,
        payTiers: payTiers ?? this.payTiers,
        isAnnual: isAnnual ?? this.isAnnual,
        unpaidInProbation: unpaidInProbation ?? this.unpaidInProbation,
      );

  factory LeaveTypePay.fromJson(Map<String, dynamic> j) => LeaveTypePay(
        id: _int(j['id']),
        name: _str(j['name']),
        isPaid: j['is_paid'] == true,
        payTiers: [for (final t in _list(j['pay_tiers'])) (_int(t['days']), _int(t['pay']))],
        isAnnual: j['is_annual'] == true,
        unpaidInProbation: j['unpaid_in_probation'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'is_paid': isPaid,
        'pay_tiers': [for (final (days, pay) in payTiers) {'days': days, 'pay': pay}],
        'is_annual': isAnnual,
        'unpaid_in_probation': unpaidInProbation,
      };

  bool sameAs(LeaveTypePay o) => '${toJson()}' == '${o.toJson()}';
}

class Loan {
  const Loan({
    required this.id,
    required this.employeeName,
    required this.employeeCode,
    required this.kind,
    required this.amount,
    required this.installment,
    required this.startYear,
    required this.startMonth,
    required this.status,
    required this.note,
    required this.closedNote,
    required this.repaid,
    required this.balance,
    required this.pending,
  });

  final int id;
  final String employeeName;
  final String employeeCode;

  /// LOAN, ADVANCE or ASSET (recovering a damaged or lost asset)
  final String kind;
  final String amount;
  final String installment;
  final int startYear;
  final int startMonth;

  /// ACTIVE, PAUSED or CLOSED
  final String status;
  final String note;
  final String closedNote;
  final String repaid;
  final String balance;

  /// Deducted in a run that is not approved yet.
  final String pending;

  factory Loan.fromJson(Map<String, dynamic> j) => Loan(
        id: _int(j['id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        kind: _str(j['kind']),
        amount: _str(j['amount']),
        installment: _str(j['installment']),
        startYear: _int(j['start_year']),
        startMonth: _int(j['start_month'], 1),
        status: _str(j['status']),
        note: _str(j['note']),
        closedNote: _str(j['closed_note']),
        repaid: _str(j['repaid']),
        balance: _str(j['balance']),
        pending: _str(j['pending']),
      );
}

class GratuityRow {
  const GratuityRow({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.departmentName,
    required this.dateOfJoining,
    required this.years,
    required this.unpaidDays,
    required this.base,
    required this.days,
    required this.amount,
    required this.capped,
    required this.note,
  });

  final int employeeId;
  final String employeeCode;
  final String employeeName;
  final String departmentName;
  final String dateOfJoining;
  final double years;
  final int unpaidDays;
  final String base;
  final double days;
  final String amount;
  final bool capped;
  final String note;

  factory GratuityRow.fromJson(Map<String, dynamic> j) => GratuityRow(
        employeeId: _int(j['employee_id']),
        employeeCode: _str(j['employee_code']),
        employeeName: _str(j['employee_name']),
        departmentName: _str(j['department_name']),
        dateOfJoining: _date(j['date_of_joining']) ?? '',
        years: _numOrNull(j['years']) ?? 0,
        unpaidDays: _int(j['unpaid_days']),
        base: _str(j['base']),
        days: _numOrNull(j['days']) ?? 0,
        amount: _str(j['amount']),
        capped: j['capped'] == true,
        note: _str(j['note']),
      );
}

class GratuityReport {
  const GratuityReport({required this.asOf, required this.currency, required this.total, required this.rule, required this.rows});

  final String asOf;
  final String currency;
  final String total;
  final GratuityRule? rule;
  final List<GratuityRow> rows;
}

/// A final settlement for an employee who is leaving.
class Settlement {
  const Settlement(this.json);

  final Map<String, dynamic> json;

  int get id => _int(json['id']);
  String get employeeName => _str(json['employee_name']);
  String get employeeCode => _str(json['employee_code']);
  String get departmentName => _str(json['department_name']);
  String get lastWorkingDay => _date(json['last_working_day']) ?? '';
  String get reason => _str(json['reason']);

  /// DRAFT, APPROVED or PAID
  String get status => _str(json['status']);
  String get currency => _str(json['currency']);
  String get net => _str(json['net']);
  String get approvedBy => _str(json['approved_by']);
  String get paidAt => _str(json['paid_at']);
  bool get approveBlocked => json['approve_blocked'] == true;
  bool get includeSalary => json['include_salary'] == true;
  String get note => _str(json['note']);
  String get dateOfJoining => _date(json['date_of_joining']) ?? '';

  /// Unused leave days to pay ('' = the leave balance).
  String get leaveDays => _str(json['leave_days']);
  LeaveBalance? get leaveBalance => LeaveBalance.fromJson(json['leave_balance']);

  List<({String name, String kind, String amount})> get lines =>
      [for (final l in _list(json['lines'])) (name: _str(l['name']), kind: _str(l['kind']), amount: _str(l['amount']))];

  List<({String name, String kind, String amount})> get extraLines =>
      [for (final l in _list(json['extra_lines'])) (name: _str(l['name']), kind: _str(l['kind']), amount: _str(l['amount']))];

  /// Service and gratuity details, or null.
  Map<String, dynamic>? get service => json['service'] is Map ? _map(json['service']) : null;
}

class PriorPayrollRow {
  const PriorPayrollRow({
    required this.id,
    required this.employeeName,
    required this.employeeCode,
    required this.year,
    required this.month,
    required this.gross,
    required this.net,
  });

  final int id;
  final String employeeName;
  final String employeeCode;
  final int year;
  final int month;
  final String gross;
  final String net;

  factory PriorPayrollRow.fromJson(Map<String, dynamic> j) => PriorPayrollRow(
        id: _int(j['id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        year: _int(j['year']),
        month: _int(j['month'], 1),
        gross: _str(j['gross']),
        net: _str(j['net']),
      );
}

/// Year-to-date totals per month, and the per-employee table.
class YearToDate {
  const YearToDate({required this.months, required this.employeeRows});

  final List<({int month, int employees, String gross, String deductions, String net, String employer})> months;
  final int employeeRows;
}

// ── Calls ───────────────────────────────────────────────────────────────────

class PayrollService {
  Future<List<PayComponent>> listComponents() async =>
      [for (final c in _list((await api.get('/core/payroll/components/')).data)) PayComponent.fromJson(c)];

  Future<List<SocialScheme>> listSchemes() async =>
      [for (final s in _list((await api.get('/core/payroll/schemes/')).data)) SocialScheme.fromJson(s)];

  Future<List<SalaryTemplate>> listTemplates() async =>
      [for (final t in _list((await api.get('/core/payroll/templates/')).data)) SalaryTemplate.fromJson(t)];

  Future<EmployeePayroll> getEmployee(int employeeId) async =>
      EmployeePayroll.fromJson(_map((await api.get('/core/payroll/employees/$employeeId/')).data));

  /// Saves payment and social insurance details (only the keys given).
  Future<EmployeePayroll> saveProfile(int employeeId, Map<String, dynamic> body) async =>
      EmployeePayroll.fromJson(_map((await api.put('/core/payroll/employees/$employeeId/', data: body)).data));

  /// Approve or reject a bank change made by another payroll user. [action]: approve or reject.
  Future<EmployeePayroll> decideBankChange(int employeeId, String action) async => EmployeePayroll.fromJson(
      _map((await api.post('/core/payroll/employees/$employeeId/bank-change/$action/')).data));

  /// A new salary from [effectiveFrom] (yyyy-MM-dd). [payoutMonth] is yyyy-MM.
  Future<EmployeePayroll> setSalary(
    int employeeId, {
    required String effectiveFrom,
    required List<SalaryLine> lines,
    String note = '',
    String payoutMonth = '',
  }) async {
    final res = await api.post('/core/payroll/employees/$employeeId/', data: {
      'effective_from': effectiveFrom,
      'note': note,
      if (payoutMonth.isNotEmpty) 'payout_month': payoutMonth,
      'lines': [for (final l in lines) {'component_id': l.componentId, 'amount': l.amount}],
    });
    return EmployeePayroll.fromJson(_map(res.data));
  }

  /// Opens the share sheet with a salary certificate PDF.
  Future<void> downloadCertificate(int employeeId, {String purpose = '', String addressee = ''}) =>
      downloadServerFile(
        '/core/payroll/employees/$employeeId/certificate/',
        fallbackName: 'salary-certificate.pdf',
        queryParameters: {
          if (purpose.isNotEmpty) 'purpose': purpose,
          if (addressee.isNotEmpty) 'addressee': addressee,
        },
      );

  // Scheduled payments

  Future<List<ScheduledPay>> listScheduled(int employeeId) async => [
        for (final s in _list((await api.get('/core/payroll/employees/$employeeId/scheduled/')).data))
          ScheduledPay.fromJson(s),
      ];

  Future<void> createScheduled(
    int employeeId, {
    required String name,
    required String kind,
    required String amount,
    required int firstYear,
    required int firstMonth,
    required int everyMonths,
  }) async {
    await api.post('/core/payroll/employees/$employeeId/scheduled/', data: {
      'name': name,
      'kind': kind,
      'amount': amount,
      'first_year': firstYear,
      'first_month': firstMonth,
      'every_months': everyMonths,
    });
  }

  Future<void> setScheduledActive(int id, bool active) async {
    await api.patch('/core/payroll/scheduled/$id/', data: {'is_active': active});
  }

  Future<void> deleteScheduled(int id) async {
    await api.delete('/core/payroll/scheduled/$id/');
  }

  // Employee portal

  Future<MySalary> mySalary() async => MySalary.fromJson(_map((await api.get('/core/portal/salary/')).data));

  Future<List<MyPayslip>> myPayslips() async =>
      [for (final p in _list((await api.get('/core/portal/payslips/')).data)) MyPayslip.fromJson(p)];

  Future<void> downloadMyPayslip(MyPayslip p) => downloadServerFile(
        '/core/portal/payslips/',
        fallbackName: 'payslip-${p.year}-${p.month.toString().padLeft(2, '0')}.pdf',
        queryParameters: {'id': '${p.id}', 'file': 'pdf'},
      );

  /// (annual leave balance, my requests)
  Future<(double?, List<LeaveSalaryRequest>)> myLeaveSalary() async {
    final j = _map((await api.get('/core/portal/leave-salary/')).data);
    return (
      _numOrNull(j['leave_balance']),
      [for (final r in _list(j['results'])) LeaveSalaryRequest.fromJson(r)],
    );
  }

  Future<void> requestLeaveSalary({required String leaveFrom, required String leaveTo, String note = ''}) async {
    await api.post('/core/portal/leave-salary/', data: {'leave_from': leaveFrom, 'leave_to': leaveTo, 'note': note});
  }

  Future<void> withdrawLeaveSalary(int id) async {
    await api.delete('/core/portal/leave-salary/$id/');
  }

  // ── Payroll runs ──

  Future<PayrollDashboardData> dashboard() async =>
      PayrollDashboardData.fromJson(_map((await api.get('/core/payroll/dashboard/')).data));

  Future<List<PayrollRun>> listRuns() async =>
      [for (final r in _list((await api.get('/core/payroll/runs/')).data)) PayrollRun.fromJson(r)];

  /// A monthly run, or an off-cycle payment when [offCycle].
  Future<PayrollRun> createRun({
    required int year,
    required int month,
    int? branchId,
    bool offCycle = false,
    String name = '',
    List<int> employeeIds = const [],
    bool includePending = true,
  }) async {
    final res = await api.post('/core/payroll/runs/', data: {
      'year': year,
      'month': month,
      'branch_id': branchId,
      if (offCycle) ...{
        'run_type': 'OFF_CYCLE',
        'name': name,
        'employee_ids': employeeIds,
        'include_pending': includePending,
      },
    });
    return PayrollRun.fromJson(_map(res.data));
  }

  Future<(PayrollRun, List<Payslip>)> getRun(int id) async {
    final j = _map((await api.get('/core/payroll/runs/$id/')).data);
    return (PayrollRun.fromJson(_map(j['run'])), [for (final p in _list(j['payslips'])) Payslip.fromJson(p)]);
  }

  Future<void> deleteRun(int id) async {
    await api.delete('/core/payroll/runs/$id/');
  }

  /// [action]: calculate, approve, reopen, mark_paid, publish or bank_account.
  Future<PayrollRun> runAction(int id, String action, [Map<String, dynamic> body = const {}]) async =>
      PayrollRun.fromJson(_map((await api.post('/core/payroll/runs/$id/$action/', data: body)).data));

  Future<RunAndPayslip> holdSalary(int runId, int employeeId, String reason) async => _runAndSlip(
      (await api.post('/core/payroll/runs/$runId/holds/', data: {'employee_id': employeeId, 'reason': reason})).data);

  Future<RunAndPayslip> unholdSalary(int runId, int employeeId) async =>
      _runAndSlip((await api.delete('/core/payroll/runs/$runId/holds/$employeeId/')).data);

  Future<void> addRunEmployees(int runId, List<int> employeeIds) async {
    await api.post('/core/payroll/runs/$runId/employees/', data: {'employee_ids': employeeIds});
  }

  Future<void> removeRunEmployee(int runId, int employeeId) async {
    await api.delete('/core/payroll/runs/$runId/employees/$employeeId/');
  }

  /// A one-off bonus (EARNING) or deduction on one payslip.
  Future<RunAndPayslip> addAdjustment(
    int runId, {
    required int employeeId,
    required String kind,
    required String label,
    required String amount,
  }) async =>
      _runAndSlip((await api.post('/core/payroll/runs/$runId/adjustments/', data: {
        'employee_id': employeeId,
        'kind': kind,
        'label': label,
        'amount': amount,
      }))
          .data);

  Future<RunAndPayslip> removeAdjustment(int runId, int adjustmentId) async =>
      _runAndSlip((await api.delete('/core/payroll/runs/$runId/adjustments/$adjustmentId/')).data);

  Future<RunAndPayslip> getPayslip(int id) async => _runAndSlip((await api.get('/core/payroll/payslips/$id/')).data);

  Future<void> downloadPayslip(Payslip p) => downloadServerFile(
        '/core/payroll/payslips/${p.id}/',
        fallbackName: 'payslip-${p.employeeCode}.pdf',
        queryParameters: {'file': 'pdf'},
      );

  /// [kind]: wps or bank.
  Future<void> exportRun(int runId, String kind) =>
      downloadServerFile('/core/payroll/runs/$runId/export/$kind/', fallbackName: 'payroll-$kind');

  Future<void> downloadRunTemplate(int runId) =>
      downloadServerFile('/core/payroll/runs/$runId/import/', fallbackName: 'payroll-items.xlsx');

  /// (items, holds) added.
  Future<(int, int)> importRunItems(int runId, String filePath, String fileName) async {
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(filePath, filename: fileName)});
    final j = _map((await api.post('/core/payroll/runs/$runId/import/', data: form)).data);
    return (_int(j['items']), _int(j['holds']));
  }

  Future<List<CompanyBankAccount>> listAccounts() async => [
        for (final a in _list((await api.get('/core/payroll/bank-accounts/')).data)) CompanyBankAccount.fromJson(a),
      ];

  /// [kind]: register, department, social, journal or compare.
  Future<ReportTable> runReport(int runId, String kind) async =>
      ReportTable.fromJson(_map((await api.get('/core/payroll/runs/$runId/report/$kind/')).data));

  Future<void> downloadRunReport(int runId, String kind) => downloadServerFile(
        '/core/payroll/runs/$runId/report/$kind/',
        fallbackName: 'payroll-$kind.${kind == 'journal' ? 'csv' : 'xlsx'}',
        queryParameters: {'file': kind == 'journal' ? 'csv' : 'xlsx'},
      );

  // ── Salaries ──

  /// Every matching employee (the API pages at 200). Returns (currency, rows).
  Future<(String, List<SalaryRow>)> listAllSalaries({
    String q = '',
    int? branchId,
    int? departmentId,
    String status = '',
  }) async {
    final rows = <SalaryRow>[];
    var currency = '';
    for (var page = 1; page <= 100; page++) {
      final j = _map((await api.get('/core/payroll/employees/', queryParameters: {
        if (q.isNotEmpty) 'q': q,
        if (branchId != null) 'branch_id': branchId,
        if (departmentId != null) 'department_id': departmentId,
        if (status.isNotEmpty) 'status': status,
        'page': page,
        'page_size': 200,
      }))
          .data);
      final results = [for (final r in _list(j['results'])) SalaryRow.fromJson(r)];
      rows.addAll(results);
      currency = _str(j['currency']);
      if (results.isEmpty || rows.length >= _int(j['count'])) break;
    }
    return (currency, rows);
  }

  // ── Salary changes ──

  /// [status]: PENDING, APPLIED, REJECTED or '' for all.
  Future<List<SalaryRevision>> listRevisions([String status = '']) async => [
        for (final r in _list((await api.get('/core/payroll/revisions/',
                queryParameters: status.isEmpty ? null : {'status': status}))
            .data))
          SalaryRevision.fromJson(r),
      ];

  /// [action]: approve or reject.
  Future<void> revisionAction(int id, String action, [String note = '']) async {
    await api.post('/core/payroll/revisions/$id/$action/', data: {'note': note});
  }

  Future<void> downloadRevisionTemplate() =>
      downloadServerFile('/core/payroll/revisions/import/', fallbackName: 'salary-changes-template.xlsx');

  /// (changes created, waiting for approval)
  Future<(int, bool)> importRevisions(String filePath, String fileName) async {
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(filePath, filename: fileName)});
    final j = _map((await api.post('/core/payroll/revisions/import/', data: form)).data);
    return (_int(j['created']), j['pending_approval'] == true);
  }

  // ── Requests: leave salary and withheld salaries ──

  /// [status]: PENDING, APPROVED, PAID or '' for all.
  Future<List<LeaveSalaryRequest>> listLeaveSalary([String status = '']) async => [
        for (final r in _list((await api.get('/core/payroll/leave-salary/',
                queryParameters: status.isEmpty ? null : {'status': status}))
            .data))
          LeaveSalaryRequest.fromJson(r),
      ];

  Future<void> createLeaveSalary({
    required int employeeId,
    required String leaveFrom,
    required String leaveTo,
    String note = '',
  }) async {
    await api.post('/core/payroll/leave-salary/', data: {
      'employee_id': employeeId,
      'leave_from': leaveFrom,
      'leave_to': leaveTo,
      'note': note,
    });
  }

  /// [action]: approve (with [payYear] / [payMonth]), reject or cancel.
  Future<LeaveSalaryRequest> leaveSalaryAction(int id, String action,
      {int? payYear, int? payMonth, String note = ''}) async {
    final res = await api.post('/core/payroll/leave-salary/$id/$action/', data: {
      if (payYear != null) 'pay_year': payYear,
      if (payMonth != null) 'pay_month': payMonth,
      if (note.isNotEmpty) 'note': note,
    });
    return LeaveSalaryRequest.fromJson(_map(res.data));
  }

  /// [status]: HELD, RELEASE_PENDING, RELEASED or '' for all.
  Future<List<SalaryHold>> listHolds([String status = '']) async => [
        for (final h in _list((await api.get('/core/payroll/holds/',
                queryParameters: status.isEmpty ? null : {'status': status}))
            .data))
          SalaryHold.fromJson(h),
      ];

  /// [action]: release or keep.
  Future<void> holdAction(int id, String action) async {
    await api.post('/core/payroll/holds/$id/$action/');
  }

  // ── Settings ──

  Future<PayrollSettings> getSettings() async =>
      PayrollSettings(_map((await api.get('/core/payroll/settings/')).data));

  /// Saves only the keys given (gratuity_rule: null restores the country default).
  Future<PayrollSettings> saveSettings(Map<String, dynamic> body) async =>
      PayrollSettings(_map((await api.put('/core/payroll/settings/', data: body)).data));

  Future<List<PayComponentFull>> listComponentsFull() async =>
      [for (final c in _list((await api.get('/core/payroll/components/')).data)) PayComponentFull(c)];

  Future<void> createComponent(Map<String, dynamic> body) async {
    await api.post('/core/payroll/components/', data: body);
  }

  Future<void> updateComponent(int id, Map<String, dynamic> body) async {
    await api.patch('/core/payroll/components/$id/', data: body);
  }

  Future<void> deleteComponent(int id) async {
    await api.delete('/core/payroll/components/$id/');
  }

  Future<List<SocialSchemeFull>> listSchemesFull() async =>
      [for (final s in _list((await api.get('/core/payroll/schemes/')).data)) SocialSchemeFull(s)];

  /// Adds the country's default schemes, switched off. Returns how many.
  Future<int> seedSchemes(String country) async =>
      _int(_map((await api.post('/core/payroll/schemes/', data: {'seed': country})).data)['added']);

  Future<void> createScheme(Map<String, dynamic> body) async {
    await api.post('/core/payroll/schemes/', data: body);
  }

  Future<void> updateScheme(int id, Map<String, dynamic> body) async {
    await api.patch('/core/payroll/schemes/$id/', data: body);
  }

  Future<void> deleteScheme(int id) async {
    await api.delete('/core/payroll/schemes/$id/');
  }

  Future<List<LeaveTypePay>> listLeaveTypes() async =>
      [for (final t in _list((await api.get('/core/payroll/leave-types/')).data)) LeaveTypePay.fromJson(t)];

  Future<void> updateLeaveType(LeaveTypePay t) async {
    await api.patch('/core/payroll/leave-types/', data: t.toJson());
  }

  Future<void> createTemplate(String name, List<SalaryLine> lines) async {
    await api.post('/core/payroll/templates/', data: {
      'name': name,
      'lines': [for (final l in lines) {'component_id': l.componentId, 'amount': l.amount}],
    });
  }

  Future<void> deleteTemplate(int id) async {
    await api.delete('/core/payroll/templates/$id/');
  }

  Future<void> createAccount(Map<String, dynamic> body) async {
    await api.post('/core/payroll/bank-accounts/', data: body);
  }

  Future<void> updateAccount(int id, Map<String, dynamic> body) async {
    await api.patch('/core/payroll/bank-accounts/$id/', data: body);
  }

  Future<void> deleteAccount(int id) async {
    await api.delete('/core/payroll/bank-accounts/$id/');
  }

  // ── Loans and advances ──

  /// [status]: ACTIVE, PAUSED, CLOSED or '' for all.
  Future<List<Loan>> listLoans([String status = '']) async => [
        for (final l in _list((await api.get('/core/payroll/loans/',
                queryParameters: status.isEmpty ? null : {'status': status}))
            .data))
          Loan.fromJson(l),
      ];

  Future<void> createLoan({
    required int employeeId,
    required String kind,
    required String amount,
    int? months,
    required int startYear,
    required int startMonth,
    String note = '',
  }) async {
    await api.post('/core/payroll/loans/', data: {
      'employee_id': employeeId,
      'kind': kind,
      'amount': amount,
      if (months != null) 'months': months,
      'start_year': startYear,
      'start_month': startMonth,
      'note': note,
    });
  }

  /// [action]: pause, resume or close.
  Future<void> loanAction(int id, String action, [String note = '']) async {
    await api.patch('/core/payroll/loans/$id/', data: {'action': action, 'note': note});
  }

  Future<void> deleteLoan(int id) async {
    await api.delete('/core/payroll/loans/$id/');
  }

  // ── Gratuity ──

  Future<GratuityReport> gratuity(String asOf) async {
    final j = _map((await api.get('/core/payroll/gratuity/', queryParameters: {'as_of': asOf})).data);
    return GratuityReport(
      asOf: _str(j['as_of']),
      currency: _str(j['currency']),
      total: _str(j['total']),
      rule: j['rule'] is Map ? GratuityRule.fromJson(_map(j['rule'])) : null,
      rows: [for (final r in _list(j['results'])) GratuityRow.fromJson(r)],
    );
  }

  // ── Final settlements ──

  Future<List<Settlement>> listSettlements() async =>
      [for (final s in _list((await api.get('/core/payroll/settlements/')).data)) Settlement(s)];

  Future<Settlement> createSettlement({
    required int employeeId,
    required String lastWorkingDay,
    required String reason,
    String leaveDays = '0',
  }) async =>
      Settlement(_map((await api.post('/core/payroll/settlements/', data: {
        'employee_id': employeeId,
        'last_working_day': lastWorkingDay,
        'reason': reason,
        'leave_days': leaveDays,
      }))
          .data));

  Future<Settlement> getSettlement(int id) async =>
      Settlement(_map((await api.get('/core/payroll/settlements/$id/')).data));

  Future<Settlement> updateSettlement(int id, Map<String, dynamic> body) async =>
      Settlement(_map((await api.patch('/core/payroll/settlements/$id/', data: body)).data));

  Future<void> deleteSettlement(int id) async {
    await api.delete('/core/payroll/settlements/$id/');
  }

  /// [action]: approve (with [deactivate]), reopen or mark_paid.
  Future<Settlement> settlementAction(int id, String action, {bool? deactivate}) async => Settlement(_map((await api
          .post('/core/payroll/settlements/$id/$action/', data: {if (deactivate != null) 'deactivate': deactivate}))
      .data));

  Future<void> downloadSettlement(int id) => downloadServerFile(
        '/core/payroll/settlements/$id/',
        fallbackName: 'final-settlement.pdf',
        queryParameters: {'file': 'pdf'},
      );

  // ── Reports ──

  Future<YearToDate> yearToDate(int year) async {
    final j = _map((await api.get('/core/payroll/reports/ytd/', queryParameters: {'year': year})).data);
    return YearToDate(
      months: [
        for (final m in _list(j['months']))
          (
            month: _int(m['month'], 1),
            employees: _int(m['employees']),
            gross: _str(m['gross']),
            deductions: _str(m['deductions']),
            net: _str(m['net']),
            employer: _str(m['employer']),
          ),
      ],
      employeeRows: j['rows'] is List ? (j['rows'] as List).length : 0,
    );
  }

  Future<void> downloadYearToDate(int year) => downloadServerFile(
        '/core/payroll/reports/ytd/',
        fallbackName: 'payroll-ytd-$year.xlsx',
        queryParameters: {'year': '$year', 'file': 'xlsx'},
      );

  Future<List<PriorPayrollRow>> listPrior(int year) async => [
        for (final r in _list((await api.get('/core/payroll/prior/', queryParameters: {'year': year})).data))
          PriorPayrollRow.fromJson(r),
      ];

  Future<void> downloadPriorTemplate() => downloadServerFile(
        '/core/payroll/prior/',
        fallbackName: 'prior-payroll-template.xlsx',
        queryParameters: {'file': 'template'},
      );

  Future<int> importPrior(String filePath, String fileName) async {
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(filePath, filename: fileName)});
    return _int(_map((await api.post('/core/payroll/prior/', data: form)).data)['saved']);
  }

  Future<void> deletePrior(int id) async {
    await api.delete('/core/payroll/prior/', queryParameters: {'id': id});
  }

  // ── Employees › Bulk Actions › Excel, and Bulk Salary ──

  /// [kind]: profile, login, edit, shifts or mobile. Sheet with everyone's current values.
  Future<void> downloadBulkSheet(String kind) =>
      downloadServerFile('/core/employees/bulk-sheet/$kind/', fallbackName: 'employees-$kind.xlsx');

  /// Uploads the edited sheet. Returns how many employees changed.
  Future<int> uploadBulkSheet(String kind, String filePath, String fileName) async {
    final form = FormData.fromMap({'file': await MultipartFile.fromFile(filePath, filename: fileName)});
    final data = (await api.post('/core/employees/bulk-sheet/$kind/', data: form)).data;
    announcePortalLogins(data);
    return _int(_map(data)['updated']);
  }

  /// New salaries for many employees from one date, in batches of 500.
  /// Returns (updated, waiting for approval).
  Future<(int, bool)> bulkSalary({
    required String effectiveFrom,
    String note = '',
    required List<({int employeeId, List<SalaryLine> lines})> rows,
  }) async {
    var updated = 0;
    var pending = false;
    for (var i = 0; i < rows.length; i += 500) {
      final end = i + 500 < rows.length ? i + 500 : rows.length;
      final j = _map((await api.post('/core/payroll/employees/bulk-salary/', data: {
        'effective_from': effectiveFrom,
        'note': note,
        'rows': [
          for (final r in rows.sublist(i, end))
            {
              'employee_id': r.employeeId,
              'lines': [for (final l in r.lines) {'component_id': l.componentId, 'amount': l.amount}],
            },
        ],
      }))
          .data);
      updated += _int(j['updated']);
      pending = pending || j['pending_approval'] == true;
    }
    return (updated, pending);
  }
}

final payrollService = PayrollService();
