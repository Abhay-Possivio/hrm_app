// Port of features/admin/assets/AssetsPage.tsx (/admin/assets, People › Assets):
// company property, who holds it, the hand-over history, and damages or
// losses, which can be recovered from the employee's salary.
//
// Compact layout: one-line header (icon · Assets · subtitle · Add asset) · one card with status tabs and
// counts | search, then a table on wide screens (Asset · Serial · Held by · Condition · Status) or
// two/three-line rows on phones. Detail and form sheets keep every field, with tighter padding.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/asset_service.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart' show amountOf, fmtMoney, monthLabel;
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 25;
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PayColors.gray500);

/// Status → (background, text, border)
const _statusStyle = <String, (Color, Color, Color)>{
  'AVAILABLE': (PayColors.emerald50, PayColors.emerald700, PayColors.emerald100),
  'ASSIGNED': (PayColors.indigo50, PayColors.indigo700, PayColors.indigo200),
  'IN_REPAIR': (PayColors.amber50, PayColors.amber700, PayColors.amber200),
  'LOST': (PayColors.red50, PayColors.red700, PayColors.red200),
  'RETIRED': (PayColors.gray100, PayColors.gray500, PayColors.gray200),
};

Widget _statusBadge(Asset a) {
  final (bg, fg, border) = _statusStyle[a.status] ?? (PayColors.gray100, PayColors.gray600, PayColors.gray200);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: border)),
    child: Text(a.statusDisplay, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: fg)),
  );
}

class AssetsPage extends StatefulWidget {
  const AssetsPage({super.key});

  @override
  State<AssetsPage> createState() => _AssetsPageState();
}

