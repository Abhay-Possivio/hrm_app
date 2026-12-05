// Wraps every employee-portal page (see router.dart). For users whose
// company has mobile punch, it starts MobileController (config, offline
// queue, live tracking) and shows two small banners above the page:
//   • "1 punch waiting to send" while punches are queued offline
//   • "Location shared while clocked in" while live tracking runs
// It also shows a short message when a queued punch has been sent.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/mobile/mobile_controller.dart';
import 'package:hrm_app/mobile/tracking_service.dart';
import 'package:hrm_app/utils/toast.dart';

class MobilePortalFrame extends StatefulWidget {
  const MobilePortalFrame({super.key, required this.child});

  final Widget child;

  @override
  State<MobilePortalFrame> createState() => _MobilePortalFrameState();
}

class _MobilePortalFrameState extends State<MobilePortalFrame> {
  final _controller = MobileController.instance;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_showFlushMessages);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = context.read<AuthStore>().user;
    final username = '${user?['username'] ?? ''}';
    if (user != null && user['mobile_punch_module'] == true && username.isNotEmpty) {
      _controller.start(username);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_showFlushMessages);
    super.dispose();
  }

  void _showFlushMessages() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final message = _controller.takeFlushMessage();
      if (message != null) showToast(context, message);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, TrackingService.instance]),
      builder: (context, child) {
        final queued = _controller.started ? _controller.queuedCount : 0;
        final tracking = _controller.started && TrackingService.instance.active;
        if (queued == 0 && !tracking) return child!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (queued > 0)
              _Banner(
                icon: Icons.cloud_off_rounded,
                text: '$queued punch${queued == 1 ? '' : 'es'} waiting to send',
                bg: const Color(0xFFFFFBEB),
                fg: const Color(0xFF92400E),
                border: const Color(0xFFFDE68A),
                action: 'Retry',
                onAction: _controller.flush,
              ),
            if (tracking)
              _Banner(
                icon: Icons.my_location_rounded,
                text: 'Location shared while clocked in',
                bg: const Color(0xFFECFDF5),
                fg: const Color(0xFF047857),
                border: const Color(0xFFA7F3D0),
                action: 'Details',
                onAction: () => context.go('/portal/punch'),
              ),
            Expanded(child: child!),
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.bg,
    required this.fg,
    required this.border,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final Color bg;
  final Color fg;
  final Color border;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: border))),
        child: Row(
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg)),
            ),
            if (action != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                onPressed: onAction,
                child: Text(action!),
              ),
          ],
        ),
      ),
    );
  }
}