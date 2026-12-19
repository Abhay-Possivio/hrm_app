// Port of features/admin/employees/bulk/BulkActionsPage.tsx (/admin/employees/bulk):
// one place for every change made to many employees at once.
//
// Compact layout:
//   Header (one line): ← · icon · Bulk Actions · subtitle
//   Excel tip (one line)
//   Actions: one card of rows on phones; two-column tiles on wide screens

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';

class BulkActionsPage extends StatelessWidget {
  const BulkActionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AuthStore>(context, listen: false).user ?? const <String, dynamic>{};
    final mobileModule = user['mobile_punch_module'] == true;
    final actions = [
      ('/admin/employees/bulk-edit', Icons.edit_outlined, 'Bulk Edit',
          'Edit profile and login details together, one employee card at a time.'),
      ('/admin/employees/bulk/profile', Icons.manage_accounts_outlined, 'Bulk Profile',
          'Name, designation, branch, department, type, gender and dates — one row per employee.'),
      ('/admin/employees/bulk/login', Icons.key_outlined, 'Bulk Login Details',
          'Add or update the email and phone number employees sign in with.'),
      ('/admin/employees/bulk/shifts', Icons.event_repeat_outlined, 'Bulk Shift Assign',
          'Assign a shift template to many employees from a chosen date.'),
      if (user.canPayroll)
        ('/admin/employees/bulk/salary', Icons.payments_outlined, 'Bulk Salary',
            'Set or raise salaries for many employees from one date — one row per employee.'),
      if (mobileModule)
        ('/admin/mobile-setup', Icons.smartphone_rounded, 'Mobile Punch Setup',
            'Turn mobile punch on or off, assign work locations and live location.'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = pagePadding(constraints.maxWidth);
        final wide = constraints.maxWidth >= 768;
        final inner = (constraints.maxWidth - pad * 2).clamp(0.0, 1000.0);

        Widget tile((String, IconData, String, String) a, {required bool boxed}) {
          final (path, icon, title, desc) = a;
          final content = InkWell(
            borderRadius: BorderRadius.circular(boxed ? 12 : 0),
            onTap: () => context.go(path),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: PayColors.indigo50,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: PayColors.indigo100),
                    ),
                    child: Icon(icon, size: 17, color: PayColors.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                        Text(desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18, color: PayColors.gray300),
                ],
              ),
            ),
          );
          if (!boxed) return content;
          return Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: PayColors.gray100),
            ),
            child: content,
          );
        }

        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      wide: wide,
                      onBack: () => context.go('/admin/employees'),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: PayColors.indigo50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PayColors.indigo100),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.table_view_outlined, size: 15, color: PayColors.indigo600),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Each one can also be done in Excel: download the sheet with the current details, '
                              'edit it and upload it back.',
                              style: TextStyle(fontSize: 12, height: 1.35, color: PayColors.indigo900),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (wide)
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final a in actions) SizedBox(width: (inner - 10) / 2, child: tile(a, boxed: true)),
                        ],
                      )
                    else
                      PayCard(
                        padding: EdgeInsets.zero,
                        children: [DividedList(children: [for (final a in actions) tile(a, boxed: false)])],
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
  const _Header({required this.wide, required this.onBack});

  final bool wide;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Back to employees',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded, size: 20, color: PayColors.gray600),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 36),
        ),
        const SizedBox(width: 4),
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: PayColors.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PayColors.indigo100),
          ),
          child: const Icon(Icons.groups_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Bulk Actions',
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              const Text('Choose what to change for many employees at once.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: PayColors.gray500)),
            ],
          ),
        ),
      ],
    );
  }
}
