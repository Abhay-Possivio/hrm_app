// Clock In / Out from the phone (Mobile_App_API_Guide §6, screens 1–5 and 7).
//
// Order of what the employee sees:
//   1. First time only: why we need location, then the permission prompt
//   2. Live location on and not yet accepted: the company's notice + "I understand"
//   3. Home: nearest work location ("Inside Head Office" / "You are 40 m away"),
//      GPS accuracy, the big Clock In / Clock Out button, the last punch.
//      The button is greyed out with a short reason when outside the zone,
//      the GPS is weak, or it's too early to clock in.
//   4. After tapping: a result screen (green tick, the server's red message,
//      or "saved, will be sent when you're back online").
// Everything comes from GET config/ (MobileController).
//
// Compact pass: tighter page padding and gaps, a 168 px punch button (still a large touch target),
// smaller location card and last-punch row. Every screen, message and rule is unchanged.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hrm_app/mobile/geo.dart';
import 'package:hrm_app/mobile/mobile_controller.dart';
import 'package:hrm_app/services/mobile_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _explainedKey = 'mobile_location_explained_v1';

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
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const teal600 = Color(0xFF0D9488);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber500 = Color(0xFFF59E0B);
  static const amber600 = Color(0xFFD97706);
  static const amber800 = Color(0xFF92400E);
  static const orange500 = Color(0xFFF97316);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
  static const indigo600 = Color(0xFF4F46E5);
}

class MobilePunchPage extends StatefulWidget {
  const MobilePunchPage({super.key});

  @override
  State<MobilePunchPage> createState() => _MobilePunchPageState();
}

class _MobilePunchPageState extends State<MobilePunchPage> with WidgetsBindingObserver {
  final _controller = MobileController.instance;

