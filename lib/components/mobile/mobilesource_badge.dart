// Port of components/mobile/MobileSourceBadge.tsx: "Mobile · Head Office"
// tag for punches made from the app (amber with a warning icon while flagged
// for HR). Tapping it shows where the punch was made, with its GPS accuracy.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/mobile/location_map.dart';
import 'package:hrm_app/services/mobileadmin_service.dart';

class MobileSourceBadge extends StatelessWidget {
  const MobileSourceBadge({super.key, required this.mobile, this.title});

  final MobileLogInfo? mobile;

  /// Title of the map dialog, e.g. "Clock-in at 09:02 AM".
  final String? title;

  @override
  Widget build(BuildContext context) {
    final m = mobile;
    final flagged = m?.flagged ?? false;
    final (bg, fg, border) = flagged
        ? (const Color(0xFFFFFBEB), const Color(0xFFB45309), const Color(0xFFFDE68A))
        : (const Color(0xFFF0F9FF), const Color(0xFF0369A1), const Color(0xFFBAE6FD));
    final name = (m?.locationName ?? '').isNotEmpty ? ' · ${m!.locationName}' : '';
    final hasPoint = m?.hasPoint ?? false;

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6), border: Border.all(color: border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.smartphone_rounded, size: 12, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text('Mobile$name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
          ),
          if (flagged) ...[
            const SizedBox(width: 4),
            Icon(Icons.warning_amber_rounded, size: 12, color: fg),
          ],
        ],
      ),
    );

    if (!hasPoint) return chip;
    return Tooltip(
      message: 'Show on map',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _showMap(context, m!),
        child: chip,
      ),
    );
  }

  void _showMap(BuildContext context, MobileLogInfo m) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title ?? 'Punch location',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF111827))),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LocationMap(
                    height: 300,
                    pins: [MapPin(lat: m.latitude!, lng: m.longitude!, label: m.locationName.isEmpty ? 'Punch' : m.locationName)],
                    zones: [
                      if (m.accuracyM != null && m.accuracyM! > 0)
                        MapZone(lat: m.latitude!, lng: m.longitude!, radius: m.accuracyM!.toDouble(), color: const Color(0xFF0EA5E9)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${m.locationName.isEmpty ? 'No work location' : m.locationName}'
                  '${m.accuracyM != null ? ' · GPS accuracy ±${m.accuracyM} m' : ''}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}