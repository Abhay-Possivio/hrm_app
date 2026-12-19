// Port of features/admin/mobile/MobileSetupPage.tsx (/admin/mobile-setup):
// one place to set up mobile punch for many employees. Pick employees, then
// turn mobile punch on or off, assign work locations and live location in one
// go. Each employee can also be switched on or off right in the list.
//
// Compact layout:
//   Header (one line): icon · title · description
//   Bulk Excel import / export bar
//   Counts: Employees | Mobile punch on | Live location on | On, but no app login   (tap to filter)
//   Filters card: status chips · search · branch / department / work location · Clear filters
//   Employees card: select page · count
//     wide: table (Employee · Mobile punch · Live location · Where · Phone)
//     phones: three-line rows
//   Selection bar (pinned to the bottom) with the bulk actions

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/employees/bulk_excel_bar.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/services/dept_service.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/toast.dart';

// ── Design tokens ───────────────────────────────────────────────────────────

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo300 = Color(0xFFA5B4FC);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo900 = Color(0xFF312E81);
  static const emerald600 = Color(0xFF059669);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red700 = Color(0xFFB91C1C);
}

/// A tinted color set: soft background, border, and foreground.
class _Tone {
  const _Tone(this.bg, this.border, this.fg);

  final Color bg;
  final Color border;
  final Color fg;
}

const _indigo = _Tone(_K.indigo50, _K.indigo200, _K.indigo600);
const _amber = _Tone(_K.amber50, _K.amber200, _K.amber700);
const _gray = _Tone(_K.gray100, _K.gray200, _K.gray600);

class _T {
  static const tabular = [FontFeature.tabularFigures()];

  static const title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900);
  static const subtitle = TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500);
  static const caption = TextStyle(fontSize: 11, height: 1.3, color: _K.gray500);
  static const heading = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900);
  static const columnHead = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);
}

const _pageSize = 50;
const _cardRadius = 14.0;
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

const _statusTabs = <(String, String)>[
  ('', 'All'),
  ('on', 'Mobile punch on'),
  ('off', 'Off'),
  ('live', 'Live location on'),
  ('no_login', 'No app login'),
];

/// What the Turn on / Work locations sheet decided.
class _Setup {
  const _Setup({required this.mode, required this.locationIds, required this.replace, required this.live});

  final String mode;
  final List<int> locationIds;
  final bool replace;
  final bool live;
}

// ── Page ────────────────────────────────────────────────────────────────────

class MobileSetupPage extends StatefulWidget {
  const MobileSetupPage({super.key});

  @override
  State<MobileSetupPage> createState() => _MobileSetupPageState();
}

class _MobileSetupPageState extends State<MobileSetupPage> {
  MobileSetupList? _data;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _loadId = 0;

  String _query = '';
  String _status = '';
  int? _branchId;
  int? _departmentId;
  int? _locationId;
  int _page = 1;
  Timer? _debounce;
  final _searchCtrl = TextEditingController();

  final Set<int> _selected = {};
  List<Branch> _branches = const [];
  List<Department> _departments = const [];
  List<AdminLocation> _locations = const [];

  bool get _hasFilters =>
      _query.isNotEmpty || _status.isNotEmpty || _branchId != null || _departmentId != null || _locationId != null;

