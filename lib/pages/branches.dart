// Port of features/admin/branches/AdminBranchPage.tsx ("Branches & Locations",
// company admins only): branch counts, search, register / edit a branch, and
// suspend / reactivate one.
//
// Compact layout:
//   Header (one line): icon · Branches & Locations + INFRASTRUCTURE MANAGEMENT · description · Register Branch
//   [load-error banner]
//   Stat strip (one card): Total Branches · Active Sites · Global Coverage
//   Branches card: title · search · All / Active / Suspended
//     wide: table (Branch · Status · Personnel · actions)
//     phones: compact two-line rows

import 'package:flutter/material.dart';

import 'package:hrm_app/services/branch_service.dart';
import 'package:hrm_app/utils/toast.dart';

// ── Design tokens ───────────────────────────────────────────────────────────

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo400 = Color(0xFF818CF8);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const purple50 = Color(0xFFFAF5FF);
  static const purple600 = Color(0xFF9333EA);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
}

class _T {
  static const tabular = [FontFeature.tabularFigures()];

  static const title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900);
  static const subtitle = TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500);
  static const fieldLabel = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray700);
  static const columnHead = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);
}

const _cardRadius = 14.0;
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

enum _Filter { all, active, suspended }

// ── Page ────────────────────────────────────────────────────────────────────

class BranchesPage extends StatefulWidget {
  const BranchesPage({super.key});

  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  List<Branch> _branches = const [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  String _search = '';
  _Filter _filter = _Filter.all;
  final _searchCtrl = TextEditingController();
  final Set<int> _toggling = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _refreshing = true);
    try {
      final list = await branchService.fetchBranches();
      if (mounted) {
        setState(() {
          _branches = list;
          _error = null;
        });
      }
    } catch (err) {
      // Keep what's shown; retry from the banner or pull down.
      if (mounted) setState(() => _error = apiError(err, 'Could not load branches.'));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _openForm([Branch? branch]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _BranchForm(branch: branch),
    );
    if (saved == true) {
      if (mounted) showToast(context, branch == null ? 'Branch registered' : 'Branch updated');
      _load();
    }
  }

  Future<void> _toggle(Branch b) async {
    if (b.isActive) {
      // The web suspends immediately; ask first, since it affects the whole site.
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Suspend ${b.name}?',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900),
          ),
          content: const Text(
            'The branch will be marked as suspended. You can reactivate it at any time.',
            style: TextStyle(fontSize: 13, height: 1.45, color: _K.gray600),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _K.gray600),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _K.red600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Suspend'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _toggling.add(b.id));
    try {
      await branchService.toggleBranchStatus(b.id, !b.isActive);
      if (mounted) showToast(context, b.isActive ? '${b.name} suspended' : '${b.name} reactivated');
      await _load();
    } catch (_) {
      if (mounted) showToast(context, 'Failed to update status.', error: true);
    } finally {
      if (mounted) setState(() => _toggling.remove(b.id));
    }
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _search = '');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _PageSkeleton();

    final active = _branches.where((b) => b.isActive).length;
    final suspended = _branches.length - active;
    final q = _search.trim().toLowerCase();
    final shown = _branches.where((b) {
      final matches = b.name.toLowerCase().contains(q) || (b.location ?? '').toLowerCase().contains(q);
      final status = switch (_filter) {
        _Filter.all => true,
        _Filter.active => b.isActive,
        _Filter.suspended => !b.isActive,
      };
      return matches && status;
    }).toList();