  bool? _explained;
  LocationAccess? _access;
  Position? _fix;
  String? _fixError;
  bool _fixing = false;
  bool _busy = false;
  bool _acceptingNotice = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAccess(); // they may have changed it in Settings
      _startTicker();
    } else if (state == AppLifecycleState.paused) {
      _ticker?.cancel();
    }
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _explained = prefs.getBool(_explainedKey) ?? false);
    await _checkAccess();
    _controller.refresh();
    _startTicker();
  }

  /// Re-reads location every 10 s while the screen is open (also re-checks
  /// time-based rules such as the earliest clock-in).
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_access == LocationAccess.ok) _updateFix();
      if (mounted) setState(() {});
    });
  }

  Future<void> _checkAccess({bool request = false}) async {
    final access = await locationAccess(request: request);
    if (!mounted) return;
    setState(() => _access = access);
    if (access == LocationAccess.ok) _updateFix();
  }

  Future<void> _updateFix() async {
    if (_fixing) return;
    _fixing = true;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      if (mounted) {
        setState(() {
          _fix = p;
          _fixError = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _fixError = "Couldn't get your location. Make sure location is on.");
    } finally {
      _fixing = false;
    }
  }

  Future<void> _continueFromExplainer() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_explainedKey, true);
    if (!mounted) return;
    setState(() => _explained = true);
    await _checkAccess(request: true);
  }

  Future<void> _acceptNotice() async {
    setState(() => _acceptingNotice = true);
    final ok = await _controller.acceptNotice();
    if (!mounted) return;
    setState(() => _acceptingNotice = false);
    if (!ok) showToast(context, 'The notice was updated. Please read it again.', error: true);
  }

  Future<void> _punch() async {
    final c = _controller.config;
    if (c == null || _busy) return;
    final punchType = c.clockedIn ? 'OUT' : 'IN';
    setState(() => _busy = true);
    try {
      final fix = await _tryFreshFix(); // a fresh high-accuracy fix taken now
      if (fix == null) {
        if (mounted) showToast(context, "Couldn't get your location. Try again in the open.", error: true);
        return;
      }
      if (mounted) setState(() => _fix = fix);
      final outcome = await _controller.punch(punchType, fix);
      if (!mounted) return;
      if (outcome.kind == PunchOutcomeKind.accepted) HapticFeedback.mediumImpact();
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        // The server's word on IN / OUT wins (see PunchOutcome.punchType).
        builder: (_) => _ResultPage(
            outcome: outcome, punchType: outcome.punchType.isNotEmpty ? outcome.punchType : punchType),
      ));
    } catch (err) {
      if (mounted) showToast(context, apiError(err, 'The punch could not be sent. Try again.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Position?> _tryFreshFix() async {
    try {
      return await freshFix();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (!_controller.started) {
          return const _Message(
            icon: Icons.phonelink_erase_outlined,
            title: "Mobile punch isn't available",
            text: "Your company hasn't turned on clocking in from the app.",
          );
        }
        if (_explained == null || _access == null) return const Center(child: CircularProgressIndicator());

        // 1. First launch: explain, then ask.
        if (!_explained!) return _Explainer(onContinue: _continueFromExplainer);

        // Permission or location services missing.
        if (_access != LocationAccess.ok) {
          return _AccessProblem(
            access: _access!,
            onAllow: () => _checkAccess(request: true),
            onRecheck: _checkAccess,
          );
        }

        final c = _controller.config;
        if (c == null) {
          if (_controller.error != null) {
            return _Message(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load',
              text: _controller.error!,
              action: 'Try again',
              onAction: _controller.refresh,
            );
          }
          return const Center(child: CircularProgressIndicator());
        }

        if (!c.enabled) {
          return _Message(
            icon: Icons.block_outlined,
            title: 'Mobile punch is off',
            text: c.disabledReason.isNotEmpty ? c.disabledReason : 'Mobile punch is not enabled for you. Contact HR.',
            action: 'Refresh',
            onAction: _controller.refresh,
          );
        }

        // 2. Live location notice, once per version.
        if (c.live.enabled && c.live.noticeRequired) {
          return _Notice(text: c.live.noticeText, busy: _acceptingNotice, onAccept: _acceptNotice);
        }

        // 3. Home.
        return _Home(
          config: c,
          fix: _fix,
          fixError: _fixError,
          busy: _busy,
          onPunch: _punch,
          onRefresh: () async {
            await Future.wait([_controller.refresh(), _updateFix()]);
          },
        );
      },
    );
  }
}

// ── 1. Why we need location ─────────────────────────────────────────────────

class _Explainer extends StatelessWidget {
  const _Explainer({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    Widget point(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: _K.emerald50, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: _K.emerald600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
                    const SizedBox(height: 2),
                    Text(text, style: const TextStyle(fontSize: 13, height: 1.45, color: _K.gray600)),
                  ],
                ),
              ),
            ],
          ),
        );

    return _Centered(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [_K.emerald500, _K.teal600]),
              ),
              child: const Icon(Icons.location_on_rounded, size: 36, color: Colors.white),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'This app needs your location',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _K.gray900),
          ),
          const SizedBox(height: 16),
          point(Icons.fingerprint, 'To clock in and out',
              "When you tap Clock In or Clock Out, we check that you're at your work location."),
          point(Icons.schedule, 'Only when you use it',
              'Your location is read when you open this screen or punch. Nothing is collected when you are not clocked in.'),
          point(Icons.share_location_outlined, 'Live location, if your employer turns it on',
              "You'll see a notice first. Sharing only happens while you're clocked in and stops when you clock out."),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _K.emerald600,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: onContinue,
            child: const Text('Continue', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Next, your phone will ask for permission. Choose "While using the app".',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: _K.gray500),
          ),
        ],
      ),
    );
  }
}

class _AccessProblem extends StatelessWidget {
  const _AccessProblem({required this.access, required this.onAllow, required this.onRecheck});

  final LocationAccess access;
  final VoidCallback onAllow;
  final VoidCallback onRecheck;