  @override
  void initState() {
    super.initState();
    branchService.fetchBranches().then((v) {
      if (mounted) setState(() => _branches = v);
    }).catchError((_) {});
    departmentService.fetchDepartments().then((v) {
      if (mounted) setState(() => _departments = v);
    }).catchError((_) {});
    mobileAdminService.listLocations().then((v) {
      if (mounted) setState(() => _locations = v);
    }).catchError((_) {});
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await mobileAdminService.listEmployees(
        q: _query,
        status: _status,
        branchId: _branchId,
        departmentId: _departmentId,
        locationId: _locationId,
        page: _page,
        pageSize: _pageSize,
      );
      if (!mounted || id != _loadId) return;
      setState(() => _data = data);
    } catch (e) {
      if (mounted && id == _loadId) setState(() => _error = apiError(e, 'Could not load employees'));
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  /// A filter changed: back to page 1 with nothing selected.
  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
      _selected.clear();
    });
    _load();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (text.trim() != _query) _filter(() => _query = text.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchCtrl.clear();
    if (_query.isNotEmpty) _filter(() => _query = '');
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    _filter(() {
      _query = '';
      _status = '';
      _branchId = null;
      _departmentId = null;
      _locationId = null;
    });
  }

  Future<void> _apply(
    List<int> ids,
    String done, {
    bool? enabled,
    String? mode,
    bool? live,
    List<int> locationIds = const [],
    bool replace = false,
  }) async {
    setState(() => _busy = true);
    try {
      final n = await mobileAdminService.bulkAll(
        ids,
        enabled: enabled,
        mode: mode,
        liveTracking: live,
        addLocationIds: locationIds,
        replaceLocations: replace,
      );
      if (!mounted) return;
      showToast(context, '$done for $n employee${n == 1 ? '' : 's'}');
      setState(_selected.clear);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not update'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _turnOff(List<int> ids) async {
    if (ids.length > 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            'Turn off mobile punch?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900),
          ),
          content: Text(
            'Turn off mobile punch for ${ids.length} employees? They will no longer be able to punch from the app.',
            style: const TextStyle(fontSize: 13, height: 1.45, color: _K.gray600),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _K.gray600),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _K.indigo600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Turn off'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _apply(ids, 'Mobile punch turned off', enabled: false);
  }

  /// The Turn on / Work locations sheet; applies the choice when saved.
  Future<void> _openSetup(List<int> ids, {required bool turningOn}) async {
    final setup = await showModalBottomSheet<_Setup>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => _SetupSheet(count: ids.length, turningOn: turningOn, locations: _locations),
    );
    if (setup == null || !mounted) return;
    final zone = setup.mode == 'ZONE';
    await _apply(
      ids,
      turningOn ? 'Mobile punch turned on' : 'Work locations updated',
      enabled: turningOn ? true : null,
      live: turningOn ? setup.live : null,
      mode: setup.mode,
      locationIds: zone ? setup.locationIds : const [],
      replace: zone && setup.replace,
    );
  }

  void _toggleMobile(MobileSetupRow r, bool on) {
    if (!on) {
      _turnOff([r.employeeId]);
    } else if (r.mode == 'ZONE' && r.locations.isEmpty) {
      _openSetup([r.employeeId], turningOn: true);
    } else {
      _apply([r.employeeId], 'Mobile punch turned on', enabled: true);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null && _error == null) return const _PageSkeleton();

    final data = _data;
    final rows = data?.results ?? const <MobileSetupRow>[];
    final pageIds = [for (final r in rows) r.employeeId];
    final pageAll = pageIds.isNotEmpty && pageIds.every(_selected.contains);
    final pageSome = pageIds.any(_selected.contains);

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            color: _K.indigo600,
            onRefresh: _load,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final sm = width >= 640;
                final wide = width >= 700;
                final table = width >= 960;
                final gap = sm ? 14.0 : 12.0;

                final sections = <Widget>[
                  _header(wide: sm),
                  BulkExcelBar(kind: 'mobile', onDone: _load),
                  if (_error != null) _Banner(message: _error!, onRetry: _load),
                  _counts(data, wide: wide),
                  _filters(wide: wide),
                  _list(data, rows, pageIds, pageAll: pageAll, pageSome: pageSome, table: table),
                ];

                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.all(sm ? 20 : 12),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1400),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < sections.length; i++) ...[
                              if (i > 0) SizedBox(height: gap),
                              sections[i],
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        if (_selected.isNotEmpty) _selectionBar(data?.ids ?? const []),
      ],
    );
  }

  // ── Header ──

  Widget _header({required bool wide}) {
    return Row(
      children: [
        const _IconBox(icon: Icons.tune_rounded, tone: _indigo, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Mobile Punch Setup',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: wide ? 19 : 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    height: 1.25,
                    color: _K.gray900,
                  ),
                ),
              ),
              Text(
                'Choose employees, then turn mobile punch on or off, assign work locations and live location in one go.',
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: _T.subtitle,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Counts ──

  Widget _counts(MobileSetupList? data, {required bool wide}) {
    return _Grid(
      columns: wide ? 4 : 2,
      gap: 10,
      children: [
        _CountTile(
          label: 'Employees',
          value: data?.total,
          icon: Icons.smartphone_rounded,
          color: _K.gray900,
          selected: _status == '',
          onTap: () => _filter(() => _status = ''),
        ),
        _CountTile(
          label: 'Mobile punch on',
          value: data?.on,
          icon: Icons.power_settings_new_rounded,
          color: _K.emerald600,
          selected: _status == 'on',
          onTap: () => _filter(() => _status = 'on'),
        ),
        _CountTile(
          label: 'Live location on',
          value: data?.live,
          icon: Icons.navigation_outlined,
          color: _K.indigo600,
          selected: _status == 'live',
          onTap: () => _filter(() => _status = 'live'),
        ),
        _CountTile(
          label: 'On, but no app login',
          value: data?.noLogin,
          icon: Icons.person_off_outlined,
          color: _K.amber600,
          selected: _status == 'no_login',
          onTap: () => _filter(() => _status = 'no_login'),
        ),
      ],
    );
  }

  // ── Filters ──

  Widget _filters({required bool wide}) {
    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (id, label) in _statusTabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _StatusChip(
                label: label,
                selected: _status == id,
                onTap: () => _filter(() => _status = id),
              ),
            ),
          if (_hasFilters) _LinkButton(label: 'Clear filters', onTap: _clearFilters),
        ],
      ),
    );

    final search = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _searchCtrl,
      builder: (context, value, _) => TextField(
        controller: _searchCtrl,
        onChanged: _onSearch,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 13, color: _K.gray900),
        decoration: _fieldDecoration('Search name or code...').copyWith(
          prefixIcon: const Icon(Icons.search, size: 16, color: _K.gray400),
          prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 20),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.close_rounded, size: 15, color: _K.gray400),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 20),
        ),
      ),
    );

    final selectWidth = wide ? 180.0 : 170.0;
    final selects = [
      _FilterSelect(
        width: selectWidth,
        icon: Icons.apartment_rounded,
        value: _branchId,
        hint: 'All branches',
        options: [for (final b in _branches) (b.id, b.name)],
        onChanged: (v) => _filter(() => _branchId = v),
      ),
      _FilterSelect(
        width: selectWidth,
        icon: Icons.account_tree_outlined,
        value: _departmentId,
        hint: 'All departments',
        options: [for (final d in _departments) (d.id, d.name)],
        onChanged: (v) => _filter(() => _departmentId = v),
      ),
      _FilterSelect(
        width: selectWidth,
        icon: Icons.place_outlined,
        value: _locationId,
        hint: 'Any work location',
        options: [for (final l in _locations) (l.id, l.name)],
        onChanged: (v) => _filter(() => _locationId = v),
      ),
    ];

    return _Surface(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          chips,
          const SizedBox(height: 8),
          if (wide)
            Row(
              children: [
                Expanded(child: search),
                for (final s in selects) ...[const SizedBox(width: 8), s],
              ],
            )
          else ...[
            search,
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < selects.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    selects[i],
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Employees ──

  Widget _list(
    MobileSetupList? data,
    List<MobileSetupRow> rows,
    List<int> pageIds, {
    required bool pageAll,
    required bool pageSome,
    required bool table,
  }) {
    final count = data?.count ?? 0;
    final from = count == 0 ? 0 : (_page - 1) * _pageSize + 1;
    final to = (_page - 1) * _pageSize + rows.length;

    Widget body;
    if (rows.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(12),
        child: _loading
            ? const _LoadingLine(text: 'Loading employees...')
            : _EmptyState(
                icon: Icons.person_search_outlined,
                title: _hasFilters ? 'No employees match these filters.' : 'No employees yet.',
                message: _hasFilters ? 'Try another search or clear the filters.' : null,
                action: _hasFilters ? _LinkButton(label: 'Clear filters', onTap: _clearFilters) : null,
              ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) _divider,
            _EmployeeRow(
              row: rows[i],
              table: table,
              selected: _selected.contains(rows[i].employeeId),
              busy: _busy,
              onSelect: () => setState(() {
                if (!_selected.remove(rows[i].employeeId)) _selected.add(rows[i].employeeId);
              }),
              onOpen: () => context.go('/admin/employees/${rows[i].employeeId}?tab=mobile'),
              onMobile: (v) => _toggleMobile(rows[i], v),
              onLive: (v) => _apply(
                [rows[i].employeeId],
                v ? 'Live location turned on' : 'Live location turned off',
                live: v,
              ),
              onAssign: () => _openSetup([rows[i].employeeId], turningOn: false),
            ),
          ],
        ],
      );
    }

    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Select page + count
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            child: Row(
              children: [
                if (rows.isNotEmpty)
                  SizedBox(
                    width: 40,
                    child: Tooltip(
                      message: 'Select all on this page',
                      child: Checkbox(
                        tristate: true,
                        value: pageAll ? true : (pageSome ? null : false),
                        activeColor: _K.indigo600,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        semanticLabel: 'Select all on this page',
                        onChanged: (_) => setState(() {
                          if (pageAll) {
                            _selected.removeAll(pageIds);
                          } else {
                            _selected.addAll(pageIds);
                          }
                        }),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 8, height: 36),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Employees', style: _T.title),
                        if (count > 0)
                          TextSpan(
                            text: '  $from–$to of $count',
                            style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _T.tabular),
                          ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_selected.isNotEmpty)
                  Text(
                    '${_selected.length} selected',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.indigo600),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 2,
            child: _loading
                ? const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
                : const ColoredBox(color: _K.gray100),
          ),
          if (table && rows.isNotEmpty)
            Container(
              color: _K.gray50,
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
              child: _tableRow(
                check: const SizedBox.shrink(),
                employee: const Text('Employee', style: _T.columnHead),
                mobile: const Text('Mobile punch', style: _T.columnHead),
                live: const Text('Live location', style: _T.columnHead),
                where: const Text('Where', style: _T.columnHead),
                phone: const Text('Phone', style: _T.columnHead),
                open: const SizedBox.shrink(),
              ),
            ),
          AnimatedOpacity(
            opacity: _loading && rows.isNotEmpty ? 0.55 : 1,
            duration: const Duration(milliseconds: 150),
            child: body,
          ),
          if (data != null && data.count > _pageSize)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
              child: PaginationBar(
                page: _page,
                total: data.count,
                pageSize: _pageSize,
                onPage: (p) {
                  setState(() => _page = p);
                  _load();
                },
              ),
            ),
        ],
      ),
    );
  }

  // ── Selection bar ──

  Widget _selectionBar(List<int> allIds) {
    final ids = _selected.toList();

    Widget action(String label, IconData? icon, VoidCallback onTap, {bool primary = false}) {
      final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(9));
      const padding = EdgeInsets.symmetric(horizontal: 11);
      const textStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600);
      final child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 15), const SizedBox(width: 5)],
          Text(label),
        ],
      );
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: primary
            ? FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _K.indigo600,
                  minimumSize: const Size(0, 32),
                  padding: padding,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: shape,
                  textStyle: textStyle,
                ),
                onPressed: _busy ? null : onTap,
                child: child,
              )
            : OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _K.gray700,
                  side: const BorderSide(color: _K.gray200),
                  minimumSize: const Size(0, 32),
                  padding: padding,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: shape,
                  textStyle: textStyle,
                ),
                onPressed: _busy ? null : onTap,
                child: child,
              ),
      );
    }

    final actions = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          action('Turn on', Icons.power_settings_new_rounded, () => _openSetup(ids, turningOn: true), primary: true),
          action('Turn off', Icons.power_off_outlined, () => _turnOff(ids)),
          action('Work locations', Icons.place_outlined, () => _openSetup(ids, turningOn: false)),
          action('Live location on', Icons.navigation_outlined, () => _apply(ids, 'Live location turned on', live: true)),
          action('Live location off', null, () => _apply(ids, 'Live location turned off', live: false)),
        ],
      ),
    );

    Widget info({required bool expand}) {
      final selectAll = _selected.length < allIds.length
          ? TextButton(
              style: TextButton.styleFrom(
                foregroundColor: _K.indigo600,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => setState(() => _selected.addAll(allIds)),
              child: Text(
                'Select all ${allIds.length} matching',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
              ),
            )
          : null;
      final clear = TextButton(
        style: TextButton.styleFrom(
          foregroundColor: _K.gray500,
          minimumSize: const Size(0, 28),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => setState(_selected.clear),
        child: const Text('Clear', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      );

      return Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (_busy) ...[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: _K.indigo600),
            ),
            const SizedBox(width: 8),
          ],
          Semantics(
            liveRegion: true,
            child: Text(
              '${_selected.length} selected',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.indigo900),
            ),
          ),
          if (selectAll != null) ...[
            const SizedBox(width: 4),
            expand ? Flexible(child: selectAll) : selectAll,
          ],
          if (expand) const Spacer() else const SizedBox(width: 2),
          clear,
        ],
      );
    }

    return Material(
      color: _K.indigo50,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.indigo200))),
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
          child: LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 960) {
                return Row(
                  children: [
                    info(expand: false),
                    const SizedBox(width: 12),
                    Expanded(child: Align(alignment: Alignment.centerRight, child: actions)),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [info(expand: true), const SizedBox(height: 4), actions],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ── One employee ────────────────────────────────────────────────────────────

Widget _tableRow({
  required Widget check,
  required Widget employee,
  required Widget mobile,
  required Widget live,
  required Widget where,
  required Widget phone,
  required Widget open,
}) {
  return Row(
    children: [
      SizedBox(width: 40, child: check),
      Expanded(flex: 4, child: employee),
      const SizedBox(width: 10),
      Expanded(flex: 3, child: mobile),
      const SizedBox(width: 10),
      Expanded(flex: 2, child: live),
      const SizedBox(width: 10),
      Expanded(flex: 4, child: where),
      const SizedBox(width: 10),
      Expanded(flex: 3, child: phone),
      SizedBox(width: 32, child: open),
    ],
  );
}

class _EmployeeRow extends StatelessWidget {
  const _EmployeeRow({
    required this.row,
    required this.table,
    required this.selected,
    required this.busy,
    required this.onSelect,
    required this.onOpen,
    required this.onMobile,
    required this.onLive,
    required this.onAssign,
  });

  final MobileSetupRow row;
  final bool table;
  final bool selected;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final ValueChanged<bool> onMobile;
  final ValueChanged<bool> onLive;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final noLogin = r.enabled && !r.portalEnabled;

    final check = Checkbox(
      value: selected,
      activeColor: _K.indigo600,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onChanged: (_) => onSelect(),
      semanticLabel: 'Select ${r.employeeName}',
    );

    final identity = InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            r.employeeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900),
          ),
          Text(
            ['#${r.employeeCode}', if (r.branchName.isNotEmpty) r.branchName].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, height: 1.3, fontFamily: 'monospace', color: _K.gray500),
          ),
        ],
      ),
    );

    final mobile = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MiniSwitch(
          value: r.enabled,
          onChanged: busy ? null : onMobile,
          label: 'Mobile punch for ${r.employeeName}',
        ),
        if (noLogin) ...[
          const SizedBox(width: 4),
          const Flexible(
            child: Tooltip(
              message: 'Create a portal login so the employee can sign in to the app',
              child: _Tag(text: 'No app login', tone: _amber),
            ),
          ),
        ],
      ],
    );

    final live = _MiniSwitch(
      value: r.liveTracking,
      onChanged: busy || !r.enabled ? null : onLive,
      label: 'Live location for ${r.employeeName}',
    );

    final where = _Where(row: r, onAssign: busy ? null : onAssign);

    final phone = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.phone_android_rounded, size: 13, color: _K.gray400),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            r.phone.isEmpty ? 'Not used yet' : r.phone,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: r.phone.isEmpty ? _K.gray400 : _K.gray600,
              fontFeatures: _T.tabular,
            ),
          ),
        ),
      ],
    );

    final open = IconButton(
      tooltip: 'Open mobile settings',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      onPressed: onOpen,
      icon: const Icon(Icons.chevron_right_rounded, size: 18, color: _K.gray400),
    );

    final bg = selected ? _K.indigo50 : Colors.white;

    if (table) {
      return Material(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
          child: _tableRow(
            check: check,
            employee: identity,
            mobile: Align(alignment: Alignment.centerLeft, child: mobile),
            live: Align(alignment: Alignment.centerLeft, child: live),
            where: where,
            phone: Align(alignment: Alignment.centerLeft, child: phone),
            open: open,
          ),
        ),
      );
    }

    // Phone: identity · switches · where and phone.
    return Material(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 40, child: Padding(padding: const EdgeInsets.only(top: 2), child: check)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [Expanded(child: identity), open]),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 14,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Labeled(label: 'Mobile punch', child: mobile),
                      _Labeled(label: 'Live location', child: live),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: where),
                      const SizedBox(width: 8),
                      Flexible(child: phone),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the employee can punch: anywhere, their work locations, or a link to assign one.
