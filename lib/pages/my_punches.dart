// My Punches (Mobile_App_API_Guide §5, GET punches/): the employee's own
// mobile punches, accepted and blocked, with a status such as "Sent late"
// or "Under review". Punches still waiting in the offline queue are listed
// at the top.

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
  static const indigo600 = Color(0xFF4F46E5);
}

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

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 24 : 16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('My punches', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _K.gray900)),
                    const SizedBox(height: 4),
                    const Text('Clock-ins and clock-outs made from the app.', style: TextStyle(fontSize: 13, color: _K.gray500)),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final d in const [7, 30, 62])
                          ChoiceChip(
                            label: Text('Last $d days'),
                            selected: _days == d,
                            selectedColor: _K.indigo50,
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _days == d ? _K.indigo600 : _K.gray600,
                            ),
                            onSelected: (_) {
                              setState(() => _days = d);
                              _load();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (queued > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _K.amber50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _K.amber200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_off_rounded, size: 18, color: _K.amber800),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '$queued punch${queued == 1 ? '' : 'es'} waiting to send. '
                                "They'll appear here once they reach the server.",
                                style: const TextStyle(fontSize: 13, color: _K.amber800),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_loading && _punches.isEmpty)
                      const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                    else if (_error != null && _punches.isEmpty)
                      _Empty(icon: Icons.cloud_off_outlined, text: _error!)
                    else if (_punches.isEmpty)
                      const _Empty(icon: Icons.history_rounded, text: 'No punches from the app in this period.')
                    else
                      for (final entry in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                          child: Text(
                            _dayLabel(entry.key),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: _K.gray500),
                          ),
                        ),
                        Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _K.gray200),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < entry.value.length; i++)
                                _PunchRow(punch: entry.value[i], divider: i < entry.value.length - 1),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(border: divider ? const Border(bottom: BorderSide(color: _K.gray100)) : null),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isIn ? _K.emerald50 : _K.amber50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isIn ? _K.emerald200 : _K.amber200),
            ),
            child: Text(
              p.punchType,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isIn ? _K.emerald600 : _K.amber600),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        fmtWallTime(p.timestamp),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _K.gray900),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: status.bg,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: status.border),
                      ),
                      child: Text(status.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: status.fg)),
                    ),
                  ],
                ),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      detail,
                      style: TextStyle(fontSize: 12.5, height: 1.35, color: blocked ? _K.red700 : _K.gray500),
                    ),
                  ),
                if (chips.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final c in chips)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(6), border: Border.all(color: _K.gray200)),
                            child: Text(c, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray600)),
                          ),
                      ],
                    ),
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
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(14), border: Border.all(color: _K.gray100)),
      child: Column(
        children: [
          Icon(icon, size: 32, color: _K.gray400),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: _K.gray500)),
        ],
      ),
    );
  }
}