    return RefreshIndicator(
      color: _K.indigo500,
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final sm = width >= 640;
          final table = width >= 768;
          final gap = sm ? 14.0 : 12.0;

          final sections = <Widget>[
            _header(wide: sm),
            if (_error != null) _Banner(message: _error!, onRetry: _load),
            _StatStrip(
              stats: [
                _StatData(Icons.apartment, _K.indigo50, _K.indigo600, 'Total Branches', '${_branches.length}'),
                _StatData(Icons.power_settings_new, _K.emerald50, _K.emerald600, 'Active Sites', '$active'),
                const _StatData(Icons.groups_outlined, _K.purple50, _K.purple600, 'Global Coverage', 'Full'),
              ],
            ),
            _listCard(shown, active: active, suspended: suspended, table: table, wide: sm),
          ];

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(sm ? 20 : 12),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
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
    );
  }

  // ── Header ──

  Widget _header({required bool wide}) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _K.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.indigo200),
          ),
          child: const Icon(Icons.apartment, size: 18, color: _K.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Branches & Locations',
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
                  ),
                  if (wide) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: _K.emerald50,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: _K.emerald200),
                      ),
                      child: const Text(
                        'INFRASTRUCTURE MANAGEMENT',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: _K.emerald600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                "Manage your company's physical locations, analyze performance by branch, and control operational status.",
                maxLines: wide ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: _T.subtitle,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _K.indigo500,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add, size: 17),
          label: Text(wide ? 'Register Branch' : 'Register'),
        ),
      ],
    );
  }

  // ── Branch list ──

  Widget _listCard(
    List<Branch> shown, {
    required int active,
    required int suspended,
    required bool table,
    required bool wide,
  }) {
    final search = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _searchCtrl,
      builder: (context, value, _) => TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _search = v),
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 13, color: _K.gray900),
        decoration: InputDecoration(
          hintText: 'Search branches by name or location...',
          hintStyle: const TextStyle(fontSize: 13, color: _K.gray400),
          prefixIcon: const Icon(Icons.search, size: 16, color: _K.gray500),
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
          filled: true,
          fillColor: _K.gray50,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _K.gray200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _K.indigo400, width: 1.5),
          ),
        ),
      ),
    );

    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterChip(
            label: 'All',
            count: _branches.length,
            selected: _filter == _Filter.all,
            onTap: () => setState(() => _filter = _Filter.all),
          ),
          const SizedBox(width: 5),
          _FilterChip(
            label: 'Active',
            count: active,
            selected: _filter == _Filter.active,
            dot: _K.emerald500,
            onTap: () => setState(() => _filter = _Filter.active),
          ),
          const SizedBox(width: 5),
          _FilterChip(
            label: 'Suspended',
            count: suspended,
            selected: _filter == _Filter.suspended,
            dot: _K.red500,
            onTap: () => setState(() => _filter = _Filter.suspended),
          ),
        ],
      ),
    );

    final filtering = _search.trim().isNotEmpty || _filter != _Filter.all;

    Widget body;
    if (shown.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(12),
        child: _branches.isEmpty
            ? _EmptyState(
                icon: Icons.apartment,
                title: 'No branches yet. Register your first branch.',
                action: _LinkButton(label: 'Register Branch', onTap: () => _openForm()),
              )
            : _EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No branches match your search.',
                action: filtering
                    ? _LinkButton(
                        label: 'Clear filters',
                        onTap: () {
                          _clearSearch();
                          setState(() => _filter = _Filter.all);
                        },
                      )
                    : null,
              ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) _divider,
            _BranchRow(
              branch: shown[i],
              table: table,
              busy: _toggling.contains(shown[i].id),
              onEdit: () => _openForm(shown[i]),
              onToggle: () => _toggle(shown[i]),
            ),
          ],
        ],
      );
    }

    final title = Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'Branches', style: _T.title),
        TextSpan(
          text: filtering ? '  ${shown.length} of ${_branches.length}' : '  ${_branches.length}',
          style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _T.tabular),
        ),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: wide
                ? Row(
                    children: [
                      title,
                      const SizedBox(width: 12),
                      chips,
                      const Spacer(),
                      SizedBox(width: 300, child: search),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [Expanded(child: title)]),
                      const SizedBox(height: 8),
                      search,
                      const SizedBox(height: 8),
                      chips,
                    ],
                  ),
          ),
          SizedBox(
            height: 2,
            child: _refreshing
                ? const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50)
                : const ColoredBox(color: _K.gray100),
          ),
          if (table && shown.isNotEmpty)
            Container(
              color: _K.gray50,
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              child: _tableRow(
                branch: const Text('Branch', style: _T.columnHead),
                status: const Text('Status', style: _T.columnHead),
                personnel: const Text('Personnel', style: _T.columnHead),
                actions: const SizedBox.shrink(),
              ),
            ),
          AnimatedOpacity(
            opacity: _refreshing ? 0.6 : 1,
            duration: const Duration(milliseconds: 150),
            child: body,
          ),
        ],
      ),
    );
  }
}

// ── One branch ──────────────────────────────────────────────────────────────

