import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/auth/attendance_backdrop.dart';

/// Port of pages/PasswordResetMaintenance.tsx, shown for /forgot-password
/// while password reset by email is being set up. Same light backdrop as the
/// sign-in page, with links to the Privacy Policy and Terms of Service.
class PasswordResetMaintenancePage extends StatelessWidget {
  const PasswordResetMaintenancePage({super.key});

  static const _brandDeep = Color(0xFF4E2F68);

  @override
  Widget build(BuildContext context) {
    final footer = TextStyle(fontSize: 12, color: _brandDeep.withValues(alpha: 0.5));

    Widget link(String label, String route) => InkWell(
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Text(label, style: footer.copyWith(decoration: TextDecoration.underline)),
          ),
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFFF6F2FC)),
          const AttendanceBackdrop(),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            // ring-1 ring-[#4E2F68]/10
                            border: Border.all(color: _brandDeep.withValues(alpha: 0.1)),
                            // shadow-[0_24px_60px_-24px_rgba(78,47,104,0.45)]
                            boxShadow: [
                              BoxShadow(
                                color: _brandDeep.withValues(alpha: 0.45),
                                offset: const Offset(0, 24),
                                blurRadius: 60,
                                spreadRadius: -24,
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Image.asset('assets/logoname.png', height: 48, semanticLabel: 'BTrillions'),
                              const SizedBox(height: 18),
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFFDE68A)),
                                ),
                                child: const Icon(Icons.build_outlined, size: 20, color: Color(0xFFD97706)),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Under maintenance',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: Color(0xFF111827),
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Password reset is temporarily unavailable while we upgrade it. '
                                'Please contact your HR team or administrator to reset your password.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF6B7280)),
                              ),
                              const SizedBox(height: 20),
                              SizedBox(
                                width: double.infinity,
                                height: 40,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF4E2F68), Color(0xFF6A3FC2), Color(0xFF8B5CF6)],
                                    ),
                                  ),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => context.go('/login'),
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.arrow_back, size: 16, color: Colors.white),
                                          SizedBox(width: 8),
                                          Text(
                                            'Back to sign in',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('© ${DateTime.now().year} BTrillions · ', style: footer),
                            link('Privacy', '/privacy'),
                            Text(' · ', style: footer),
                            link('Terms', '/terms'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}