class _Where extends StatelessWidget {
  const _Where({required this.row, required this.onAssign});

  final MobileSetupRow row;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final r = row;
    if (r.mode == 'ANYWHERE') {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.public_rounded, size: 13, color: _K.gray500),
          SizedBox(width: 4),
          Text('Anywhere', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray900)),
        ],
      );
    }
    if (r.locations.isNotEmpty) {
      final names = [for (final (_, name) in r.locations) name];
      final shown = names.take(3).toList();
      final more = names.length - shown.length;
      return Wrap(
        spacing: 4,
        runSpacing: 3,
        children: [
          for (final n in shown) _Tag(text: n, tone: _gray, icon: Icons.place_outlined),
          if (more > 0)
            Tooltip(
              message: names.skip(3).join('\n'),
              child: _Tag(text: '+$more', tone: _gray),
            ),
        ],
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: onAssign,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Text(
            '+ Assign location',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: onAssign == null ? _K.gray400 : _K.indigo600,
            ),
          ),
        ),
      ),
    );
  }
}

/// A switch scaled down to 24 px high, with a screen-reader label.
class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: SizedBox(
        height: 24,
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
          child: Switch(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500)),
        const SizedBox(width: 4),
        Flexible(child: child),
      ],
    );
  }
}

// ── Count tile ──────────────────────────────────────────────────────────────

