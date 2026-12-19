// Port of features/admin/dashboard/CompanyAdminDashboard.tsx
// (the "/" screen for company admins).
//
// LiveDashboardView handles loading, polling and spacing; this file supplies
// the sections. The live feed, violations and trends cards are the shared
// ones from live_dash.dart.
//
// Compact layout:
//   Header (one line): badge · Enterprise Console + ROOT CONTROL · subtitle · enterprise identity
//   MANAGEMENT HUB      one-row action card (Provision HR / IT Staff → Access Control)
//   ENTERPRISE ASSETS   4 equal-height metric cards (2×2 on phones), tap to open
//   Operational overview (rate + bar + note) | Live feed      (side by side on wide screens)
//   Intelligence & violation feed
//   PERFORMANCE TRENDS  trends chart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/dashboard/live_dash.dart';
import 'package:hrm_app/components/ui/app_card.dart';
import 'package:hrm_app/services/admindash_service.dart';

const _tabular = [FontFeature.tabularFigures()];

class CompanyAdminDashboard extends StatelessWidget {
  const CompanyAdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return LiveDashboardView(
      gap: 16,
      sections: (context, data, width, openPunchLog) {
        final sm = width >= 640;
        final md = width >= 768;
        final lg = width >= 1024;

        final overview = _OperationalOverview(
          attendanceRate: data.kpis.attendanceRate,
          present: data.kpis.presentToday,
          total: data.kpis.totalEmployees,
        );
        final feed = LiveFeedCard(
          punches: data.recentPunches,
          onViewAll: openPunchLog,
          subtitle: 'Real-time Stream',
          titleSize: 14,
          maxHeight: 300,
          showDeviceIcon: true,
        );

        return [
          _Header(wide: sm),

          // Management hub
          const _Section(
            title: 'Management Hub',
            color: DashK.indigo500,
            child: _ActionCard(
              title: 'Provision HR / IT Staff',
              description: 'Create secure login credentials for branch administrators and department heads.',
              icon: Icons.person_add_alt_1_outlined,
              route: '/admin/users',
              cta: 'Access Control',
            ),
          ),

          // Enterprise assets
          _Section(
            title: 'Enterprise Assets',
            color: DashK.emerald500,
            child: DashGrid(
              columns: md ? 4 : 2,
              gap: 10,
              children: [
                _MetricCard(
                  label: 'Functional Branches',
                  value: data.branchStats.length,
                  icon: Icons.apartment,
                  color: _MetricColor.blue,
                  route: '/admin/branches',
                ),
                _MetricCard(
                  label: 'Hardware Fleet',
                  value: data.fleet.totalDevices,
                  icon: Icons.smartphone,
                  color: _MetricColor.indigo,
                  route: '/admin/devices',
                  subValue: '${data.fleet.onlineDevices} Active Now',
                  subValueColor: data.fleet.onlineDevices > 0 ? DashK.emerald600 : null,
                ),
                _MetricCard(
                  label: 'Total Workforce',
                  value: data.kpis.totalEmployees,
                  icon: Icons.groups_outlined,
                  color: _MetricColor.purple,
                  route: '/admin/employees',
                  subValue: 'Registered Profiles',
                ),
                _MetricCard(
                  label: 'Present Staff',
                  value: data.kpis.presentToday,
                  icon: Icons.how_to_reg_outlined,
                  color: _MetricColor.emerald,
                  route: '/admin/attendance',
                  subValue: 'Active On-Site',
                ),
              ],
            ),
          ),

          // Recent highlights: overview + live feed (side by side on wide screens)
          if (lg)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: overview),
                const SizedBox(width: 14),
                Expanded(flex: 3, child: feed),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [overview, const SizedBox(height: 12), feed],
            ),

          ViolationsCard(
            violations: data.recentViolations,
            wide: sm,
            title: 'Intelligence & Violation Feed',
            subtitle: 'Real-time Exception Detection Across All Branches',
          ),

          // Performance trends
          _Section(
            title: 'Performance Trends',
            color: DashK.purple500,
            child: TrendsCard(
              subtitle: 'Daily headcount by status with the attendance rate, all branches',
              chartHeight: 260,
              boxedIcon: true,
              padding: EdgeInsets.all(sm ? 16 : 12),
            ),
          ),
        ];
      },
    );
  }
}

// ── Header ──────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [DashK.indigo500, DashK.purple600],
            ),
            boxShadow: [
              BoxShadow(color: DashK.indigo500.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3)),
            ],
          ),
          child: const Icon(Icons.verified_user_outlined, size: 18, color: Colors.white),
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
                        'Enterprise Console',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: wide ? 19 : 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          height: 1.25,
                          color: DashK.gray900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: DashK.indigo50,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: DashK.indigo200),
                    ),
                    child: const Text(
                      'ROOT CONTROL',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: DashK.indigo600,
                      ),
                    ),
                  ),
                ],
              ),
              const Text(
                'Global management and provision center',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, height: 1.3, color: DashK.gray500),
              ),
            ],
          ),
        ),
        if (wide) ...[
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'ENTERPRISE IDENTITY',
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: DashK.gray400),
              ),
              SizedBox(height: 1),
              Text(
                'GLOBAL ROOT NODE',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: DashK.gray900),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Section label ───────────────────────────────────────────────────────────