class _AssetsPageState extends State<AssetsPage> {
  String _tab = '';
  String _query = '';
  int _page = 1;
  AssetList? _data;
  bool _loading = true;
  int _loadId = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final d = await assetService.list(status: _tab, q: _query, page: _page, pageSize: _pageSize);
      if (mounted && id == _loadId) setState(() => _data = d);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load assets'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
    });
    _load();
  }

  Future<void> _edit(Asset? asset) async {
    final saved = await showPaySheet<Asset>(
      context,
      title: asset == null ? 'Add asset' : 'Edit asset',
      builder: (context) => _AssetFormBody(asset: asset),
    );
    if (saved == null || !mounted) return;
    _load();
    _open(saved);
  }

  Future<void> _open(Asset a) async {
    Asset full;
    try {
      full = await assetService.get(a.id);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not open'), error: true);
      return;
    }
    if (!mounted) return;
    final edit = await showPaySheet<Asset>(
      context,
      title: full.name,
      builder: (context) => _AssetDetailBody(
        asset: full,
        canRecover: _data?.canRecover ?? false,
        onChanged: _load,
      ),
    );
    if (edit != null && mounted) _edit(edit);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final total = data?.counts.values.fold<int>(0, (s, n) => s + n) ?? 0;
    final rows = data?.results ?? const <Asset>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final wide = constraints.maxWidth >= 900;
          final tabs = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (id, label) in [('', 'All'), ...assetStatuses]) ...[
                  _Tab(
                    label: data == null ? label : '$label ${id.isEmpty ? total : data.counts[id] ?? 0}',
                    selected: _tab == id,
                    onTap: () {
                      if (_tab != id) _filter(() => _tab = id);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          );
          final search = SizedBox(
            width: phone ? double.infinity : 280,
            child: TextField(
              onChanged: (text) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () {
                  if (text.trim() != _query) _filter(() => _query = text.trim());
                });
              },
              style: const TextStyle(fontSize: 13, color: PayColors.gray900),
              decoration: fieldDecoration(
                hint: 'Name, asset no., serial, holder...',
                prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
              ).copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
            ),
          );
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: PayColors.indigo50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PayColors.indigo100),
                    ),
                    child: const Icon(Icons.inventory_2_outlined, size: 18, color: PayColors.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Assets',
                              style: TextStyle(
                                  fontSize: phone ? 17 : 19,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: PayColors.gray900)),
                        ),
                        const Text(
                          'Company property, who holds it, and damages or losses — recoverable through payroll.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  payButton(phone ? 'Add' : 'Add asset', icon: Icons.add, onPressed: () => _edit(null)),
                ],
              ),
              const SizedBox(height: 12),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: phone
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [SizedBox(height: 30, child: tabs), const SizedBox(height: 8), search],
                          )
                        : Row(children: [Expanded(child: SizedBox(height: 30, child: tabs)), const SizedBox(width: 8), search]),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    const Divider(height: 1, thickness: 1, color: PayColors.gray100),
                  if (wide && rows.isNotEmpty)
                    Container(
                      color: PayColors.gray50,
                      padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                      child: const Row(
                        children: [
                          Expanded(flex: 4, child: Text('Asset', style: _head)),
                          Expanded(flex: 3, child: Text('Serial', style: _head)),
                          Expanded(flex: 4, child: Text('Held by', style: _head)),
                          SizedBox(width: 90, child: Text('Condition', style: _head)),
                          SizedBox(width: 100, child: Text('Status', style: _head)),
                          SizedBox(width: 20),
                        ],
                      ),
                    ),
                  DividedList(
                    empty: _loading ? 'Loading...' : 'No assets here yet.',
                    children: [for (final a in rows) _row(a, wide)],
                  ),
                ],
              ),
              if ((data?.count ?? 0) > _pageSize)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PaginationBar(
                    page: _page,
                    total: data!.count,
                    pageSize: _pageSize,
                    onPage: (p) {
                      setState(() => _page = p);
                      _load();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(Asset a, bool wide) {
    final meta = [a.categoryDisplay, if (a.assetTag.isNotEmpty) a.assetTag, a.branchName].join(' · ');
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
      ],
    );
    final condition = Text(
      a.conditionDisplay,
      style: TextStyle(
        fontSize: 12,
        color: a.condition == 'DAMAGED' ? PayColors.red600 : PayColors.gray600,
        fontWeight: a.condition == 'DAMAGED' ? FontWeight.w600 : FontWeight.w400,
      ),
    );
    final holder = a.holder == null
        ? const Text('—', style: TextStyle(fontSize: 12, color: PayColors.gray400))
        : Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12),
              children: [
                TextSpan(
                  text: a.holder!.name,
                  style: const TextStyle(fontWeight: FontWeight.w600, color: PayColors.gray900),
                ),
                TextSpan(text: ' #${a.holder!.employeeCode}', style: const TextStyle(color: PayColors.gray500)),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    if (wide) {
      return InkWell(
        onTap: () => _open(a),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          child: Row(
            children: [
              Expanded(flex: 4, child: name),
              Expanded(
                flex: 3,
                child: Text(a.serialNumber.isEmpty ? '—' : a.serialNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: PayColors.gray600)),
              ),
              Expanded(flex: 4, child: holder),
              SizedBox(width: 90, child: condition),
              SizedBox(width: 100, child: Align(alignment: Alignment.centerLeft, child: _statusBadge(a))),
              const SizedBox(width: 20, child: Icon(Icons.chevron_right, size: 18, color: PayColors.gray300)),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => _open(a),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: name),
                      const SizedBox(width: 6),
                      _statusBadge(a),
                    ],
                  ),
                  if (a.serialNumber.isNotEmpty)
                    Text(a.serialNumber,
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray600)),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 12),
                      children: [
                        if (a.holder != null) ...[
                          const TextSpan(text: 'Held by ', style: TextStyle(color: PayColors.gray500)),
                          TextSpan(
                            text: a.holder!.name,
                            style: const TextStyle(fontWeight: FontWeight.w600, color: PayColors.gray900),
                          ),
                          TextSpan(text: ' #${a.holder!.employeeCode} · ', style: const TextStyle(color: PayColors.gray500)),
                        ],
                        TextSpan(
                          text: a.conditionDisplay,
                          style: TextStyle(
                            color: a.condition == 'DAMAGED' ? PayColors.red600 : PayColors.gray600,
                            fontWeight: a.condition == 'DAMAGED' ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: PayColors.gray300),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? PayColors.gray900 : PayColors.gray200),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? PayColors.gray900 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? Colors.white : PayColors.gray600)),
          ),
        ),
      ),
    );
  }
}

