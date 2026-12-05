// Live location while clocked in (Mobile_App_API_Guide §4).
//
// Started and stopped by MobileController from config/'s live_tracking.active.
// On Android it runs as a location foreground service with a persistent
// "Sharing location while clocked in" notification, so it keeps working with
// the app in the background. On iOS it uses background location updates
// (blue location indicator).
//
// A point is recorded every interval_min minutes and uploaded right away;
// points that can't be sent (no internet) are kept, also across restarts,
// and sent later. The server answering tracking_active: false stops it.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hrm_app/mobile/geo.dart';
import 'package:hrm_app/mobile/mobile_controller.dart';
import 'package:hrm_app/services/mobile_service.dart';

const _pendingKey = 'mobile_points_pending_v1';
const _maxPending = 1000;
const _batchSize = 100;

class TrackingService extends ChangeNotifier {
  TrackingService._();

  static final instance = TrackingService._();

  StreamSubscription<Position>? _sub;
  Timer? _retryTimer;
  String? _user;
  int _intervalMin = 5;
  DateTime? _lastSample;
  List<Map<String, dynamic>> _pending = [];
  bool _uploading = false;
  bool _starting = false;

  /// Location is being shared now.
  bool get active => _sub != null;

  /// Points recorded but not yet sent.
  int get pendingCount => _pending.length;

  /// Start (or keep) tracking for [user] every [intervalMin] minutes.
  Future<void> start(String user, int intervalMin) async {
    if (_starting) return;
    if (_sub != null && _user == user && _intervalMin == intervalMin) return;
    _starting = true;
    try {
      await _stopStream();
      if (_user != user) await _loadPending(user);
      _user = user;
      _intervalMin = math.max(1, math.min(60, intervalMin));

      if (await locationAccess() != LocationAccess.ok) return; // the punch screen asks for permission
      if (isAndroid) {
        // Android 13+: needed for the persistent notification to be visible.
        try {
          await Permission.notification.request();
        } catch (_) {}
      }

      _lastSample = null;
      _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        _onPosition,
        onError: (_) {}, // e.g. location turned off; the next config refresh decides
      );
      _retryTimer = Timer.periodic(const Duration(minutes: 1), (_) => _upload());
      notifyListeners();
      _upload(); // anything left from before
    } finally {
      _starting = false;
    }
  }

  /// Stop sharing. With [dropPending], unsent points are discarded (the server
  /// won't take them any more, e.g. after clock-out).
  Future<void> stop({bool dropPending = false}) async {
    final wasActive = active;
    await _stopStream();
    if (dropPending && _pending.isNotEmpty) {
      _pending = [];
      await _savePending();
    }
    if (wasActive) notifyListeners();
  }

  /// Signed out: stop and forget this user's state.
  Future<void> signOut() async {
    await stop();
    _user = null;
    _pending = [];
    notifyListeners();
  }

  Future<void> _stopStream() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    await _sub?.cancel();
    _sub = null;
  }

  LocationSettings _settings() {
    final interval = Duration(minutes: _intervalMin);
    if (isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: interval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Sharing location while clocked in',
          notificationText: 'Your location is shared with your team lead and HR until you clock out.',
          notificationChannelName: 'Live location',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        activityType: ActivityType.other,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high);
  }

  Future<void> _onPosition(Position p) async {
    final now = DateTime.now();
    // One point per interval (a little early is fine: the platform's timer drifts).
    final gap = Duration(seconds: _intervalMin * 60 - 20);
    if (_lastSample != null && now.difference(_lastSample!) < gap) return;
    _lastSample = now;

    _pending.add({
      'recorded_at': isoWithOffset(now),
      'latitude': p.latitude,
      'longitude': p.longitude,
      'accuracy_m': p.accuracy.round(),
      'is_mock': p.isMocked,
    });
    if (_pending.length > _maxPending) _pending = _pending.sublist(_pending.length - _maxPending);
    await _savePending();
    notifyListeners();
    _upload();
  }

  Future<void> _upload() async {
    if (_uploading || _pending.isEmpty || _user == null) return;
    _uploading = true;
    try {
      while (_pending.isNotEmpty) {
        final batch = _pending.take(_batchSize).toList();
        final answer = await mobileService.sendPoints(batch);
        _pending.removeRange(0, batch.length);
        await _savePending();
        if (!answer.trackingActive) {
          // Clocked out, window ended, or HR turned it off.
          await stop(dropPending: true);
          MobileController.instance.refresh();
          return;
        }
        final next = answer.intervalMin;
        if (next != null && next != _intervalMin && _user != null) {
          _uploading = false;
          await start(_user!, next);
          return;
        }
      }
    } catch (err) {
      final status = statusOf(err);
      if (status == 400) {
        // Malformed batch: drop it rather than retrying forever.
        _pending.removeRange(0, math.min(_pending.length, _batchSize));
        await _savePending();
      } else if (status == 401 || status == 403) {
        await stop(dropPending: true);
      }
      // Network errors and 429: keep the points; the retry timer sends them.
    } finally {
      _uploading = false;
      notifyListeners();
    }
  }

  // ── Persistence (per user) ────────────────────────────────────────────────

  Future<void> _loadPending(String user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingKey);
      if (raw == null) {
        _pending = [];
        return;
      }
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _pending = j['user'] == user
          ? [for (final p in (j['points'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)]
          : [];
    } catch (_) {
      _pending = [];
    }
  }

  Future<void> _savePending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_pending.isEmpty) {
        await prefs.remove(_pendingKey);
      } else {
        await prefs.setString(_pendingKey, jsonEncode({'user': _user, 'points': _pending}));
      }
    } catch (_) {}
  }
}