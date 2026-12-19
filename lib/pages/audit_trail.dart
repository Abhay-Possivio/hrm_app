// Port of features/admin/audit/AuditTrailPage.tsx ("Audit Trail", company
// admins only): who did what, to what, and when. 15 per page.
//
// Compact layout:
//   Header (one line): icon · Audit Trail + SYSTEM SECURITY · subtitle · refresh
//   [load-error banner]
//   Logs card: title · count · legend (Create / Update / Delete)
//     wide: table (Actor · Action · Target description · Timestamp)
//     phones: grouped by day; one compact row per action
//   Pagination

import 'package:flutter/material.dart';

import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/attendadmin_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 15;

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
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald600 = Color(0xFF059669);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
}

class _T {
  static const tabular = [FontFeature.tabularFigures()];

  static const title = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900);
  static const subtitle = TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500);
  static const columnHead = TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: _K.gray500);
}

const _cardRadius = 14.0;
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

class _AuditLog {
  const _AuditLog({required this.id, required this.actorName, required this.action, required this.target, required this.createdAt});

  final int id;
  final String actorName;
  final String action;
  final String target;
  final DateTime? createdAt;

  factory _AuditLog.fromJson(Map<String, dynamic> j) => _AuditLog(
        id: j['id'] is num ? (j['id'] as num).toInt() : 0,
        actorName: '${j['actor_name'] ?? ''}',
        action: '${j['action'] ?? ''}',
        target: '${j['target'] ?? ''}',
        createdAt: DateTime.tryParse('${j['created_at'] ?? ''}')?.toLocal(),
      );
}

/// (bg, fg, border) by what the action did.
(Color, Color, Color) _actionColors(String action) {
  if (action.contains('DELETE')) return (_K.red50, _K.red600, _K.red200);
  if (action.contains('CREATE')) return (_K.emerald50, _K.emerald600, _K.emerald200);
  if (action.contains('UPDATE')) return (_K.indigo50, _K.indigo600, _K.indigo200);
  return (_K.gray100, _K.gray400, _K.gray200);
}

IconData _actionIcon(String action) {
  if (action.contains('DELETE')) return Icons.delete_outline_rounded;
  if (action.contains('CREATE')) return Icons.add_circle_outline_rounded;
  if (action.contains('UPDATE')) return Icons.edit_outlined;
  return Icons.bolt_rounded;
}

String _time(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${two(h)}:${two(d.minute)}:${two(d.second)} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

String _date(DateTime d) => '${formatMMM(d)} ${formatDD(d)}, ${d.year}';

/// "Today", "Yesterday", or "Mon, Oct 12, 2026".
String _dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${formatEEE(d)}, ${_date(d)}';
}

// ── Page ────────────────────────────────────────────────────────────────────

class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditTrailPageState();
}

class _AuditTrailPageState extends State<AuditTrailPage> {
  List<_AuditLog> _logs = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadedOnce = false;
  String? _error;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await attendanceAdminService.fetchAuditLogs(page: _page);
      if (!mounted || id != _loadId) return;
      setState(() {
        _logs = [for (final r in res.results) _AuditLog.fromJson(r)];
        _total = res.count;
      });
    } catch (err) {
      // Keep what's shown; retry from the banner or pull down.
      if (mounted && id == _loadId) setState(() => _error = apiError(err, 'Could not load audit logs.'));
    } finally {
      if (mounted && id == _loadId) {
        setState(() {
          _loading = false;
          _loadedOnce = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loadedOnce) return const _PageSkeleton();

    return RefreshIndicator(
      color: _K.indigo500,
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sm = constraints.maxWidth >= 640;
          final md = constraints.maxWidth >= 768;
          final gap = sm ? 14.0 : 12.0;

          final sections = <Widget>[
            _header(wide: sm),
            if (_error != null) _Banner(message: _error!, onRetry: _load),
            _logsCard(wide: md),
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
            color: _K.red50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.red200),
          ),
          child: const Icon(Icons.history_rounded, size: 18, color: _K.red600),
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
                        'Audit Trail',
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
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: _K.red50,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _K.red200),
                    ),
                    child: const Text(
                      'SYSTEM SECURITY',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.red600),
                    ),
                  ),
                ],
              ),
              const Text(
                'Track all administrative actions and system modifications',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _T.subtitle,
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
            fixedSize: const Size(36, 36),
            minimumSize: const Size(36, 36),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          onPressed: _loading ? null : _load,
          icon: _loading
              ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh_rounded, size: 18, color: _K.gray600),
        ),
      ],
    );
  }

  // ── Logs ──

  Widget _logsCard({required bool wide}) {
    final from = _total == 0 ? 0 : (_page - 1) * _pageSize + 1;
    final to = (_page - 1) * _pageSize + _logs.length;

    final rows = <Widget>[];
    if (_logs.isEmpty) {
      rows.add(
        const Padding(
          padding: EdgeInsets.all(12),
          child: _EmptyState(
            icon: Icons.verified_user_outlined,
            title: 'No audit logs found',
            message: 'Administrative actions will appear here as they happen.',
          ),
        ),
      );
    } else if (wide) {
      for (var i = 0; i < _logs.length; i++) {
        if (i > 0) rows.add(_divider);
        rows.add(_LogRow(log: _logs[i], wide: true));
      }
    } else {
      // Phones: group under the day.
      String? day;
      for (final log in _logs) {
        final label = log.createdAt != null ? _dayLabel(log.createdAt!) : 'Unknown date';
        if (label != day) {
          day = label;
          rows.add(_DayHeader(label: label));
        } else {
          rows.add(const Padding(padding: EdgeInsets.only(left: 48), child: _divider));
        }
        rows.add(_LogRow(log: log, wide: false));
      }
    }

    return _Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Activity log', style: _T.title),
                        if (_total > 0)
                          TextSpan(
                            text: '  $from–$to of $_total',
                            style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _T.tabular),
                          ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (wide) const _Legend(),
              ],
            ),
          ),
          SizedBox(
            height: 2,
            child: _loading
                ? const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50)
                : const ColoredBox(color: _K.gray100),
          ),
          if (wide && _logs.isNotEmpty)
            Container(
              color: _K.gray50,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: _tableRow(
                actor: const Text('ACTOR', style: _T.columnHead),
                action: const Text('ACTION', style: _T.columnHead),
                target: const Text('TARGET DESCRIPTION', style: _T.columnHead),
                when: const Text('TIMESTAMP', textAlign: TextAlign.right, style: _T.columnHead),
              ),
            ),
          AnimatedOpacity(
            opacity: _loading && _logs.isNotEmpty ? 0.55 : 1,
            duration: const Duration(milliseconds: 150),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
          if (_total > _pageSize)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _K.gray100))),
              child: PaginationBar(
                page: _page,
                total: _total,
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
}