// ── Add / edit ──────────────────────────────────────────────────────────────

class _AssetFormBody extends StatefulWidget {
  const _AssetFormBody({required this.asset});

  final Asset? asset;

  @override
  State<_AssetFormBody> createState() => _AssetFormBodyState();
}

class _AssetFormBodyState extends State<_AssetFormBody> {
  late final _name = TextEditingController(text: widget.asset?.name ?? '');
  late final _tag = TextEditingController(text: widget.asset?.assetTag ?? '');
  late final _serial = TextEditingController(text: widget.asset?.serialNumber ?? '');
  late final _brand = TextEditingController(text: widget.asset?.brandModel ?? '');
  late final _cost = TextEditingController(text: widget.asset?.purchaseCost ?? '');
  late final _notes = TextEditingController(text: widget.asset?.notes ?? '');
  late String _category = widget.asset?.category ?? 'MOBILE';
  late String _condition = widget.asset?.condition ?? 'NEW';
  late String _purchaseDate = widget.asset?.purchaseDate ?? '';
  late int? _branchId = widget.asset?.branchId;
  List<Branch> _branches = const [];
  bool _saving = false;

  late final bool _isAdmin =
      Provider.of<AuthStore>(context, listen: false).user?['is_company_admin'] == true;

  @override
  void initState() {
    super.initState();
    branchService.fetchBranches().then((b) {
      if (!mounted) return;
      setState(() {
        _branches = b;
        if (widget.asset == null && !_isAdmin && b.isNotEmpty) _branchId ??= b.first.id;
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_name, _tag, _serial, _brand, _cost, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showToast(context, 'Enter the asset name', error: true);
      return;
    }
    final body = {
      'name': _name.text.trim(),
      'category': _category,
      'asset_tag': _tag.text.trim(),
      'serial_number': _serial.text.trim(),
      'brand_model': _brand.text.trim(),
      'purchase_date': _purchaseDate.isEmpty ? null : _purchaseDate,
      'purchase_cost': _cost.text.trim().isEmpty ? null : _cost.text.trim(),
      'condition': _condition,
      'notes': _notes.text.trim(),
      'branch_id': _branchId,
    };
    setState(() => _saving = true);
    try {
      final a = widget.asset == null
          ? await assetService.create(body)
          : await assetService.update(widget.asset!.id, body);
      if (!mounted) return;
      showToast(context, widget.asset == null ? 'Asset added' : 'Asset saved');
      Navigator.pop(context, a);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            children: [
              LabeledTextField(label: 'Name *', controller: _name, maxLength: 120, hint: 'e.g. iPhone 15 – Sales'),
              gap,
              LabeledSelect<String>(
                label: 'Category',
                value: _category,
                options: assetCategories,
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
              gap,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: LabeledTextField(label: 'Asset number', controller: _tag, maxLength: 50, hint: 'e.g. PH-0012')),
                  const SizedBox(width: 10),
                  Expanded(child: LabeledTextField(label: 'Serial / IMEI / plate', controller: _serial, maxLength: 100)),
                ],
              ),
              gap,
              LabeledTextField(label: 'Brand / model', controller: _brand, maxLength: 120),
              gap,
              LabeledSelect<int?>(
                label: 'Branch',
                value: _branchId,
                hint: _isAdmin ? 'Company-wide' : 'Choose a branch',
                options: [
                  if (_isAdmin) (null, 'Company-wide'),
                  for (final b in _branches) (b.id, b.name),
                ],
                onChanged: (v) => setState(() => _branchId = v),
              ),
              gap,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DateField(
                      label: 'Purchase date',
                      value: _purchaseDate,
                      onChanged: (v) => setState(() => _purchaseDate = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LabeledTextField(
                      label: 'Purchase cost',
                      controller: _cost,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              gap,
              LabeledSelect<String>(
                label: 'Condition',
                value: _condition,
                options: assetConditions,
                onChanged: (v) => setState(() => _condition = v ?? _condition),
              ),
              gap,
              FieldLabel(
                label: 'Notes',
                child: TextField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 2000,
                  style: const TextStyle(fontSize: 14),
                  decoration: fieldDecoration().copyWith(counterText: ''),
                ),
              ),
            ],
          ),
        ),
        SheetActions(label: 'Save', busy: _saving, onPressed: _save),
      ],
    );
  }
}

