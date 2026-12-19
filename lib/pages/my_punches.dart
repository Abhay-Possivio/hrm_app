// My Punches (Mobile_App_API_Guide §5, GET punches/): the employee's own
// mobile punches, accepted and blocked, with a status such as "Sent late"
// or "Under review". Punches still waiting in the offline queue are listed
// at the top.
//
// Compact layout:
//   Header (one line): icon · My punches · subtitle | period tabs (7 / 30 / 62 days)
//   [offline queue note]
//   Day groups: small caps day label · card of rows (IN/OUT badge · time · place · flags | status)

import 'package:flutter/material.dart';

import 'package:hrm_app/mobile/mobile_controller.dart';
import 'package:hrm_app/services/mobile_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber800 = Color(0xFF92400E);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red700 = Color(0xFFB91C1C);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo600 = Color(0xFF4F46E5);
}

const _tabular = [FontFeature.tabularFigures()];

/// How the employee should read a punch: label + colors.
({String label, Color bg, Color fg, Color border}) _status(MyMobilePunch p) {
  if (p.result == 'BLOCKED') {
    return (label: 'Blocked', bg: _K.red50, fg: _K.red700, border: _K.red200);
  }
  if (p.review == 'REJECTED') {
    return (label: 'Rejected by HR', bg: _K.red50, fg: _K.red700, border: _K.red200);
  }
  if (p.review == 'NONE' && p.flags.isNotEmpty) {
    return (label: 'Under review', bg: _K.amber50, fg: _K.amber800, border: _K.amber200);
  }
  return (label: 'Accepted', bg: _K.emerald50, fg: _K.emerald700, border: _K.emerald200);
}

class MyPunchesPage extends StatefulWidget {
  const MyPunchesPage({super.key});

  @override
  State<MyPunchesPage> createState() => _MyPunchesPageState();
}

class _MyPunchesPageState extends State<MyPunchesPage> {
  int _days = 7;
  List<MyMobilePunch> _punches = const [];
  bool _loading = true;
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
      final today = MobileController.instance.serverNow ?? DateTime.now();
      final to = DateTime(today.year, today.month, today.day);
      final from = to.subtract(Duration(days: _days - 1));
      final list = await mobileService.myPunches(from: toDateKey(from), to: toDateKey(to));
      if (mounted && id == _loadId) setState(() => _punches = list);
    } catch (err) {
      if (mounted && id == _loadId) {
        setState(() => _error = isNetworkError(err) ? 'No internet connection.' : apiError(err, 'Could not load your punches.'));
      }
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final queued = MobileController.instance.queuedCount;

    // Group by day, newest first (the server already sorts them).
    final groups = <String, List<MyMobilePunch>>{};
    for (final p in _punches) {
      groups.putIfAbsent(p.timestamp.length >= 10 ? p.timestamp.substring(0, 10) : p.timestamp, () => []).add(p);
    }

    final tabs = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final d in const [7, 30, 62]) ...[
          _Tab(
            label: '$d days',
            semantic: 'Last $d days',
            selected: _days == d,
            onTap: () {
              if (_days == d) return;
              setState(() => _days = d);
              _load();
            },
          ),
          if (d != 62) const SizedBox(width: 4),
        ],
      ],
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 520;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 20 : 12),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                            child: const Icon(Icons.history_rounded, size: 18, color: _K.indigo600),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('My punches',
                                    style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                        color: _K.gray900)),
                                Text('Clock-ins and clock-outs made from the app.',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5, color: _K.gray500)),
                              ],
                            ),
                          ),
                          if (!phone) ...[const SizedBox(width: 8), tabs],
                        ],
                      ),
                      if (phone) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: tabs)],
                      const SizedBox(height: 10),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: LinearProgressIndicator(
                              minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50),
                        ),
                      if (queued > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: _K.amber50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _K.amber200),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.cloud_off_rounded, size: 16, color: _K.amber800),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$queued punch${queued == 1 ? '' : 'es'} waiting to send. '
                                  "They'll appear here once they reach the server.",
                                  style: const TextStyle(fontSize: 12, color: _K.amber800),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (_loading && _punches.isEmpty)
                        const SizedBox.shrink()
                      else if (_error != null && _punches.isEmpty)
                        _Empty(icon: Icons.cloud_off_outlined, text: _error!, onRetry: _load)
                      else if (_punches.isEmpty)
                        const _Empty(icon: Icons.history_rounded, text: 'No punches from the app in this period.')
                      else
                        for (final entry in groups.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 4, 2, 5),
                            child: Row(
                              children: [
                                Text(
                                  _dayLabel(entry.key),
                                  style: const TextStyle(
                                      fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _K.gray500),
                                ),
                                const SizedBox(width: 6),
                                Text('${entry.value.length}',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _K.gray400)),
                              ],
                            ),
                          ),
                          Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _K.gray200),
                            ),
                            child: Column(
                              children: [
                                for (var i = 0; i < entry.value.length; i++)
                                  _PunchRow(punch: entry.value[i], divider: i < entry.value.length - 1),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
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

  static String _dayLabel(String key) {
    final d = parseDateOnly(key);
    if (d == null) return key;
    final today = MobileController.instance.serverNow ?? DateTime.now();
    if (d.year == today.year && d.month == today.month && d.day == today.day) return 'TODAY';
    final y = today.subtract(const Duration(days: 1));
    if (d.year == y.year && d.month == y.month && d.day == y.day) return 'YESTERDAY';
    return '${formatEEE(d)}, ${formatDDMMMYYYY(d)}'.toUpperCase();
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.semantic, required this.selected, required this.onTap});

  final String label;
  final String semantic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? _K.indigo100 : _K.gray200),
    );
    return Semantics(
      label: semantic,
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
            child: ExcludeSemantics(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: selected ? _K.indigo600 : _K.gray600)),
            ),
          ),
        ),
      ),
    );
  }
}

