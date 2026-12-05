// The phone's identity for the mobile punch API (Mobile_App_API_Guide §1).
//
// X-Device-Id must stay the same for this phone, even after a reinstall:
//   • Android: Settings.Secure.ANDROID_ID (stable per signing key, survives reinstall)
//   • iOS: a UUID created once and kept in the Keychain (survives reinstall)
// The headers are worked out once and cached.

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:hrm_app/mobile/geo.dart';

final _validId = RegExp(r'^[A-Za-z0-9._:-]{8,100}$');
const _storageKey = 'mobile_install_id';

class DeviceIdentity {
  DeviceIdentity._();

  static Map<String, String>? _headers;

  /// X-Device-Id, X-Device-Platform, X-Device-Model and X-App-Version.
  static Future<Map<String, String>> headers() async {
    final cached = _headers;
    if (cached != null) return cached;

    final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    var model = '';
    var version = '';
    try {
      final info = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final a = await info.androidInfo;
        model = '${a.manufacturer} ${a.model}'.trim();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final i = await info.iosInfo;
        model = i.utsname.machine;
      }
    } catch (_) {}
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}

    final h = {
      'X-Device-Id': await _deviceId(),
      'X-Device-Platform': platform,
      'X-Device-Model': model.length > 100 ? model.substring(0, 100) : model,
      'X-App-Version': version,
    };
    _headers = h;
    return h;
  }

  static Future<String> _deviceId() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final id = await const AndroidId().getId();
        if (id != null && _validId.hasMatch(id)) return id;
      } catch (_) {}
    }
    // iOS (and Android fallback): a UUID kept in secure storage (the Keychain on iOS).
    const storage = FlutterSecureStorage();
    final saved = await storage.read(key: _storageKey);
    if (saved != null && _validId.hasMatch(saved)) return saved;
    final id = newUuid();
    await storage.write(key: _storageKey, value: id);
    return id;
  }
}