/// Icon + label/value on one row; tap to filter.
class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? value;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(_cardRadius),
      side: BorderSide(color: selected ? _K.indigo300 : _K.gray100, width: selected ? 1.5 : 1),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '$label: ${value ?? 'loading'}${selected ? ', filter on' : ', tap to filter'}',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: color.withValues(alpha: 0.18)),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2, color: _K.gray500),
                      ),
                      Text(
                        value == null ? '–' : '$value',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          height: 1.2,
                          color: color,
                          fontFeatures: _T.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Filters ─────────────────────────────────────────────────────────────────

InputDecoration _fieldDecoration(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: _K.gray400),
      isDense: true,
      filled: true,
      fillColor: _K.gray50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _K.gray200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _K.indigo500, width: 1.5),
      ),
    );

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(99),
      side: BorderSide(color: selected ? _K.gray900 : _K.gray200),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? _K.gray900 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : _K.gray600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact dropdown with an icon; tinted while it narrows the list.
class _FilterSelect extends StatelessWidget {
  const _FilterSelect({
    required this.width,
    required this.icon,
    required this.value,
    required this.hint,
    required this.options,
    required this.onChanged,
  });

  final double width;
  final IconData icon;
  final int? value;
  final String hint;
  final List<(int, String)> options;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    // Keep a stale value from breaking the dropdown while its options load.
    final known = value == null || options.any((o) => o.$1 == value);
    final active = value != null && known;