// ── One log entry ───────────────────────────────────────────────────────────

Widget _tableRow({required Widget actor, required Widget action, required Widget target, required Widget when}) {
  return Row(
    children: [
      Expanded(flex: 3, child: actor),
      const SizedBox(width: 12),
      Expanded(flex: 3, child: action),
      const SizedBox(width: 12),
      Expanded(flex: 5, child: target),
      const SizedBox(width: 12),
      Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: when)),
    ],
  );
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log, required this.wide});

  final _AuditLog log;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = _actionColors(log.action);
    final d = log.createdAt;
    final actionText = log.action.replaceAll('_', ' ').toUpperCase();

    final avatar = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: _K.gray100, borderRadius: BorderRadius.circular(8)),
      child: const Icon(Icons.person_outline, size: 15, color: _K.gray500),
    );

    final actorName = Text(
      log.actorName.isEmpty ? 'System' : log.actorName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3, color: _K.gray900),
    );

    final action = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_actionIcon(log.action), size: 11, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              actionText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: fg),
            ),
          ),
        ],
      ),
    );

    final target = Tooltip(
      message: log.target,
      waitDuration: const Duration(milliseconds: 500),
      child: Text(
        log.target,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, height: 1.35, color: _K.gray600),
      ),
    );

    final semantics = '${log.actorName}, $actionText, ${log.target}${d != null ? ', ${_date(d)} at ${_time(d)}' : ''}';

    if (wide) {
      return Semantics(
        container: true,
        label: semantics,
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: _tableRow(
            actor: Row(children: [avatar, const SizedBox(width: 8), Expanded(child: actorName)]),
            action: Align(alignment: Alignment.centerLeft, child: action),
            target: target,
            when: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  d != null ? _time(d) : '',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: _K.gray700,
                  ),
                ),
                Text(d != null ? _date(d) : '', style: const TextStyle(fontSize: 10.5, height: 1.3, color: _K.gray400)),
              ],
            ),
          ),
        ),
      );
    }

    // Phone: avatar · actor + action · target · time (the day is the group header).
    return Semantics(
      container: true,
      label: semantics,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: actorName),
                      const SizedBox(width: 6),
                      Flexible(child: action),
                    ],
                  ),
                  const SizedBox(height: 2),
                  target,
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              d != null ? _time(d) : '',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _K.gray50,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Semantics(
        header: true,
        child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500)),
      ),
    );
  }
}

/// What the action colors mean.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11, color: _K.gray500)),
          ],
        );
    return Wrap(
      spacing: 10,
      children: [
        item(_K.emerald600, 'Create'),
        item(_K.indigo600, 'Update'),
        item(_K.red600, 'Delete'),
      ],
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
      label: 'Loading audit trail',
      child: Column(
        children: [
          const LinearProgressIndicator(minHeight: 2, color: _K.indigo500, backgroundColor: _K.indigo50),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.all(c.maxWidth >= 640 ? 20 : 12),
                children: [
                  Row(children: [bone(36, w: 36, r: 10), const SizedBox(width: 10), bone(16, w: 150, r: 6)]),
                  const SizedBox(height: 14),
                  bone(460),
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

/// Single-row empty state.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, this.message});

  final IconData icon;
  final String title;
  final String? message;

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
                if (message != null)
                  Text(message!, style: const TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500)),
              ],
            ),
          ),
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