/// Small uppercase label with a colored bar, then the section's content.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.color, required this.child});

  final String title;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Row(
            children: [
              Container(
                width: 3,
                height: 13,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
              ),
              const SizedBox(width: 7),
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: DashK.gray500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

// ── Management hub action card ──────────────────────────────────────────────

/// One row: icon · title + description · call to action (stacked on narrow screens).
class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.route,
    required this.cta,
  });

  final String title;
  final String description;
  final IconData icon;
  final String route;
  final String cta;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);

    final ctaRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          cta,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: DashK.indigo600),
        ),
        const SizedBox(width: 4),
        const Icon(Icons.arrow_forward, size: 14, color: DashK.indigo600),
      ],
    );

    return Semantics(
      button: true,
      label: '$title. $description $cta',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.go(route),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: DashK.indigo200),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [DashK.indigo50, DashK.indigo100.withValues(alpha: 0.5)],
              ),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                children: [
                  // Faded icon in the corner
                  Positioned(
                    right: -14,
                    bottom: -18,
                    child: Icon(icon, size: 84, color: DashK.indigo500.withValues(alpha: 0.06)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final narrow = c.maxWidth < 480;
                        final text = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                                color: DashK.gray900,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, height: 1.4, color: DashK.gray500),
                            ),
                            if (narrow) ...[const SizedBox(height: 6), ctaRow],
                          ],
                        );
                        return Row(
                          crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: DashK.indigo200),
                              ),
                              child: Icon(icon, size: 18, color: DashK.indigo600),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: text),
                            if (!narrow) ...[
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: DashK.indigo200),
                                ),
                                child: ctaRow,
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Enterprise asset metric cards ───────────────────────────────────────────

enum _MetricColor {
  blue(Color(0xFF3B82F6), Color(0xFFEFF6FF), Color(0xFFBFDBFE)),
  indigo(Color(0xFF6366F1), Color(0xFFEEF2FF), Color(0xFFC7D2FE)),
  purple(Color(0xFFA855F7), Color(0xFFFAF5FF), Color(0xFFE9D5FF)),
  emerald(Color(0xFF10B981), Color(0xFFECFDF5), Color(0xFFA7F3D0));

  const _MetricColor(this.fg, this.bg, this.border);

  final Color fg;
  final Color bg;
  final Color border;
}

/// Icon + label/value on one row, one footer line; tap to open the page.
class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.route,
    this.subValue,
    this.subValueColor,
  });

  final String label;
  final int value;
  final IconData icon;
  final _MetricColor color;
  final String route;
  final String? subValue;
  final Color? subValueColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Semantics(
      button: true,
      label: '$label: $value${subValue != null ? ', $subValue' : ''}. Open',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.go(route),
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    DashIconBox(
                      bg: color.bg,
                      border: color.border,
                      radius: 8,
                      child: Icon(icon, size: 16, color: color.fg),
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
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: DashK.gray500,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$value',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.2,
                                color: DashK.gray900,
                                fontFeatures: _tabular,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.north_east, size: 14, color: DashK.gray300),
                  ],
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 14,
                  child: subValue == null
                      ? null
                      : Text(
                          subValue!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: subValueColor ?? DashK.gray400,
                            fontFeatures: _tabular,
                          ),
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

// ── Operational overview ────────────────────────────────────────────────────

class _OperationalOverview extends StatelessWidget {
  const _OperationalOverview({required this.attendanceRate, required this.present, required this.total});

  final double attendanceRate;
  final int present;
  final int total;

  @override
  Widget build(BuildContext context) {
    final rate = attendanceRate.clamp(0, 100).toDouble();
    final (rateColor, barColor) = rate >= 90
        ? (DashK.emerald600, DashK.emerald500)
        : rate >= 75
            ? (DashK.yellow600, DashK.yellow500)
            : (DashK.red600, DashK.red500);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Operational Overview',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: DashK.gray900),
                ),
              ),
              _BarsIcon(),
            ],
          ),
          const SizedBox(height: 10),

          // Rate at a glance
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${attendanceRate.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  height: 1.1,
                  color: rateColor,
                  fontFeatures: _tabular,
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'attendance  ·  $present/$total present',
                  style: const TextStyle(fontSize: 11.5, color: DashK.gray500, fontFeatures: _tabular),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'Attendance rate ${attendanceRate.toStringAsFixed(1)} percent',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 5,
                child: Stack(
                  children: [
                    const Positioned.fill(child: ColoredBox(color: DashK.gray100)),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: rate / 100),
                      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (_, f, __) => FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: f,
                        heightFactor: 1,
                        child: ColoredBox(color: barColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12.5, height: 1.5, color: DashK.gray500),
              children: [
                const TextSpan(text: 'Your enterprise is currently operating with an attendance rate of '),
                TextSpan(
                  text: '${attendanceRate.toStringAsFixed(1)}%',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: DashK.emerald600),
                ),
                const TextSpan(
                  text: '. All branch synchronization nodes are currently responding within '
                      'acceptable latency thresholds.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: DashK.gray50,
              foregroundColor: DashK.gray600,
              side: const BorderSide(color: DashK.gray200),
              minimumSize: const Size.fromHeight(36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            ),
            onPressed: () => context.go('/admin/attendance'),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Operational Dashboard',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                SizedBox(width: 6),
                Icon(Icons.arrow_forward, size: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The four little pulsing bars beside "Operational Overview".
class _BarsIcon extends StatelessWidget {
  const _BarsIcon();

  @override
  Widget build(BuildContext context) {
    Widget bar(double height, double alpha, int delayMs) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: DashPulse(
            delay: Duration(milliseconds: delayMs),
            child: Container(
              width: 3,
              height: height,
              decoration: BoxDecoration(
                color: DashK.indigo500.withValues(alpha: alpha),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        );

    return ExcludeSemantics(
      child: SizedBox(
        height: 18,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [bar(9, 0.4, 0), bar(15, 0.6, 200), bar(18, 1, 400), bar(12, 0.3, 100)],
        ),
      ),
    );
  }
}
