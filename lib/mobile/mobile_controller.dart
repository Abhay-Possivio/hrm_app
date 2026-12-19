// The brain of mobile punch. Everything comes from GET config/: it's
// refreshed when the app opens or comes back to the front, and after every
// punch. Live tracking is started / stopped from config's live_tracking.active.
//
// Offline queue: a punch that can't reach the server is saved (in order, per
// user, with its original tap time and client_uuid) and sent automatically
// when the connection is back. The server answers the same client_uuid only
// once, so retries never create duplicates.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hrm_app/mobile/geo.dart';
import 'package:hrm_app/mobile/tracking_service.dart';
import 'package:hrm_app/services/mobile_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _queueKey = 'mobile_punch_queue_v1';

enum PunchOutcomeKind { accepted, blocked, queued }

class PunchOutcome {
  const PunchOutcome(this.kind, this.message,
      {this.flagged = false, this.locationName = '', this.punchTime = '', this.punchType = ''});

  final PunchOutcomeKind kind;

  /// IN or OUT as the server recorded it: an IN while already clocked in (e.g. on the device) becomes
  /// a clock-out, and a double tap gets the earlier punch back. Empty when queued offline.
  final String punchType;
  final String message;
  final bool flagged;
  final String locationName;
  final String punchTime;
}

/// Whether the big button can be pressed, and if not, why.
class PunchGate {
  const PunchGate(this.allowed, [this.reason]);

  final bool allowed;
  final String? reason;
}

/// Where the phone is relative to the nearest work location.
class ZoneStatus {
  const ZoneStatus({required this.location, required this.distanceM, required this.inside});

  final WorkLocation location;
  final double distanceM;
  final bool inside;

  /// Metres to the edge of the zone (0 when inside).
  int get metresAway => inside ? 0 : (distanceM - location.radiusM).ceil().clamp(1, 1 << 30).toInt();
}

class MobileController extends ChangeNotifier with WidgetsBindingObserver {
  MobileController._();

  static final instance = MobileController._();

  String? _user;
  bool _observing = false;
  Timer? _flushTimer;

  MobileConfig? config;
  DateTime? _fetchedAt;
  bool loading = false;
  String? error;

  List<PunchRequest> _queue = [];
  bool _flushing = false;
  final List<String> _flushMessages = [];

  /// Started for a signed-in user whose company has mobile punch.
  bool get started => _user != null;

  /// Punches waiting to be sent for the current user.
  int get queuedCount => _queue.where((q) => q.user == _user).length;