  @override
  Widget build(BuildContext context) {
    return switch (access) {
      LocationAccess.serviceOff => _Message(
          icon: Icons.location_off_outlined,
          title: 'Location is turned off',
          text: 'Turn on location on your phone to clock in or out.',
          action: 'Turn on location',
          onAction: () async {
            await Geolocator.openLocationSettings();
            onRecheck();
          },
        ),
      LocationAccess.deniedForever => _Message(
          icon: Icons.location_disabled_outlined,
          title: 'Location permission is off',
          text: 'Allow location for this app in Settings to clock in or out.',
          action: 'Open settings',
          onAction: () async {
            await Geolocator.openAppSettings();
            onRecheck();
          },
        ),
      _ => _Message(
          icon: Icons.location_searching,
          title: 'Location permission needed',
          text: 'We check that you are at your work location when you clock in or out.',
          action: 'Allow location',
          onAction: onAllow,
        ),
    };
  }
}

// ── 2. Live location notice ─────────────────────────────────────────────────

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.busy, required this.onAccept});

  final String text;
  final bool busy;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return _Centered(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: _K.emerald50, shape: BoxShape.circle, border: Border.all(color: _K.emerald200)),
              child: const Icon(Icons.share_location_rounded, size: 30, color: _K.emerald600),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Live location',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _K.gray900),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _K.gray50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _K.gray200),
            ),
            child: Text(text, style: const TextStyle(fontSize: 14, height: 1.55, color: _K.gray700)),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _K.emerald600,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: busy ? null : onAccept,
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('I understand', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ── 3. Home ─────────────────────────────────────────────────────────────────

class _Home extends StatelessWidget {
  const _Home({
    required this.config,
    required this.fix,
    required this.fixError,
    required this.busy,
    required this.onPunch,
    required this.onRefresh,
  });

  final MobileConfig config;
  final Position? fix;
  final String? fixError;
  final bool busy;
  final VoidCallback onPunch;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final controller = MobileController.instance;
    final c = config;
    final punchType = c.clockedIn ? 'OUT' : 'IN';
    final gate = controller.gate(fix, fixError: fixError);
    final now = controller.serverNow;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 20 : 12),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Who and when
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.employeeName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: _K.gray900)),
                              Text(
                                [
                                  c.employeeCode,
                                  if (now != null) '${formatEEE(now)}, ${formatDDMMMYYYY(now)}',
                                ].where((s) => s.isNotEmpty).join(' · '),
                                style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                              ),
                            ],
                          ),
                        ),
                        _StatusPill(clockedIn: c.clockedIn),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (c.phoneRegistered && !c.isThisPhone) ...[
                      const _Callout(
                        icon: Icons.phonelink_lock_outlined,
                        text: "This isn't your registered phone. You can still punch, but HR will review it.",
                        bg: _K.amber50,
                        border: _K.amber200,
                        fg: _K.amber800,
                      ),
                      const SizedBox(height: 10),
                    ],

                    _LocationCard(config: c, fix: fix, fixError: fixError, punchType: punchType),
                    const SizedBox(height: 20),

                    // The big button
                    Center(
                      child: _PunchButton(
                        punchType: punchType,
                        enabled: gate.allowed && !busy,
                        busy: busy,
                        onTap: onPunch,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 34,
                      child: Text(
                        busy ? 'Getting your exact location…' : (gate.allowed ? '' : gate.reason ?? ''),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: busy ? _K.gray500 : _K.red600,
                        ),
                      ),
                    ),

                    _LastPunch(last: c.lastPunch),
                    const SizedBox(height: 10),

                    // Links
                    Row(
                      children: [
                        Expanded(
                          child: _LinkButton(
                            icon: Icons.history_rounded,
                            label: 'My punches',
                            onTap: () => context.go('/portal/punch/history'),
                          ),
                        ),
                        if (c.showOwnRoute) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: _LinkButton(
                              icon: Icons.route_outlined,
                              label: 'My route',
                              onTap: () => context.go('/portal/punch/route'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.clockedIn});

  final bool clockedIn;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border, text) = clockedIn
        ? (_K.emerald50, _K.emerald700, _K.emerald200, 'Clocked in')
        : (_K.gray100, _K.gray600, _K.gray200, 'Clocked out');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: clockedIn ? _K.emerald500 : _K.gray400, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.config, required this.fix, required this.fixError, required this.punchType});

  final MobileConfig config;
  final Position? fix;
  final String? fixError;
  final String punchType;

  @override
  Widget build(BuildContext context) {
    final controller = MobileController.instance;
    final fixedLoc = controller.fixedPlace(punchType);
    // A fixed clock-in / clock-out place (Anywhere mode) is checked instead of the nearest zone.
    final zone = fixedLoc != null ? controller.fixedStatus(punchType, fix) : controller.zoneFor(fix);
    final zoneRule = fixedLoc != null || controller.zoneApplies(punchType);

    // Main line
    IconData icon;
    Color color;
    String title;
    String? subtitle;
    if (fix == null) {
      icon = Icons.location_searching;
      color = _K.gray400;
      title = fixError ?? 'Finding your location…';
    } else if (zone != null && zone.inside) {
      icon = Icons.check_circle_rounded;
      color = _K.emerald600;
      title = 'Inside ${zone.location.name}';
      subtitle = zone.location.address.isNotEmpty ? zone.location.address : null;
    } else if (zone != null) {
      icon = zoneRule ? Icons.near_me_disabled_outlined : Icons.near_me_outlined;
      color = zoneRule ? _K.red600 : _K.gray600;
      title = 'You are ${zone.metresAway} m away from ${zone.location.name}';
      subtitle = fixedLoc != null
          ? 'You can only clock ${punchType == 'IN' ? 'in' : 'out'} there.'
          : zoneRule
              ? 'Move closer to clock ${punchType == 'IN' ? 'in' : 'out'}.'
              : null;
    } else if (config.locations.isEmpty && zoneRule) {
      icon = Icons.wrong_location_outlined;
      color = _K.red600;
      title = 'No work location assigned';
      subtitle = 'Contact HR.';
    } else {
      icon = Icons.my_location_rounded;
      color = _K.emerald600;
      title = 'Location found';
    }
    if (fixedLoc != null && zone != null && zone.inside) {
      subtitle = punchType == 'IN' ? 'Your first clock-in of the day must be here.' : 'Clock-outs must be here.';
    }
    if (!zoneRule && fix != null) {
      if (config.mode != 'ANYWHERE') {
        subtitle = 'Clock-out is allowed from anywhere.';
      } else {
        final rules = [
          if (config.inLocation != null) 'first clock-in of the day at ${config.inLocation!.name}',
          if (config.outLocation != null) 'clock-out at ${config.outLocation!.name}',
        ];
        subtitle = rules.isEmpty
            ? 'You can clock in and out from anywhere.'
            : 'This punch can be from anywhere (${rules.join(', ')}).';
      }
    }

    // GPS accuracy
    final accuracy = fix?.accuracy;
    final max = config.maxAccuracyM;
    final (accColor, accText) = accuracy == null
        ? (_K.gray300, 'GPS accuracy: waiting…')
        : accuracy <= max / 2
            ? (_K.emerald500, 'GPS accuracy ±${accuracy.round()} m · Good')
            : accuracy <= max
                ? (_K.amber500, 'GPS accuracy ±${accuracy.round()} m · Fair')
                : (_K.red500, 'GPS accuracy ±${accuracy.round()} m · Weak');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color == _K.gray400 ? _K.gray600 : color)),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle, style: const TextStyle(fontSize: 12, color: _K.gray500)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _K.gray100),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: accColor, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(accText, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _K.gray600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PunchButton extends StatelessWidget {
  const _PunchButton({required this.punchType, required this.enabled, required this.busy, required this.onTap});

  final String punchType;
  final bool enabled;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isIn = punchType == 'IN';
    final colors = !enabled && !busy
        ? const [_K.gray300, _K.gray300]
        : isIn
            ? const [_K.emerald500, _K.teal600]
            : const [_K.amber500, _K.orange500];
    final label = isIn ? 'Clock In' : 'Clock Out';

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: SizedBox(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 168,
          height: 168,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
            boxShadow: [
              if (enabled || busy)
                BoxShadow(color: colors.first.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Center(
                child: busy
                    ? const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(isIn ? Icons.login_rounded : Icons.logout_rounded, size: 38, color: Colors.white),
                          const SizedBox(height: 6),
                          Text(label,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LastPunch extends StatelessWidget {
  const _LastPunch({required this.last});

  final LastPunch? last;

  @override
  Widget build(BuildContext context) {
    final l = last;
    final text = l == null
        ? 'No punches from the app yet.'
        : '${l.punchType == 'IN' ? 'Clocked in' : 'Clocked out'} at ${fmtWallTime(l.timestamp)}'
            '${_day(l.timestamp)}${l.locationName.isNotEmpty ? ' · ${l.locationName}' : ''}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(10), border: Border.all(color: _K.gray100)),
      child: Row(
        children: [
          const Icon(Icons.history_toggle_off_rounded, size: 18, color: _K.gray400),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Last punch  ', style: TextStyle(fontWeight: FontWeight.w700, color: _K.gray700)),
                TextSpan(text: text),
              ]),
              style: const TextStyle(fontSize: 13, color: _K.gray600),
            ),
          ),
        ],
      ),
    );
  }

  /// ", 27 Oct" unless it was today.
  static String _day(String ts) {
    final d = parseWall(ts);
    final today = MobileController.instance.serverNow;
    if (d == null || (today != null && d.year == today.year && d.month == today.month && d.day == today.day)) return '';
    return ', ${formatDDMMM(d)}';
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: _K.gray700,
        side: const BorderSide(color: _K.gray200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: _K.indigo600),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

// ── 4. Result ───────────────────────────────────────────────────────────────

class _ResultPage extends StatelessWidget {
  const _ResultPage({required this.outcome, required this.punchType});

  final PunchOutcome outcome;
  final String punchType;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg, title) = switch (outcome.kind) {
      PunchOutcomeKind.accepted => (
          Icons.check_rounded,
          _K.emerald600,
          _K.emerald100,
          punchType == 'IN' ? 'Clocked in' : 'Clocked out',
        ),
      PunchOutcomeKind.blocked => (Icons.close_rounded, _K.red600, _K.red50, 'Punch not accepted'),
      PunchOutcomeKind.queued => (Icons.cloud_upload_outlined, _K.amber600, _K.amber50, 'Saved on your phone'),
    };

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(icon, size: 64, color: color),
              ),
              const SizedBox(height: 18),
              Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  outcome.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: outcome.kind == PunchOutcomeKind.blocked ? _K.red600 : _K.gray700,
                  ),
                ),
              ),
              if (outcome.kind == PunchOutcomeKind.accepted && outcome.flagged) ...[
                const SizedBox(height: 16),
                const _Callout(
                  icon: Icons.info_outline_rounded,
                  text: 'Your punch was saved. HR will review it.',
                  bg: _K.amber50,
                  border: _K.amber200,
                  fg: _K.amber800,
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _K.gray900,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Small pieces ────────────────────────────────────────────────────────────

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: child)),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.text, this.action, this.onAction});

  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _Centered(
      child: Column(
        children: [
          const SizedBox(height: 18),
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: _K.gray100, shape: BoxShape.circle),
            child: Icon(icon, size: 30, color: _K.gray500),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _K.gray900)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.45, color: _K.gray500)),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _K.emerald600,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: onAction,
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout({required this.icon, required this.text, required this.bg, required this.border, required this.fg});

  final IconData icon;
  final String text;
  final Color bg;
  final Color border;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w500, color: fg))),
        ],
      ),
    );
  }
}