// Company assets (web services/assetService.ts, backend core/asset_views.py):
// phones, laptops, SIMs, vehicles, tools and so on. Who holds what, the
// hand-over history, damages, losses and repairs, and the cost recovered
// through payroll. Employees see what was handed over to them.

import 'package:hrm_app/api/api_client.dart';

String _str(dynamic v) => v == null ? '' : '$v';
String? _strOrNull(dynamic v) => (v == null || '$v'.isEmpty) ? null : '$v';
int _int(dynamic v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
int? _intOrNull(dynamic v) => v == null ? null : (v is num ? v.round() : int.tryParse('$v'));
Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : const [];

const assetCategories = <(String, String)>[
  ('MOBILE', 'Mobile phone'),
  ('LAPTOP', 'Laptop / computer'),
  ('SIM', 'SIM card'),
  ('VEHICLE', 'Vehicle'),
  ('TOOLS', 'Tools / equipment'),
  ('ACCESS', 'Access card / keys'),
  ('UNIFORM', 'Uniform / PPE'),
  ('OTHER', 'Other'),
];

const assetConditions = <(String, String)>[
  ('NEW', 'New'),
  ('GOOD', 'Good'),
  ('FAIR', 'Fair'),
  ('POOR', 'Poor'),
  ('DAMAGED', 'Damaged'),
];

const assetStatuses = <(String, String)>[
  ('AVAILABLE', 'Available'),
  ('ASSIGNED', 'Assigned'),
  ('IN_REPAIR', 'In repair'),
  ('LOST', 'Lost'),
  ('RETIRED', 'Retired'),
];

/// An employee as an asset shows them: id, name, code.
class EmpBrief {
  const EmpBrief({required this.id, required this.name, required this.employeeCode});

  final int id;
  final String name;
  final String employeeCode;

  static EmpBrief? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return EmpBrief(id: _int(j['id']), name: _str(j['name']), employeeCode: _str(j['employee_code']));
  }
}

class AssetHandOver {
  const AssetHandOver({
    required this.id,
    required this.employee,
    required this.assignedOn,
    required this.conditionOut,
    required this.note,
    required this.returnedOn,
    required this.conditionIn,
    required this.returnNote,
  });

  final int id;
  final EmpBrief? employee;
  final String assignedOn;
  final String conditionOut;
  final String note;
  final String? returnedOn;
  final String conditionIn;
  final String returnNote;

  factory AssetHandOver.fromJson(Map<String, dynamic> j) => AssetHandOver(
        id: _int(j['id']),
        employee: EmpBrief.fromJson(j['employee']),
        assignedOn: _str(j['assigned_on']),
        conditionOut: _str(j['condition_out']),
        note: _str(j['note']),
        returnedOn: _strOrNull(j['returned_on']),
        conditionIn: _str(j['condition_in']),
        returnNote: _str(j['return_note']),
      );
}

class AssetIncident {
  const AssetIncident({
    required this.id,
    required this.kind,
    required this.kindDisplay,
    required this.date,
    required this.description,
    required this.cost,
    required this.employee,
    required this.recovery,
  });

  final int id;

  /// DAMAGE, LOSS or REPAIR
  final String kind;
  final String kindDisplay;
  final String date;
  final String description;
  final String cost;
  final EmpBrief? employee;

  /// Payroll recovery: amount, installment, start year / month, status.
  final ({String amount, String installment, int startYear, int startMonth, String status})? recovery;

  factory AssetIncident.fromJson(Map<String, dynamic> j) {
    final r = j['recovery'] is Map ? _map(j['recovery']) : null;
    return AssetIncident(
      id: _int(j['id']),
      kind: _str(j['kind']),
      kindDisplay: _str(j['kind_display']),
      date: _str(j['date']),
      description: _str(j['description']),
      cost: _str(j['cost']),
      employee: EmpBrief.fromJson(j['employee']),
      recovery: r == null
          ? null
          : (
              amount: _str(r['amount']),
              installment: _str(r['installment']),
              startYear: _int(r['start_year']),
              startMonth: _int(r['start_month']),
              status: _str(r['status']),
            ),
    );
  }
}

class Asset {
  const Asset({
    required this.id,
    required this.name,
    required this.category,
    required this.categoryDisplay,
    required this.assetTag,
    required this.serialNumber,
    required this.brandModel,
    required this.purchaseDate,
    required this.purchaseCost,
    required this.status,
    required this.statusDisplay,
    required this.condition,
    required this.conditionDisplay,
    required this.branchId,
    required this.branchName,
    required this.holder,
    required this.notes,
    required this.assignments,
    required this.incidents,
  });

  final int id;
  final String name;
  final String category;
  final String categoryDisplay;
  final String assetTag;
  final String serialNumber;
  final String brandModel;
  final String? purchaseDate;
  final String? purchaseCost;

  /// AVAILABLE, ASSIGNED, IN_REPAIR, LOST or RETIRED
  final String status;
  final String statusDisplay;
  final String condition;
  final String conditionDisplay;
  final int? branchId;
  final String branchName;
  final EmpBrief? holder;
  final String notes;

  /// Only when one asset is opened.
  final List<AssetHandOver> assignments;
  final List<AssetIncident> incidents;