    return SizedBox(
      width: width,
      child: Container(
        height: 38,
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: BoxDecoration(
          color: active ? _K.indigo50 : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? _K.indigo200 : _K.gray200),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: active ? _K.indigo600 : _K.gray400),
            const SizedBox(width: 6),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  value: known ? value : null,
                  isDense: true,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(10),
                  icon: Icon(Icons.expand_more_rounded, size: 18, color: active ? _K.indigo600 : _K.gray400),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? _K.indigo600 : _K.gray700,
                  ),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(hint, overflow: TextOverflow.ellipsis)),
                    for (final (id, name) in options)
                      DropdownMenuItem<int?>(value: id, child: Text(name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Turn on / Work locations sheet ──────────────────────────────────────────

/// Turn on mobile punch (with where and live location), or just change where.
class _SetupSheet extends StatefulWidget {
  const _SetupSheet({required this.count, required this.turningOn, required this.locations});

  final int count;
  final bool turningOn;
  final List<AdminLocation> locations;

  @override
  State<_SetupSheet> createState() => _SetupSheetState();
}

class _SetupSheetState extends State<_SetupSheet> {
  String _mode = 'ZONE';
  final Set<int> _locIds = {};
  bool _replace = false;
  bool _live = false;

  @override
  Widget build(BuildContext context) {
    final who = '${widget.count} employee${widget.count == 1 ? '' : 's'}';
    final needsLocation = _mode == 'ZONE' && _replace && _locIds.isEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
              child: Row(
                children: [
                  _IconBox(
                    icon: widget.turningOn ? Icons.power_settings_new_rounded : Icons.place_outlined,
                    tone: _indigo,
                    size: 34,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.turningOn ? 'Turn on mobile punch' : 'Work locations',
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: _K.gray900),
                        ),
                        Text(who, style: _T.subtitle),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20, color: _K.gray400),
                  ),
                ],
              ),
            ),
            _divider,

            // Body
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                children: [
                  const Text('Where can they punch?', style: _T.heading),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeCard(
                          selected: _mode == 'ZONE',
                          icon: Icons.business_outlined,
                          title: 'Only at work locations',
                          text: 'Office staff',
                          onTap: () => setState(() => _mode = 'ZONE'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ModeCard(
                          selected: _mode == 'ANYWHERE',
                          icon: Icons.explore_outlined,
                          title: 'Anywhere',
                          text: 'Field staff',
                          onTap: () => setState(() => _mode = 'ANYWHERE'),
                        ),
                      ),
                    ],
                  ),
                  if (_mode == 'ZONE') ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Expanded(child: Text('Work locations', style: _T.heading)),
                        if (_locIds.isNotEmpty)
                          Text(
                            '${_locIds.length} selected',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.indigo600),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (widget.locations.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: _K.gray50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _K.gray200),
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('No work locations yet. ', style: TextStyle(fontSize: 12.5, color: _K.gray500)),
                            InkWell(
                              onTap: () {
                                Navigator.pop(context);
                                context.go('/admin/attendance/settings');
                              },
                              child: const Text(
                                'Add one in Configuration',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _K.indigo600,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _K.gray200),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < widget.locations.length; i++) ...[
                              if (i > 0) _divider,
                              _locationTile(widget.locations[i]),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    CheckboxListTile(
                      value: _replace,
                      onChanged: (v) => setState(() => _replace = v ?? false),
                      activeColor: _K.indigo600,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'Replace their current locations (otherwise these are added)',
                        style: TextStyle(fontSize: 12.5, color: _K.gray700),
                      ),
                    ),
                    if (_locIds.isEmpty)
                      Text(
                        needsLocation
                            ? 'Choose at least one work location to replace with.'
                            : 'Nothing ticked = keep their current locations.',
                        style: TextStyle(fontSize: 11.5, color: needsLocation ? _K.amber700 : _K.gray500),
                      ),
                  ],
                  if (widget.turningOn) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      decoration: BoxDecoration(
                        color: _live ? _K.indigo50 : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _live ? _K.indigo100 : _K.gray200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.navigation_outlined, size: 16, color: _live ? _K.indigo600 : _K.gray400),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Live location while clocked in', style: _T.heading),
                                SizedBox(height: 1),
                                Text(
                                  'Employees see a notice in the app and must accept it first.',
                                  style: _T.caption,
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _live,
                            onChanged: (v) => setState(() => _live = v),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Footer
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _K.gray600,
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Tooltip(
                          message: needsLocation ? 'Choose at least one work location' : 'Save these settings',
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _K.indigo600,
                              disabledBackgroundColor: _K.indigo200,
                              disabledForegroundColor: Colors.white,
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            onPressed: needsLocation
                                ? null
                                : () => Navigator.pop(
                                      context,
                                      _Setup(mode: _mode, locationIds: _locIds.toList(), replace: _replace, live: _live),
                                    ),
                            child: Text(
                              widget.turningOn ? 'Turn on for $who' : 'Save',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _locationTile(AdminLocation l) {
    final where = l.address.isNotEmpty ? l.address : l.branchName;
    return CheckboxListTile(
      value: _locIds.contains(l.id),
      onChanged: (v) => setState(() {
        if (v == true) {
          _locIds.add(l.id);
        } else {
          _locIds.remove(l.id);
        }
      }),
      activeColor: _K.indigo600,
      dense: true,
      visualDensity: VisualDensity.compact,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(l.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _K.gray900)),
      subtitle: Text(
        [if (where.isNotEmpty) where, '${l.radiusM} m radius'].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _T.tabular),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: selected ? _K.indigo500 : _K.gray200, width: selected ? 1.5 : 1),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _K.indigo50 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(icon, size: 18, color: selected ? _K.indigo600 : _K.gray400),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.25, color: _K.gray900),
                      ),
                      Text(text, style: const TextStyle(fontSize: 11.5, height: 1.25, color: _K.gray500)),
                    ],
                  ),
                ),
                if (selected) const Icon(Icons.check_circle_rounded, size: 16, color: _K.indigo600),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Loading skeleton ────────────────────────────────────────────────────────

