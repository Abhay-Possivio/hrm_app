// Port of features/account/MyAccountPage.tsx: staff (company admin / HR / viewer) account page —
// who am I, and change my password. Password reset by email is off, so this is the way to change it.
//
// Compact layout:
//   Header (one line): icon · My Account · subtitle
//   One card: avatar · username · email · company | [Temporary password] badge
//             ── Change password form

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_service.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/auth/change_password.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';

class MyAccountPage extends StatefulWidget {
  const MyAccountPage({super.key});

  @override
  State<MyAccountPage> createState() => _MyAccountPageState();
}

class _MyAccountPageState extends State<MyAccountPage> {
  bool _temporary = false;

  @override
  void initState() {
    super.initState();
    authService.me().then((d) {
      if (mounted) setState(() => _temporary = d['must_change_password'] == true);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthStore>().user ?? const <String, dynamic>{};
    final email = '${user['email'] ?? ''}';
    final company = '${user['company_name'] ?? ''}';
    final name = user.username;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        return ListView(
          padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(wide: wide),
                    const SizedBox(height: 12),
                    PayCard(
                      padding: EdgeInsets.zero,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: PayColors.indigo50,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: PayColors.indigo100),
                                ),
                                child: Text(
                                  name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 15, fontWeight: FontWeight.w800, color: PayColors.indigo600),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                                    if (email.isNotEmpty || company.isNotEmpty)
                                      Text(
                                        [email, company].where((s) => s.isNotEmpty).join(' · '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
                                      ),
                                  ],
                                ),
                              ),
                              if (_temporary)
                                const PayBadge('Temporary password', PayColors.amber50, PayColors.amber700),
                            ],
                          ),
                        ),
                        const Divider(height: 1, thickness: 1, color: PayColors.gray100),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.key_outlined, size: 16, color: PayColors.indigo600),
                                  SizedBox(width: 6),
                                  Text('Change password',
                                      style: TextStyle(
                                          fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ChangePasswordForm(
                                temporary: _temporary,
                                onChanged: () => setState(() => _temporary = false),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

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
            color: PayColors.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PayColors.indigo100),
          ),
          child: const Icon(Icons.manage_accounts_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('My Account',
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              const Text('Your sign-in details and password.',
                  style: TextStyle(fontSize: 11.5, color: PayColors.gray500)),
            ],
          ),
        ),
      ],
    );
  }
}