// ── One asset ───────────────────────────────────────────────────────────────

/// Pops with the asset when Edit is pressed (the page opens the form).
class _AssetDetailBody extends StatefulWidget {
  const _AssetDetailBody({required this.asset, required this.canRecover, required this.onChanged});

  final Asset asset;
  final bool canRecover;
  final VoidCallback onChanged;

  @override
  State<_AssetDetailBody> createState() => _AssetDetailBodyState();
}

class _AssetDetailBodyState extends State<_AssetDetailBody> {
  late Asset _a = widget.asset;

  /// assign, return or incident
  String? _action;
  bool _busy = false;

  void _changed(Asset a) {
    setState(() {
      _a = a;
      _action = null;
    });
    widget.onChanged();
  }

  Future<void> _setStatus(String status) async {
    setState(() => _busy = true);
    try {
      _changed(await assetService.update(_a.id, {'status': status}));
      if (mounted) showToast(context, 'Status changed');
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not change the status'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Delete ${_a.name}? This cannot be undone.', confirm: 'Delete', danger: true)) return;
    try {
      await assetService.remove(_a.id);
      if (!mounted) return;
      showToast(context, 'Asset deleted');
      widget.onChanged();
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    final facts = [
      ('Asset no.', a.assetTag.isEmpty ? '—' : a.assetTag),
      ('Serial / IMEI', a.serialNumber.isEmpty ? '—' : a.serialNumber),
      ('Brand / model', a.brandModel.isEmpty ? '—' : a.brandModel),
      ('Condition', a.conditionDisplay),
      ('Purchased', fmtDay(a.purchaseDate)),
      ('Cost', a.purchaseCost == null ? '—' : fmtMoney(a.purchaseCost)),
    ];
    Widget action(String label, VoidCallback? onTap, {IconData? icon, bool primary = false, bool danger = false}) {
      if (primary) return payButton(label, icon: icon, onPressed: _busy ? null : onTap);
      return payButton(label,
          icon: icon, outlined: true, foreground: danger ? PayColors.red600 : null, onPressed: _busy ? null : onTap);
    }

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _statusBadge(a),
            Text('${a.categoryDisplay} · ${a.branchName}', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (k, v) in facts)
                SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.toUpperCase(),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: PayColors.gray500)),
                      Text(v, style: const TextStyle(fontSize: 14, color: PayColors.gray900)),
                    ],
                  ),
                ),
            ],
          );
        }),
        if (a.holder != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PayColors.indigo50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PayColors.indigo100),
            ),
            child: Text.rich(
              TextSpan(
                text: 'Held by ',
                style: const TextStyle(fontSize: 13.5, color: PayColors.indigo900),
                children: [
                  TextSpan(text: a.holder!.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' #${a.holder!.employeeCode}'),
                ],
              ),
            ),
          ),
        ],
        if (a.notes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(a.notes, style: const TextStyle(fontSize: 13.5, color: PayColors.gray600)),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (a.status == 'AVAILABLE')
              action('Assign', () => setState(() => _action = 'assign'), icon: Icons.person_add_alt_1_outlined, primary: true),
            if (a.status == 'ASSIGNED')
              action('Record return', () => setState(() => _action = 'return'), icon: Icons.undo, primary: true),
            if (a.status != 'RETIRED' && a.status != 'LOST')
              action('Damage / loss', () => setState(() => _action = 'incident'), icon: Icons.warning_amber_rounded, danger: true),
            if (a.status == 'IN_REPAIR') action('Repair done — available', () => _setStatus('AVAILABLE')),
            if (a.status == 'AVAILABLE') action('Send to repair', () => _setStatus('IN_REPAIR')),
            if (a.status == 'AVAILABLE' || a.status == 'IN_REPAIR' || a.status == 'LOST')
              action('Retire', () => _setStatus('RETIRED')),
            if (a.status == 'RETIRED') action('Bring back', () => _setStatus('AVAILABLE')),
            action('Edit', () => Navigator.pop(context, a), icon: Icons.edit_outlined),
            if (a.assignments.isEmpty && a.incidents.isEmpty) action('Delete', _delete, icon: Icons.delete_outline, danger: true),
          ],
        ),
        if (_action != null) ...[
          const SizedBox(height: 14),
          switch (_action) {
            'assign' => _AssignForm(asset: a, onDone: _changed, onCancel: () => setState(() => _action = null)),
            'return' => _ReturnForm(asset: a, onDone: _changed, onCancel: () => setState(() => _action = null)),
            _ => _IncidentForm(
                asset: a,
                canRecover: widget.canRecover,
                onDone: _changed,
                onCancel: () => setState(() => _action = null),
              ),
          },
        ],
        if (a.incidents.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Text('Damages, losses and repairs',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
          const SizedBox(height: 8),
          for (final i in a.incidents)
            _HistoryBox(children: [
              Text(
                '${i.kindDisplay} · ${fmtDay(i.date)}${amountOf(i.cost) > 0 ? ' · ${fmtMoney(i.cost)}' : ''}',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: PayColors.gray900),
              ),
              Text(i.description, style: const TextStyle(fontSize: 13, color: PayColors.gray600)),
              if (i.employee != null)
                Text('Employee: ${i.employee!.name}', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
              if (i.recovery != null)
                Text(
                  'Recovering ${fmtMoney(i.recovery!.amount)} through payroll (${fmtMoney(i.recovery!.installment)}/month '
                  'from ${monthLabel(i.recovery!.startYear, i.recovery!.startMonth)}) — ${i.recovery!.status.toLowerCase()}',
                  style: const TextStyle(fontSize: 12, color: PayColors.red700),
                ),
            ]),
        ],
        const SizedBox(height: 18),
        const Text('Hand-over history', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        const SizedBox(height: 8),
        if (a.assignments.isEmpty)
          const Text('Never handed out.', style: TextStyle(fontSize: 13.5, color: PayColors.gray400))
        else
          for (final x in a.assignments)
            _HistoryBox(children: [
              Text.rich(
                TextSpan(
                  text: x.employee?.name ?? 'Employee',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900),
                  children: [
                    if (x.employee != null)
                      TextSpan(
                        text: '  #${x.employee!.employeeCode}',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w400, fontFamily: 'monospace', color: PayColors.gray500),
                      ),
                  ],
                ),
              ),
              Text(
                '${fmtDay(x.assignedOn)} (${x.conditionOut.toLowerCase()}) → '
                '${x.returnedOn != null ? '${fmtDay(x.returnedOn)}${x.conditionIn.isNotEmpty ? ' (${x.conditionIn.toLowerCase()})' : ''}' : 'still holding'}',
                style: const TextStyle(fontSize: 12, color: PayColors.gray600),
              ),
              if (x.note.isNotEmpty || x.returnNote.isNotEmpty)
                Text([x.note, x.returnNote].where((s) => s.isNotEmpty).join(' · '),
                    style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
            ]),
      ],
    );
  }
}

