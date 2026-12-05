// Location helpers for mobile punch: permission state, a fresh GPS fix,
// distance to work locations, and the time formats the API wants.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationAccess { ok, serviceOff, denied, deniedForever }

/// Current location permission. With [request], asks the user when allowed.
Future<LocationAccess> locationAccess({bool request = false}) async {
  if (!await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceOff;
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied && request) p = await Geolocator.requestPermission();
  return switch (p) {
    LocationPermission.always || LocationPermission.whileInUse => LocationAccess.ok,
    LocationPermission.deniedForever => LocationAccess.deniedForever,
    _ => LocationAccess.denied,
  };
}

/// A fresh high-accuracy fix (never a cached one), as the punch requires.
Future<Position> freshFix({Duration timeLimit = const Duration(seconds: 20)}) {
  return Geolocator.getCurrentPosition(
    locationSettings: LocationSettings(accuracy: LocationAccuracy.best, timeLimit: timeLimit),
  );
}

/// Great-circle distance in metres.
double distanceM(double lat1, double lng1, double lat2, double lng2) =>
    Geolocator.distanceBetween(lat1, lng1, lat2, lng2);

/// The server's zone rule: inside when distance <= radius + min(accuracy, 25).
bool insideZone(double distance, int radius, double accuracy) => distance <= radius + math.min(accuracy, 25);

/// ISO 8601 with the phone's UTC offset, e.g. 2026-10-28T09:02:11+04:00.
String isoWithOffset(DateTime t) {
  String two(int n) => n.abs().toString().padLeft(2, '0');
  final o = t.timeZoneOffset;
  final sign = o.isNegative ? '-' : '+';
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}'
      'T${two(t.hour)}:${two(t.minute)}:${two(t.second)}'
      '$sign${two(o.inHours)}:${two(o.inMinutes.remainder(60))}';
}

/// Server times are company wall-clock ("2026-10-28T09:02:00+00:00" = 09:02 at the
/// company). Read the digits only, so they can be compared with each other.
DateTime? parseWall(String? iso) {
  if (iso == null || iso.length < 19) return null;
  return DateTime.tryParse(iso.substring(0, 19));
}

/// A random v4 UUID.
String newUuid() {
  final r = math.Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) => b.sublist(from, to).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;
bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;