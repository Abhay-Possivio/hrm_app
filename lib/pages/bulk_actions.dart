// Port of features/admin/employees/bulk/BulkActionsPage.tsx (/admin/employees/bulk):
// one place for every change made to many employees at once.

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
        final inner = constraints.maxWidth - pad * 2;
        final wide = constraints.maxWidth >= 768;
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            PayPageHeader(
              icon: Icons.groups_outlined,
              title: 'Bulk Actions',
              subtitle: 'Choose what to change for many employees at once. Each one can also be done in Excel: '
                  'download the sheet with the current details, edit it and upload it back.',
              onBack: () => context.go('/admin/employees'),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final (path, icon, title, desc) in actions)
                  SizedBox(
                    width: wide ? (inner - 16) / 2 : inner,
                    child: Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: PayColors.gray100),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => context.go(path),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: PayColors.indigo50, borderRadius: BorderRadius.circular(12)),
                                child: Icon(icon, size: 22, color: PayColors.indigo600),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(title,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                                    const SizedBox(height: 2),
                                    Text(desc, style: const TextStyle(fontSize: 13, color: PayColors.gray500)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right, color: PayColors.gray300),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
