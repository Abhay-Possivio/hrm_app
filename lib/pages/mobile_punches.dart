// Port of features/admin/mobile/MobilePunchesPage.tsx: punches from the
// mobile app. HR (/admin/mobile-punches) reviews flagged punches (accept,
// reject, or trust the new phone); team leads (/team/mobile-punches) see
// their team's punches read only.
//
// Tabs: Flagged (with count) · Blocked · All, a date range (up to 62 days),
// and a search. The web table becomes one compact row per punch.
//
// Compact layout: one-line header · one card with tabs | dates | search (one row on wide screens)
// and a row per punch (IN/OUT + time | who · where · flags | Accept / Reject / Trust phone).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 20;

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
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const sky500 = Color(0xFF0EA5E9);
}

const _tabs = [('flagged', 'Flagged'), ('blocked', 'Blocked'), ('all', 'All')];

const _actionLabel = {'accept': 'Accept', 'reject': 'Reject', 'trust_phone': 'Trust this phone'};

class MobilePunchesPage extends StatefulWidget {
  const MobilePunchesPage({super.key, required this.scope, this.employeeId});

  /// "all" = HR / admin (can review), "team" = team lead (read only).
  final String scope;

  /// Only this employee (from their profile's "View all").
  final int? employeeId;

  @override
  State<MobilePunchesPage> createState() => _MobilePunchesPageState();
}

class _MobilePunchesPageState extends State<MobilePunchesPage> {
  String _tab = 'all';
  late DateTime _to = _today();
  late DateTime _from = _to.subtract(const Duration(days: 6));
  String _query = '';
  Timer? _debounce;
  int _page = 1;

  MobilePunchList? _data;
  bool _loading = true;
  int _loadId = 0;