class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bone(double h, {double? w, double r = _cardRadius}) => Container(
          width: w ?? double.infinity,
          height: h,
          decoration: BoxDecoration(color: _K.gray100, borderRadius: BorderRadius.circular(r)),
        );

    return Semantics(
      label: 'Loading mobile punch setup',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final sm = c.maxWidth >= 640;
                final wide = c.maxWidth >= 700;
                return ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.all(sm ? 20 : 12),
                  children: [
                    Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 180, r: 6)]),
                    const SizedBox(height: 14),
                    bone(44),
                    const SizedBox(height: 12),
                    _Grid(columns: wide ? 4 : 2, gap: 10, children: [for (var i = 0; i < 4; i++) bone(52)]),
                    const SizedBox(height: 12),
                    bone(wide ? 90 : 130),
                    const SizedBox(height: 12),
                    bone(360),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Small shared pieces ─────────────────────────────────────────────────────

/// White card with a hairline border.
class _Surface extends StatelessWidget {
  const _Surface({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: _K.gray100),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: child,
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, required this.tone, this.size = 30});

  final IconData icon;
  final _Tone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: tone.border),
      ),
      child: Icon(icon, size: size * 0.52, color: tone.fg),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.tone, this.icon});

  final String text;
  final _Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: tone.fg), const SizedBox(width: 3)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingLine extends StatelessWidget {
  const _LoadingLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: _K.indigo500)),
          const SizedBox(width: 10),
          Text(text, style: _T.subtitle),
        ],
      ),
    );
  }
}

/// Single-row empty state: icon, title, message and an optional action.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      decoration: BoxDecoration(
        color: _K.gray50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _K.gray200),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(color: _K.gray100, shape: BoxShape.circle),
            child: Icon(icon, size: 16, color: _K.gray400),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray700)),
                if (message != null) Text(message!, style: _T.caption),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        decoration: BoxDecoration(
          color: _K.red50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _K.red200),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, size: 16, color: _K.red700),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5, height: 1.35, color: _K.red700))),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: _K.red700,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.indigo600)),
        ),
      ),
    );
  }
}

/// Equal-width grid built from rows, so every tile in a row is the same height.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.gap, required this.children});

  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < children.length; start += columns) {
      final end = start + columns > children.length ? children.length : start + columns;
      final cells = children.sublist(start, end);
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < columns; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(child: i < cells.length ? cells[i] : const SizedBox.shrink()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          rows[i],
        ],
      ],
    );
  }
}