  /// The server's clock now, estimated from the last config.
  DateTime? get serverNow {
    final t = parseWall(config?.serverTime);
    if (t == null || _fetchedAt == null) return null;
    return t.add(DateTime.now().difference(_fetchedAt!));
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Called when a portal page opens for a user with the module on.
  Future<void> start(String username) async {
    if (_user == username) return;
    if (_user != null) await signOut();
    _user = username;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    await _loadQueue();
    _flushTimer = Timer.periodic(const Duration(seconds: 30), (_) => flush());
    await refresh();
  }

  /// Signed out: stop tracking and forget the session (queued punches stay
  /// saved for that user and are sent next time they sign in).
  Future<void> signOut() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    _user = null;
    config = null;
    error = null;
    await TrackingService.instance.signOut();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && started) refresh();
  }

  // ── Config ────────────────────────────────────────────────────────────────

  Future<void> refresh() async {
    if (!started || loading) return;
    loading = true;
    notifyListeners();
    try {
      final c = await mobileService.config();
      config = c;
      _fetchedAt = DateTime.now();
      error = null;
      _applyTracking(c);
    } catch (err) {
      error = isNetworkError(err) ? 'No internet connection.' : apiError(err, 'Could not load mobile punch.');
    } finally {
      loading = false;
      notifyListeners();
    }
    flush();
  }

  void _applyTracking(MobileConfig c) {
    final user = _user;
    if (user == null) return;
    if (c.enabled && c.live.active) {
      TrackingService.instance.start(user, c.live.intervalMin);
    } else {
      TrackingService.instance.stop(dropPending: !c.clockedIn);
    }
  }

  /// Accept the live-location notice; reloads config either way.
  Future<bool> acceptNotice() async {
    final c = config;
    if (c == null) return false;
    try {
      await mobileService.acceptNotice(c.live.noticeVersion);
      await refresh();
      return true;
    } catch (_) {
      await refresh(); // 400: the text changed, show the new one
      return false;
    }
  }

  // ── Button rules (for usability only; the server decides) ─────────────────

  ZoneStatus? zoneFor(Position? fix) {
    final c = config;
    if (c == null || fix == null || c.locations.isEmpty) return null;
    ZoneStatus? best;
    for (final loc in c.locations) {
      final d = distanceM(fix.latitude, fix.longitude, loc.latitude, loc.longitude);
      final s = ZoneStatus(location: loc, distanceM: d, inside: insideZone(d, loc.radiusM, fix.accuracy));
      if (best == null || d - loc.radiusM < best.distanceM - best.location.radiusM) best = s;
    }
    return best;
  }

  /// Anywhere mode with a fixed place: the day's first clock-in must be at the clock-in place,
  /// clock-outs at the clock-out place. Other punches (back from a break) stay free.
  WorkLocation? fixedPlace(String punchType) {
    final c = config;
    if (c == null || c.mode != 'ANYWHERE') return null;
    if (punchType == 'OUT') return c.outLocation;
    final firstOfDay = c.punchStatus.isEmpty || c.punchStatus == 'NO_PUNCH';
    return firstOfDay ? c.inLocation : null;
  }

  /// Where the phone is relative to the fixed place of this punch, if there is one.
  ZoneStatus? fixedStatus(String punchType, Position? fix) {
    final loc = fixedPlace(punchType);
    if (loc == null || fix == null) return null;
    final d = distanceM(fix.latitude, fix.longitude, loc.latitude, loc.longitude);
    return ZoneStatus(location: loc, distanceM: d, inside: insideZone(d, loc.radiusM, fix.accuracy));
  }

  /// The zone rule applies to this punch type.
  bool zoneApplies(String punchType) {
    final c = config;
    if (c == null || c.mode != 'ZONE') return false;
    return punchType == 'IN' || c.zoneAppliesTo == 'BOTH';
  }

  PunchGate gate(Position? fix, {String? fixError}) {
    final c = config;
    if (c == null) return const PunchGate(false, 'Loading…');
    if (!c.enabled) return PunchGate(false, c.disabledReason);
    final punchType = c.clockedIn ? 'OUT' : 'IN';

    if (punchType == 'IN') {
      final earliest = parseWall(c.earliestClockIn);
      final now = serverNow;
      if (earliest != null && now != null && now.isBefore(earliest)) {
        return PunchGate(false, 'You can clock in from ${fmtWallTime(c.earliestClockIn)}.');
      }
    }
    if (fix == null) return PunchGate(false, fixError ?? 'Finding your location…');
    if (fix.accuracy > c.maxAccuracyM) {
      return PunchGate(false, 'Weak GPS (±${fix.accuracy.round()} m). Move to an open area.');
    }
    final fixed = fixedPlace(punchType);
    if (fixed != null) {
      final what = punchType == 'OUT' ? 'clock-out' : 'clock-in';
      if (!fixed.isActive) return PunchGate(false, 'Your $what location ${fixed.name} is switched off. Contact HR.');
      final z = fixedStatus(punchType, fix)!;
      if (!z.inside) {
        return PunchGate(false,
            'You are ${z.metresAway} m away from ${fixed.name}. You can only ${punchType == 'OUT' ? 'clock out' : 'clock in'} there.');
      }
    }
    if (zoneApplies(punchType)) {
      if (c.locations.isEmpty) return const PunchGate(false, 'No work location is assigned to you. Contact HR.');
      final z = zoneFor(fix)!;
      if (!z.inside) return PunchGate(false, 'You are ${z.metresAway} m away from ${z.location.name}.');
    }
    return const PunchGate(true);
  }

  // ── Punching ──────────────────────────────────────────────────────────────

  /// Send a punch with a fresh [fix]. Without internet it's queued.
  Future<PunchOutcome> punch(String punchType, Position fix) async {
    final user = _user!;
    final request = PunchRequest(
      clientUuid: newUuid(),
      punchType: punchType,
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracyM: fix.accuracy,
      capturedAt: isoWithOffset(DateTime.now()),
      isMock: fix.isMocked,
      user: user,
    );

    // Earlier punches go first, so they stay in order.
    if (queuedCount > 0) {
      await _enqueue(request);
      flush();
      return const PunchOutcome(PunchOutcomeKind.queued,
          'Your punch is saved and will be sent after the earlier one.');
    }

    try {
      final a = await _send(request);
      return a;
    } catch (err) {
      if (isNetworkError(err)) {
        await _enqueue(request);
        return const PunchOutcome(PunchOutcomeKind.queued,
            "No internet connection. Your punch is saved and will be sent automatically when you're back online.");
      }
      if (statusOf(err) == 403) refresh(); // mobile punch was switched off
      rethrow;
    } finally {
      refresh();
    }
  }

  Future<PunchOutcome> _send(PunchRequest r) async {
    final a = await mobileService.punch(r);
    return PunchOutcome(
      a.accepted ? PunchOutcomeKind.accepted : PunchOutcomeKind.blocked,
      a.message,
      flagged: a.flagged,
      locationName: a.locationName,
      punchTime: a.punchTime,
      punchType: a.punchType,
    );
  }

  // ── Offline queue ─────────────────────────────────────────────────────────

  /// Send queued punches, oldest first. Stops at the first network problem.
  Future<void> flush() async {
    if (_flushing || !started || queuedCount == 0) return;
    _flushing = true;
    var sentAny = false;
    try {
      while (true) {
        final next = _queue.where((q) => q.user == _user).firstOrNull;
        if (next == null) break;
        try {
          final outcome = await _send(next);
          _flushMessages.add(outcome.kind == PunchOutcomeKind.accepted
              ? 'Saved punch sent: ${outcome.message}'
              : 'Saved punch was not accepted: ${outcome.message}');
          _queue.remove(next);
          sentAny = true;
        } catch (err) {
          final status = statusOf(err);
          if (isNetworkError(err) || status == 429 || status == 401 || status == 403 || (status ?? 0) >= 500) {
            break; // try again later
          }
          // 400: the server will never take it.
          _flushMessages.add('A saved punch could not be sent and was removed.');
          _queue.remove(next);
        }
        await _saveQueue();
        notifyListeners();
      }
    } finally {
      _flushing = false;
      notifyListeners();
    }
    if (sentAny) refresh();
  }

  /// A message about a sent queued punch, for a one-off toast.
  String? takeFlushMessage() => _flushMessages.isEmpty ? null : _flushMessages.removeAt(0);

  Future<void> _enqueue(PunchRequest r) async {
    _queue.add(r);
    await _saveQueue();
    notifyListeners();
  }

  Future<void> _loadQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_queueKey) ?? const [];
      _queue = [for (final s in raw) PunchRequest.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map))];
    } catch (_) {
      _queue = [];
    }
  }

  Future<void> _saveQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_queueKey, [for (final q in _queue) jsonEncode(q.toJson())]);
    } catch (_) {}
  }
}