  bool get _hr => widget.scope == 'all';

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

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
      final data = await mobileAdminService.listPunches(
        scope: widget.scope,
        filter: _tab,
        from: toDateKey(_from),
        to: toDateKey(_to),
        q: _query,
        employeeId: widget.employeeId,
        page: _page,
        pageSize: _pageSize,
      );
      if (mounted && id == _loadId) setState(() => _data = data);
    } catch (err) {
      if (mounted && id == _loadId) showToast(context, apiError(err, 'Could not load mobile punches'), error: true);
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

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = v.trim();
      if (q != _query) _filter(() => _query = q);
    });
  }

  Future<void> _pickDate({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: from ? _to.subtract(const Duration(days: 62)) : _from,
      lastDate: from ? _to : _today(),
    );
    if (picked == null) return;
    _filter(() {
      if (from) {
        _from = picked;
      } else {
        _to = picked;
        if (_to.difference(_from).inDays > 62) _from = _to.subtract(const Duration(days: 62));
      }
    });
  }

  Future<void> _review(AdminMobilePunch p, String action) async {
    final comment = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewDialog(punch: p, action: action),
    );
    if (comment == null || !mounted) return;
    try {
      await mobileAdminService.review(p.id, action, comment: comment);
      if (!mounted) return;
      showToast(
        context,
        action == 'reject'
            ? 'Punch rejected. The day was recalculated.'
            : action == 'trust_phone'
                ? "Phone saved as the employee's phone"
                : 'Punch accepted',
      );
      _load();
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'Action failed'), error: true);
    }
  }

  void _showMap(AdminMobilePunch p) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p.employeeName} · ${p.punchType} at ${fmtWallTime(p.timestamp)}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: _K.gray500),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LocationMap(
                    height: 320,
                    pins: [
                      MapPin(
                        lat: p.latitude!,
                        lng: p.longitude!,
                        label: p.locationName.isEmpty ? 'Punch' : p.locationName,
                        color: p.result == 'BLOCKED' ? _K.red600 : _K.indigo600,
                      ),
                    ],
                    zones: [
                      if ((p.accuracyM ?? 0) > 0)
                        MapZone(lat: p.latitude!, lng: p.longitude!, radius: p.accuracyM!.toDouble(), color: _K.sky500),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${p.locationName.isEmpty ? 'No work location' : p.locationName} · GPS accuracy ±${p.accuracyM ?? '?'} m'
                  '${p.isMock ? ' · fake GPS reported by the phone' : ''}',
                  style: const TextStyle(fontSize: 13, color: _K.gray600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final rows = data?.results ?? const <AdminMobilePunch>[];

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
                for (final (id, label) in _tabs) ...[
                  _Chip(
                    label: id == 'flagged' && data != null ? '$label ${data.flaggedCount}' : label,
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
          final from = _DateBox(label: 'From', date: _from, onTap: () => _pickDate(from: true));
          final to = _DateBox(label: 'To', date: _to, onTap: () => _pickDate(from: false));
          final search = widget.employeeId != null
              ? null
              : TextField(
                  onChanged: _onSearch,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search employee name or code...',
                    hintStyle: const TextStyle(fontSize: 13, color: _K.gray400),
                    prefixIcon: const Icon(Icons.search_rounded, size: 17, color: _K.gray400),
                    isDense: true,
                    filled: true,
                    fillColor: _K.gray50,
                    contentPadding: const EdgeInsets.symmetric(vertical: 9),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _K.gray200),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _K.indigo500),
                    ),
                  ),
                );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(phone ? 12 : 20),
            children: [
              // Title
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _K.indigo50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _K.indigo100),
                    ),
                    child: const Icon(Icons.smartphone_rounded, size: 18, color: _K.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            _hr ? 'Mobile Punches' : 'Team Mobile Punches',
                            style: TextStyle(
                                fontSize: phone ? 17 : 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: _K.gray900),
                          ),
                        ),
                        Text(
                          _hr
                              ? 'Punches from the mobile app. Flagged punches count until you reject them.'
                              : 'Punches your team made from the mobile app. HR reviews flagged punches.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Refresh',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: _K.gray200),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded, size: 18, color: _K.gray600),
                  ),
                ],
              ),
              if (widget.employeeId != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                  decoration: BoxDecoration(
                    color: _K.indigo50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _K.indigo100),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person_outline_rounded, size: 15, color: _K.indigo600),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          rows.isNotEmpty ? 'Showing ${rows.first.employeeName} only' : 'Showing one employee only',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.indigo600),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => context.go(_hr ? '/admin/mobile-punches' : '/team/mobile-punches'),
                        child: const Text('Show everyone', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _K.gray100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Filters
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: wide
                          ? Row(
                              children: [
                                Expanded(child: SizedBox(height: 30, child: tabs)),
                                const SizedBox(width: 8),
                                SizedBox(width: 150, child: from),
                                const SizedBox(width: 6),
                                SizedBox(width: 150, child: to),
                                if (search != null) ...[const SizedBox(width: 8), SizedBox(width: 220, child: search)],
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(height: 30, child: tabs),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(child: from),
                                    const SizedBox(width: 6),
                                    Expanded(child: to),
                                  ],
                                ),
                                if (search != null) ...[const SizedBox(height: 8), search],
                              ],
                            ),
                    ),
                    if (_loading)
                      const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
                    else
                      const Divider(height: 1, thickness: 1, color: _K.gray100),

                    // List
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(_tab == 'flagged' ? Icons.verified_outlined : Icons.smartphone_outlined,
                                size: 18, color: _K.gray400),
                            const SizedBox(width: 10),
                            Text(
                              _loading
                                  ? 'Loading...'
                                  : _tab == 'flagged'
                                      ? 'Nothing to review.'
                                      : 'No mobile punches here.',
                              style: const TextStyle(fontSize: 12.5, color: _K.gray500),
                            ),
                          ],
                        ),
                      )
                    else
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) const Divider(height: 1, thickness: 1, color: _K.gray100),
                        _PunchCard(
                          punch: rows[i],
                          wide: wide,
                          canReview: _hr && rows[i].canReview,
                          onMap: rows[i].hasPoint ? () => _showMap(rows[i]) : null,
                          onAction: (action) => _review(rows[i], action),
                        ),
                      ],
                  ],
                ),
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
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? _K.indigo100 : _K.gray200),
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selected ? _K.indigo600 : _K.gray600)),
          ),
        ),
      ),
    );
  }
}

/// One punch as a compact row: IN/OUT + time | who, where, flags | review actions.
class _PunchCard extends StatelessWidget {
  const _PunchCard({
    required this.punch,
    required this.wide,
    required this.canReview,
    required this.onMap,
    required this.onAction,
  });

  final AdminMobilePunch punch;
  final bool wide;
  final bool canReview;
  final VoidCallback? onMap;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final p = punch;
    final isIn = p.punchType == 'IN';
    final day = parseDateOnly(p.timestamp);
    final blocked = p.result == 'BLOCKED';

