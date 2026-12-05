// Employee documents (web services/payrollService.ts › documentService):
// passports, visas, IDs and so on, with expiry dates and an optional scan.
// HR and company admins manage them; employees see the ones shared with them.

import 'package:dio/dio.dart';

import 'package:hrm_app/api/api_client.dart';
import 'package:hrm_app/utils/file_share.dart';

const docTypes = <(String, String)>[
  ('PASSPORT', 'Passport'),
  ('VISA', 'Residence visa'),
  ('EMIRATES_ID', 'Emirates ID / national ID'),
  ('LABOUR_CARD', 'Labour card / work permit'),
  ('INSURANCE', 'Medical insurance'),
  ('LICENSE', 'Driving licence'),
  ('CONTRACT', 'Contract'),
  ('OTHER', 'Other'),
];

String _str(dynamic v) => v == null ? '' : '$v';
int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
String? _date(dynamic v) {
  final s = v == null ? '' : '$v';
  if (s.isEmpty) return null;
  return s.length >= 10 ? s.substring(0, 10) : s;
}

List<EmployeeDocument> _docs(dynamic data) => [
      for (final e in (data is List ? data : const []))
        if (e is Map) EmployeeDocument.fromJson(Map<String, dynamic>.from(e)),
    ];

class EmployeeDocument {
  const EmployeeDocument({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.docType,
    required this.typeLabel,
    required this.title,
    required this.number,
    required this.issueDate,
    required this.expiryDate,
    required this.daysLeft,
    required this.hasFile,
    required this.fileName,
    required this.visibleToEmployee,
    required this.note,
  });

  final int id;
  final int employeeId;
  final String employeeName;
  final String employeeCode;
  final String docType;
  final String typeLabel;
  final String title;
  final String number;

  /// yyyy-MM-dd
  final String? issueDate;
  final String? expiryDate;

  /// Days until it expires (negative once expired); null without an expiry date.
  final int? daysLeft;
  final bool hasFile;
  final String fileName;
  final bool visibleToEmployee;
  final String note;

  /// The title, or the type when there is no title.
  String get label => title.isNotEmpty ? title : typeLabel;

  factory EmployeeDocument.fromJson(Map<String, dynamic> j) => EmployeeDocument(
        id: _int(j['id']),
        employeeId: _int(j['employee_id']),
        employeeName: _str(j['employee_name']),
        employeeCode: _str(j['employee_code']),
        docType: _str(j['doc_type']),
        typeLabel: _str(j['type_label']),
        title: _str(j['title']),
        number: _str(j['number']),
        issueDate: _date(j['issue_date']),
        expiryDate: _date(j['expiry_date']),
        daysLeft: _intOrNull(j['days_left']),
        hasFile: j['has_file'] == true,
        fileName: _str(j['file_name']),
        visibleToEmployee: j['visible_to_employee'] != false,
        note: _str(j['note']),
      );
}

/// What HR fills in on the Add / Edit document form.
class DocumentInput {
  const DocumentInput({
    required this.docType,
    required this.title,
    required this.number,
    required this.issueDate,
    required this.expiryDate,
    required this.note,
    required this.visibleToEmployee,
    this.filePath,
    this.fileName,
  });

  final String docType;
  final String title;
  final String number;
  final String issueDate; // '' = none
  final String expiryDate; // '' = none
  final String note;
  final bool visibleToEmployee;

  /// A new scan picked on the phone (kept as is when null).
  final String? filePath;
  final String? fileName;

  Future<FormData> toForm() async => FormData.fromMap({
        'doc_type': docType,
        'title': title,
        'number': number,
        'issue_date': issueDate,
        'expiry_date': expiryDate,
        'note': note,
        'visible_to_employee': visibleToEmployee ? 'true' : 'false',
        if (filePath != null) 'file': await MultipartFile.fromFile(filePath!, filename: fileName),
      });
}

class DocumentService {
  /// One employee's documents (HR / admins).
  Future<List<EmployeeDocument>> list(int employeeId) async =>
      _docs((await api.get('/core/employees/$employeeId/documents/')).data);

  Future<void> create(int employeeId, DocumentInput input) async {
    await api.post('/core/employees/$employeeId/documents/', data: await input.toForm());
  }

  Future<void> update(int id, DocumentInput input) async {
    await api.patch('/core/documents/$id/', data: await input.toForm());
  }

  Future<void> remove(int id) async {
    await api.delete('/core/documents/$id/');
  }

  /// Opens the share sheet with the scan.
  Future<void> download(EmployeeDocument d) =>
      downloadServerFile('/core/documents/${d.id}/', fallbackName: d.fileName.isNotEmpty ? d.fileName : 'document');

  /// Expired, or expiring within [days] (0 = expired only), across your employees.
  Future<List<EmployeeDocument>> expiring({int days = 60}) async =>
      _docs((await api.get('/core/documents/expiring/', queryParameters: {'days': days})).data);

  /// The signed-in employee's own documents.
  Future<List<EmployeeDocument>> mine() async => _docs((await api.get('/core/portal/documents/')).data);

  Future<void> downloadMine(EmployeeDocument d) => downloadServerFile(
        '/core/portal/documents/',
        fallbackName: d.fileName.isNotEmpty ? d.fileName : 'document',
        queryParameters: {'id': '${d.id}'},
      );
}

final documentService = DocumentService();