Widget _tableRow({
  required Widget branch,
  required Widget status,
  required Widget personnel,
  required Widget actions,
}) {
  return Row(
    children: [
      Expanded(flex: 5, child: branch),
      const SizedBox(width: 12),
      Expanded(flex: 2, child: status),
      const SizedBox(width: 12),
      Expanded(flex: 2, child: personnel),
      const SizedBox(width: 8),
      SizedBox(width: 150, child: Align(alignment: Alignment.centerRight, child: actions)),
    ],
  );
}

class _BranchRow extends StatelessWidget {
  const _BranchRow({
    required this.branch,
    required this.table,
    required this.busy,
    required this.onEdit,
    required this.onToggle,
  });

  final Branch branch;
  final bool table;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final b = branch;

    final icon = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: b.isActive ? _K.indigo50 : _K.gray100,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(Icons.place_outlined, size: 17, color: b.isActive ? _K.indigo600 : _K.gray400),
    );

    final suspendedTag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: _K.red50,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _K.red200),
      ),
      child: const Text(
        'SUSPENDED',
        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _K.red500),
      ),
    );

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900),
              ),
            ),
            if (!b.isActive && !table) ...[const SizedBox(width: 6), suspendedTag],
          ],
        ),
        Text(
          b.location ?? 'No location provided',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.3,
            fontStyle: b.location == null ? FontStyle.italic : FontStyle.normal,
            color: _K.gray500,
          ),
        ),
      ],
    );

    final personnel = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 6, height: 6, decoration: const BoxDecoration(color: _K.indigo500, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '${b.employeeCount} Registered Personnel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.gray600, fontFeatures: _T.tabular),
          ),
        ),
      ],
    );

    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: b.isActive ? _K.emerald500 : _K.red500, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          b.isActive ? 'Active' : 'Suspended',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: b.isActive ? _K.emerald600 : _K.red500,
          ),
        ),
      ],
    );

    final edit = IconButton(
      tooltip: 'Edit branch',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 30, height: 30),
      onPressed: busy ? null : onEdit,
      icon: const Icon(Icons.edit_outlined, size: 16, color: _K.gray400),
    );

    final powerIcon = busy
        ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
        : Icon(Icons.power_settings_new, size: table ? 14 : 17, color: b.isActive ? _K.emerald600 : _K.red500);

    final toggle = table
        ? TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: b.isActive ? _K.red600 : _K.emerald600,
              backgroundColor: b.isActive ? _K.red50 : _K.emerald50,
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
              textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            onPressed: busy ? null : onToggle,
            icon: powerIcon,
            label: Text(b.isActive ? 'Suspend' : 'Reactivate'),
          )
        : IconButton(
            tooltip: b.isActive ? 'Suspend branch' : 'Reactivate branch',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: busy ? null : onToggle,
            icon: powerIcon,
          );

    final actions = Row(mainAxisSize: MainAxisSize.min, children: [edit, const SizedBox(width: 4), toggle]);

    if (table) {
      return Opacity(
        opacity: b.isActive ? 1 : 0.75,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          child: _tableRow(
            branch: Row(children: [icon, const SizedBox(width: 10), Expanded(child: identity)]),
            status: status,
            personnel: personnel,
            actions: actions,
          ),
        ),
      );
    }

    return Opacity(
      opacity: b.isActive ? 1 : 0.75,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [identity, const SizedBox(height: 3), personnel],
              ),
            ),
            actions,
          ],
        ),
      ),
    );
  }
}

// ── Register / edit a branch ────────────────────────────────────────────────

class _BranchForm extends StatefulWidget {
  const _BranchForm({required this.branch});

  final Branch? branch;

  @override
  State<_BranchForm> createState() => _BranchFormState();
}

class _BranchFormState extends State<_BranchForm> {
  late final _name = TextEditingController(text: widget.branch?.name ?? '');
  late final _location = TextEditingController(text: widget.branch?.location ?? '');
  bool _saving = false;
  String? _nameError;
  String? _error;