    final when = SizedBox(
      width: 74,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Tag(
                text: p.punchType,
                bg: isIn ? _K.emerald50 : _K.amber50,
                fg: isIn ? _K.emerald700 : _K.amber700,
                border: isIn ? _K.emerald200 : _K.amber200,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(fmtWallTime(p.timestamp),
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: _K.gray900, fontFeatures: [FontFeature.tabularFigures()])),
          if (day != null)
            Text('${formatEEE(day)}, ${formatDDMMM(day)}', style: const TextStyle(fontSize: 10.5, color: _K.gray500)),
        ],
      ),
    );

    final status = blocked
        ? [_Tag(text: 'Blocked · ${p.blockLabel}', bg: _K.red50, fg: _K.red700, border: _K.red200)]
        : p.flags.isNotEmpty
            ? [for (final f in p.flagLabels) _Tag(text: f, bg: _K.amber50, fg: _K.amber700, border: _K.amber200)]
            : const [_Tag(text: 'OK', bg: _K.emerald50, fg: _K.emerald700, border: _K.emerald200)];

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(p.employeeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.gray900)),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text('${p.employeeCode} · ${p.branchName}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
            ),
          ],
        ),
        const SizedBox(height: 3),
        // Where and which phone
        Wrap(
          spacing: 10,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onMap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.place_outlined, size: 13, color: onMap != null ? _K.indigo600 : _K.gray400),
                  const SizedBox(width: 2),
                  Text(
                    p.locationName.isNotEmpty ? p.locationName : (onMap != null ? 'Show on map' : 'No location'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: onMap != null ? _K.indigo600 : _K.gray500,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${p.distanceM != null ? '${p.distanceM} m from centre · ' : ''}±${p.accuracyM ?? '?'} m GPS',
              style: const TextStyle(fontSize: 11, color: _K.gray500),
            ),
            if (p.phone != null && p.phone!.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.smartphone_rounded, size: 12, color: _K.gray400),
                  const SizedBox(width: 2),
                  Text(p.phone!, style: const TextStyle(fontSize: 11, color: _K.gray600)),
                ],
              ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: status),
        if (blocked && p.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(p.message, style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
          ),
        if (p.review != 'NONE')
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              '${p.review == 'ACCEPTED' ? 'Accepted' : 'Rejected'} by ${p.reviewedBy ?? 'HR'}'
              '${p.reviewComment.isNotEmpty ? ' · ${p.reviewComment}' : ''}',
              style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: _K.gray500),
            ),
          ),
      ],
    );

    // Actions (HR only)
    final actions = !canReview
        ? null
        : Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (p.flags.contains('DIFFERENT_PHONE'))
                _ActionButton(
                  icon: Icons.verified_user_outlined,
                  label: 'Trust phone',
                  color: _K.indigo600,
                  onTap: () => onAction('trust_phone'),
                ),
              _ActionButton(
                icon: Icons.close_rounded,
                label: 'Reject',
                color: _K.red600,
                onTap: () => onAction('reject'),
              ),
              _ActionButton(
                icon: Icons.check_rounded,
                label: 'Accept',
                color: _K.emerald600,
                onTap: () => onAction('accept'),
              ),
            ],
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              when,
              const SizedBox(width: 10),
              Expanded(child: details),
              if (wide && actions != null) ...[const SizedBox(width: 10), actions],
            ],
          ),
          if (!wide && actions != null) ...[
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        ],
      ),
    );
  }
}

/// Confirm an accept / reject / trust, with an optional comment. Pops the
/// comment ('' when empty) or null when cancelled.
class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.punch, required this.action});

  final AdminMobilePunch punch;
  final String action;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.punch;
    final action = widget.action;
    final reject = action == 'reject';
    final explain = reject
        ? 'The punch is removed from attendance and the day is recalculated. The employee is notified.'
        : action == 'trust_phone'
            ? "This phone becomes the employee's registered phone and the punch is accepted."
            : 'The punch stays in attendance and is marked as checked.';

    return AlertDialog(
      title: Text('${_actionLabel[action]}: mobile punch'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.employeeName, style: const TextStyle(fontWeight: FontWeight.w700, color: _K.gray900)),
                  Text(
                    '${p.punchType == 'IN' ? 'Clock-in' : 'Clock-out'} at ${fmtWallTime(p.timestamp)}'
                    '${p.locationName.isNotEmpty ? ' · ${p.locationName}' : ''}',
                    style: const TextStyle(fontSize: 13, color: _K.gray600),
                  ),
                  if (p.flagLabels.isNotEmpty)
                    Text(p.flagLabels.join(', '), style: const TextStyle(fontSize: 12, color: _K.amber700)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(explain, style: const TextStyle(fontSize: 13, height: 1.4, color: _K.gray700)),
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Comment (optional)', border: OutlineInputBorder()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: reject ? _K.red600 : _K.emerald600),
          onPressed: () => Navigator.of(context).pop(_comment.text.trim()),
          child: Text(_actionLabel[action]!),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.35)),
        visualDensity: VisualDensity.compact,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.label, required this.date, required this.onTap});

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label ${formatDDMMMYYYY(date)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _K.gray50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.gray200),
          ),
          child: Row(
            children: [
              Text('$label  ', style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
              Expanded(
                child: Text(formatDDMMMYYYY(date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray900)),
              ),
              const Icon(Icons.calendar_today_outlined, size: 14, color: _K.gray400),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.bg, required this.fg, required this.border});

  final String text;
  final Color bg;
  final Color fg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: border)),
      child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}