class _PunchRow extends StatelessWidget {
  const _PunchRow({required this.punch, required this.divider});

  final MyMobilePunch punch;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final p = punch;
    final isIn = p.punchType == 'IN';
    final status = _status(p);
    final blocked = p.result == 'BLOCKED';

    // Extra chips: "Sent late" and other reasons it's under review.
    final chips = <String>[
      if (!blocked) ...p.flagLabels,
    ];

    final detail = blocked
        ? (p.message.isNotEmpty ? p.message : p.blockLabel)
        : [
            if (p.locationName.isNotEmpty) p.locationName,
            if (p.review == 'REJECTED' && p.reviewComment.isNotEmpty) 'HR: ${p.reviewComment}',
          ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(border: divider ? const Border(bottom: BorderSide(color: _K.gray100)) : null),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isIn ? _K.emerald50 : _K.amber50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isIn ? _K.emerald200 : _K.amber200),
            ),
            child: Text(
              p.punchType,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: isIn ? _K.emerald600 : _K.amber600),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      fmtWallTime(p.timestamp),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900, fontFeatures: _tabular),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 3,
                        children: [
                          for (final c in chips)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                  color: _K.gray50,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: _K.gray200)),
                              child: Text(c,
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: _K.gray600)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: status.bg,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: status.border),
                      ),
                      child: Text(status.label,
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: status.fg)),
                    ),
                  ],
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    style: TextStyle(fontSize: 11.5, height: 1.35, color: blocked ? _K.red700 : _K.gray500),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, onRetry != null ? 4 : 12, 10),
      decoration: BoxDecoration(
          color: _K.gray50, borderRadius: BorderRadius.circular(12), border: Border.all(color: _K.gray100)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _K.gray400),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: _K.gray500))),
          if (onRetry != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _K.indigo600, visualDensity: VisualDensity.compact),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