  bool get _editing => widget.branch != null;

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Enter the branch name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_editing) {
        await branchService.updateBranch(widget.branch!.id, name: _name.text.trim(), location: _location.text.trim());
      } else {
        await branchService.createBranch(name: _name.text.trim(), location: _location.text.trim());
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) setState(() => _error = apiError(err, 'Operation failed. Name may already exist.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String hint, IconData icon, {String? error}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13.5, color: _K.gray400),
      errorText: error,
      errorStyle: const TextStyle(fontSize: 11.5, color: _K.red600),
      prefixIcon: Icon(icon, size: 16, color: _K.gray400),
      prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 20),
      filled: true,
      fillColor: _K.gray50,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: border(_K.gray200),
      enabledBorder: border(_K.gray200),
      focusedBorder: border(_K.indigo400, 1.5),
      errorBorder: border(_K.red200),
      focusedErrorBorder: border(_K.red600, 1.5),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _K.indigo50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _K.indigo200),
                  ),
                  child: Icon(_editing ? Icons.edit_outlined : Icons.add_business_outlined, size: 18, color: _K.indigo600),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _editing ? 'Modify Branch' : 'Register New Branch',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                      Text(
                        _editing
                            ? 'Adjust site details or update location metadata.'
                            : 'Allocate a new operational node to your corporate network.',
                        style: _T.subtitle,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _K.gray400),
                ),
              ],
            ),
          ),
          _divider,

          // Form
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Branch name', style: _T.fieldLabel),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _name,
                    autofocus: !_editing,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(fontSize: 13.5),
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                    decoration: _decoration('e.g. Dubai Head Office', Icons.apartment, error: _nameError),
                  ),
                  const SizedBox(height: 12),
                  const Text('Location details', style: _T.fieldLabel),
                  const SizedBox(height: 5),
                  TextField(
                    controller: _location,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _saving ? null : _submit(),
                    style: const TextStyle(fontSize: 13.5),
                    decoration: _decoration('e.g. Business Bay, Building A', Icons.place_outlined),
                  ),
                ],
              ),
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _K.red50,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: _K.red200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 15, color: _K.red600),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_error!, style: const TextStyle(fontSize: 12, color: _K.red600)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _K.gray500,
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _K.indigo500,
                          disabledBackgroundColor: _K.indigo200,
                          disabledForegroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        onPressed: _saving ? null : _submit,
                        icon: _saving
                            ? const SizedBox(
                                width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Icon(_editing ? Icons.check : Icons.add, size: 16),
                        label: Text(_saving ? 'Saving...' : (_editing ? 'Save Changes' : 'Create Site')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Stat strip ──────────────────────────────────────────────────────────────

class _StatData {
  const _StatData(this.icon, this.bg, this.fg, this.label, this.value);

  final IconData icon;
  final Color bg;
  final Color fg;
  final String label;
  final String value;
}

/// The three counts in one card, split by thin dividers.
class _StatStrip extends StatelessWidget {
  const _StatStrip({required this.stats});

  final List<_StatData> stats;

  @override
  Widget build(BuildContext context) {
    return _Surface(
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 420;
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < stats.length; i++) ...[
                  if (i > 0) const VerticalDivider(width: 1, thickness: 1, color: _K.gray100),
                  Expanded(child: _Stat(data: stats[i], narrow: narrow)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.data, required this.narrow});

  final _StatData data;

  /// Phones: icon above the text so three fit side by side.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final icon = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: data.bg, borderRadius: BorderRadius.circular(9)),
      child: Icon(data.icon, size: 16, color: data.fg),
    );
    final label = Text(
      data.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.2, color: _K.gray500),
    );
    final value = Text(
      data.value,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.2,
        color: _K.gray900,
        fontFeatures: _T.tabular,
      ),
    );

    return Semantics(
      label: '${data.label}: ${data.value}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [icon, const SizedBox(height: 6), label, value],
              )
            : Row(
                children: [
                  icon,
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, value])),
                ],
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
      label: 'Loading branches',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.all(c.maxWidth >= 640 ? 20 : 12),
                children: [
                  Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 180, r: 6)]),
                  const SizedBox(height: 14),
                  bone(52),
                  const SizedBox(height: 12),
                  bone(360),
                ],
              ),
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
  const _Surface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(side: BorderSide(color: selected ? _K.gray900 : _K.gray200));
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dot != null) ...[
                  Container(width: 6, height: 6, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: selected ? Colors.white : _K.gray600),
                ),
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white70 : _K.gray400,
                    fontFeatures: _T.tabular,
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

/// Single-row empty state: icon, title and an optional action.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, this.action});

  final IconData icon;
  final String title;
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
            child: Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray700)),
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
            const Icon(Icons.error_outline_rounded, size: 16, color: _K.red600),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5, color: _K.red600))),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: _K.red600,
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