class _HistoryBox extends StatelessWidget {
  const _HistoryBox({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: PayColors.gray100)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: children),
    );
  }
}

/// The grey box an action form sits in, with Cancel and Save.
class _FormBox extends StatelessWidget {
  const _FormBox({
    required this.title,
    required this.children,
    required this.onCancel,
    required this.onSave,
    required this.saving,
    this.danger = false,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onCancel;
  final VoidCallback onSave;
  final bool saving;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PayColors.gray50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PayColors.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
          const SizedBox(height: 10),
          ...children,
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: PayColors.gray600),
                onPressed: onCancel,
                child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              payButton('Save', busy: saving, color: danger ? PayColors.red600 : PayColors.indigo600, onPressed: onSave),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssignForm extends StatefulWidget {
  const _AssignForm({required this.asset, required this.onDone, required this.onCancel});

  final Asset asset;
  final ValueChanged<Asset> onDone;
  final VoidCallback onCancel;

  @override
  State<_AssignForm> createState() => _AssignFormState();
}

class _AssignFormState extends State<_AssignForm> {
  Employee? _employee;
  String _on = dateKey(DateTime.now());
  late String _condition = widget.asset.condition;
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final emp = _employee;
    if (emp == null) {
      showToast(context, 'Choose the employee', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final a = await assetService.assign(widget.asset.id,
          employeeId: emp.id, assignedOn: _on, condition: _condition, note: _note.text.trim());
      if (!mounted) return;
      showToast(context, 'Assigned to ${emp.name}');
      widget.onDone(a);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not assign'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormBox(
      title: 'Hand over to an employee',
      onCancel: widget.onCancel,
      onSave: _save,
      saving: _saving,
      children: [
        FieldLabel(label: 'Employee', child: EmployeePicker(value: _employee, onChanged: (e) => setState(() => _employee = e))),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PastDateField(label: 'Hand-over date', value: _on, onChanged: (v) => setState(() => _on = v)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledSelect<String>(
                label: 'Condition',
                value: _condition,
                options: assetConditions,
                onChanged: (v) => setState(() => _condition = v ?? _condition),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. with charger and cover'),
      ],
    );
  }
}

class _ReturnForm extends StatefulWidget {
  const _ReturnForm({required this.asset, required this.onDone, required this.onCancel});

  final Asset asset;
  final ValueChanged<Asset> onDone;
  final VoidCallback onCancel;

  @override
  State<_ReturnForm> createState() => _ReturnFormState();
}

class _ReturnFormState extends State<_ReturnForm> {
  String _on = dateKey(DateTime.now());
  late String _condition = widget.asset.condition;
  String _next = 'AVAILABLE';
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final a = await assetService.giveBack(widget.asset.id,
          returnedOn: _on, condition: _condition, note: _note.text.trim(), status: _next);
      if (!mounted) return;
      showToast(context, 'Return recorded');
      widget.onDone(a);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not record the return'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormBox(
      title: 'Return from ${widget.asset.holder?.name ?? 'employee'}',
      onCancel: widget.onCancel,
      onSave: _save,
      saving: _saving,
      children: [
        _PastDateField(label: 'Return date', value: _on, onChanged: (v) => setState(() => _on = v)),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledSelect<String>(
                label: 'Condition',
                value: _condition,
                options: assetConditions,
                onChanged: (v) => setState(() => _condition = v ?? _condition),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledSelect<String>(
                label: 'Then',
                value: _next,
                options: const [('AVAILABLE', 'Available again'), ('IN_REPAIR', 'Send to repair')],
                onChanged: (v) => setState(() => _next = v ?? _next),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255),
      ],
    );
  }
}

class _IncidentForm extends StatefulWidget {
  const _IncidentForm({required this.asset, required this.canRecover, required this.onDone, required this.onCancel});

  final Asset asset;
  final bool canRecover;
  final ValueChanged<Asset> onDone;
  final VoidCallback onCancel;

  @override
  State<_IncidentForm> createState() => _IncidentFormState();
}

class _IncidentFormState extends State<_IncidentForm> {
  String _kind = 'DAMAGE';
  String _on = dateKey(DateTime.now());
  final _description = TextEditingController();
  final _cost = TextEditingController();
  late Employee? _employee = widget.asset.holder == null
      ? null
      : Employee.fromJson({
          'id': widget.asset.holder!.id,
          'name': widget.asset.holder!.name,
          'employee_code': widget.asset.holder!.employeeCode,
        });
  bool _recover = false;
  final _amount = TextEditingController();
  final _months = TextEditingController(text: '1');
  String _start = monthKey(DateTime.now());
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_description, _cost, _amount, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_description.text.trim().isEmpty) {
      showToast(context, 'Describe what happened', error: true);
      return;
    }
    if (_recover && (_employee == null || !(amountOf(_amount.text) > 0))) {
      showToast(context, 'Choose the employee and the amount to recover', error: true);
      return;
    }
    final parts = _start.split('-');
    setState(() => _saving = true);
    try {
      final a = await assetService.incident(
        widget.asset.id,
        kind: _kind,
        date: _on,
        description: _description.text.trim(),
        cost: _cost.text.trim().isEmpty ? '0' : _cost.text.trim(),
        employeeId: _employee?.id,
        recover: _recover
            ? (
                amount: _amount.text.trim(),
                months: int.tryParse(_months.text.trim()) ?? 1,
                startYear: int.parse(parts[0]),
                startMonth: int.parse(parts[1]),
              )
            : null,
      );
      if (!mounted) return;
      showToast(context, _recover ? 'Recorded — the deduction is added to payroll' : 'Recorded');
      widget.onDone(a);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final months = int.tryParse(_months.text.trim()) ?? 0;
    final perMonth = _recover && amountOf(_amount.text) > 0 && months > 0 ? amountOf(_amount.text) / months : 0.0;
    Widget kindButton(String value, String label) {
      final selected = _kind == value;
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? PayColors.red200 : PayColors.gray200),
      );
      return Expanded(
        child: Material(
          color: selected ? PayColors.red50 : Colors.white,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: () => setState(() => _kind = value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600, color: selected ? PayColors.red700 : PayColors.gray600)),
            ),
          ),
        ),
      );
    }

    return _FormBox(
      title: 'Record damage, loss or repair',
      onCancel: widget.onCancel,
      onSave: _save,
      saving: _saving,
      danger: true,
      children: [
        Row(
          children: [
            kindButton('DAMAGE', 'Damage'),
            const SizedBox(width: 6),
            kindButton('LOSS', 'Loss'),
            const SizedBox(width: 6),
            kindButton('REPAIR', 'Repair / service'),
          ],
        ),
        if (_kind == 'LOSS')
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('The asset will be marked Lost and the current hand-over ended.',
                style: TextStyle(fontSize: 12, color: PayColors.red700)),
          ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _PastDateField(label: 'Date', value: _on, onChanged: (v) => setState(() => _on = v))),
            const SizedBox(width: 10),
            Expanded(
              child: LabeledTextField(
                label: 'Cost (repair / replacement)',
                controller: _cost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FieldLabel(
          label: 'What happened *',
          child: TextField(
            controller: _description,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            style: const TextStyle(fontSize: 14),
            decoration: fieldDecoration().copyWith(counterText: ''),
          ),
        ),
        const SizedBox(height: 10),
        FieldLabel(
          label: 'Responsible employee (optional)',
          child: EmployeePicker(value: _employee, onChanged: (e) => setState(() => _employee = e)),
        ),
        const SizedBox(height: 10),
        if (widget.canRecover)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PayColors.gray200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CheckboxListTile(
                  value: _recover,
                  onChanged: (v) => setState(() {
                    _recover = v ?? false;
                    if (_recover && _amount.text.isEmpty) _amount.text = _cost.text;
                  }),
                  activeColor: PayColors.indigo600,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text("Recover from the employee's salary",
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: PayColors.gray800)),
                ),
                if (_recover) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LabeledTextField(
                          label: 'Amount',
                          controller: _amount,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LabeledTextField(
                          label: 'Months',
                          controller: _months,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  MonthField(
                    label: 'First deduction in',
                    value: _start,
                    clearable: false,
                    onChanged: (v) => setState(() => _start = v),
                  ),
                  if (perMonth > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'About ${fmtMoney(perMonth)} per month. It shows under Payroll › Loans as "Asset recovery", '
                        'and any balance is taken in the final settlement.',
                        style: const TextStyle(fontSize: 12, color: PayColors.gray600),
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Check the employment contract and local labour law before deducting (UAE: deductions for damage '
                      'need to be justified and are capped).',
                      style: TextStyle(fontSize: 11.5, color: PayColors.gray500),
                    ),
                  ),
                ],
              ],
            ),
          )
        else
          const Text('Recovering the cost through payroll needs payroll access.',
              style: TextStyle(fontSize: 12, color: PayColors.gray500)),
      ],
    );
  }
}

/// A date up to today.
class _PastDateField extends StatelessWidget {
  const _PastDateField({required this.label, required this.value, required this.onChanged});

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DateField(label: label, value: value, max: dateKey(DateTime.now()), clearable: false, onChanged: onChanged);
  }
}