  factory Asset.fromJson(Map<String, dynamic> j) => Asset(
        id: _int(j['id']),
        name: _str(j['name']),
        category: _str(j['category']),
        categoryDisplay: _str(j['category_display']),
        assetTag: _str(j['asset_tag']),
        serialNumber: _str(j['serial_number']),
        brandModel: _str(j['brand_model']),
        purchaseDate: _strOrNull(j['purchase_date']),
        purchaseCost: _strOrNull(j['purchase_cost']),
        status: _str(j['status']),
        statusDisplay: _str(j['status_display']),
        condition: _str(j['condition']),
        conditionDisplay: _str(j['condition_display']),
        branchId: _intOrNull(j['branch_id']),
        branchName: _str(j['branch_name']),
        holder: EmpBrief.fromJson(j['holder']),
        notes: _str(j['notes']),
        assignments: [for (final a in _list(j['assignments'])) AssetHandOver.fromJson(a)],
        incidents: [for (final i in _list(j['incidents'])) AssetIncident.fromJson(i)],
      );
}

class AssetList {
  const AssetList({required this.count, required this.results, required this.counts, required this.canRecover});

  final int count;
  final List<Asset> results;

  /// How many assets per status.
  final Map<String, int> counts;

  /// The user may recover a cost through payroll (payroll access).
  final bool canRecover;
}

/// An asset handed over to the signed-in employee.
class MyAsset {
  const MyAsset({
    required this.assetId,
    required this.name,
    required this.category,
    required this.assetTag,
    required this.serialNumber,
    required this.brandModel,
    required this.assignedOn,
    required this.conditionOut,
    required this.returnedOn,
  });

  final int assetId;
  final String name;
  final String category;
  final String assetTag;
  final String serialNumber;
  final String brandModel;
  final String assignedOn;
  final String conditionOut;
  final String? returnedOn;

  factory MyAsset.fromJson(Map<String, dynamic> j) => MyAsset(
        assetId: _int(j['asset_id']),
        name: _str(j['name']),
        category: _str(j['category']),
        assetTag: _str(j['asset_tag']),
        serialNumber: _str(j['serial_number']),
        brandModel: _str(j['brand_model']),
        assignedOn: _str(j['assigned_on']),
        conditionOut: _str(j['condition_out']),
        returnedOn: _strOrNull(j['returned_on']),
      );
}

class AssetService {
  /// [status]: one of [assetStatuses], or '' for all.
  Future<AssetList> list({String status = '', String q = '', int page = 1, int pageSize = 25}) async {
    final res = await api.get('/core/assets/', queryParameters: {
      if (status.isNotEmpty) 'status': status,
      if (q.isNotEmpty) 'q': q,
      'page': page,
      'page_size': pageSize,
    });
    final j = _map(res.data);
    final results = [for (final a in _list(j['results'])) Asset.fromJson(a)];
    return AssetList(
      count: j['count'] == null ? results.length : _int(j['count']),
      results: results,
      counts: {for (final e in _map(j['counts']).entries) e.key: _int(e.value)},
      canRecover: j['can_recover'] == true,
    );
  }

  Future<Asset> get(int id) async => Asset.fromJson(_map((await api.get('/core/assets/$id/')).data));

  Future<Asset> create(Map<String, dynamic> body) async =>
      Asset.fromJson(_map((await api.post('/core/assets/', data: body)).data));

  Future<Asset> update(int id, Map<String, dynamic> body) async =>
      Asset.fromJson(_map((await api.patch('/core/assets/$id/', data: body)).data));

  Future<void> remove(int id) async {
    await api.delete('/core/assets/$id/');
  }

  Future<Asset> assign(int id,
          {required int employeeId, required String assignedOn, required String condition, String note = ''}) async =>
      Asset.fromJson(_map((await api.post('/core/assets/$id/assign/', data: {
        'employee_id': employeeId,
        'assigned_on': assignedOn,
        'condition': condition,
        'note': note,
      }))
          .data));

  /// [status] after the return: AVAILABLE or IN_REPAIR.
  Future<Asset> giveBack(int id,
          {required String returnedOn, required String condition, String note = '', String status = 'AVAILABLE'}) async =>
      Asset.fromJson(_map((await api.post('/core/assets/$id/return/', data: {
        'returned_on': returnedOn,
        'condition': condition,
        'note': note,
        'status': status,
      }))
          .data));

  /// A damage, loss or repair. With [recover], the cost is taken from the employee's salary.
  Future<Asset> incident(
    int id, {
    required String kind,
    required String date,
    required String description,
    required String cost,
    int? employeeId,
    ({String amount, int months, int startYear, int startMonth})? recover,
  }) async =>
      Asset.fromJson(_map((await api.post('/core/assets/$id/incidents/', data: {
        'kind': kind,
        'date': date,
        'description': description,
        'cost': cost,
        'employee_id': employeeId,
        'recover': recover == null
            ? null
            : {
                'amount': recover.amount,
                'months': recover.months,
                'start_year': recover.startYear,
                'start_month': recover.startMonth,
              },
      }))
          .data));

  Future<List<MyAsset>> mine() async =>
      [for (final a in _list((await api.get('/core/portal/assets/')).data)) MyAsset.fromJson(a)];
}

final assetService = AssetService();
