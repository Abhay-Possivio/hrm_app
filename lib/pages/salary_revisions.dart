// Port of features/admin/payroll/SalaryRevisionsPage.tsx (/admin/payroll/revisions):
// every salary change, the ones waiting for approval first, and the Excel import.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _statusLabel = {
  'PENDING': 'Waiting for approval',
  'APPLIED': 'Applied',
  'REJECTED': 'Rejected',
};

const _source = {'MANUAL': 'Salary tab', 'BULK': 'Bulk salary', 'IMPORT': 'Excel import'};

class SalaryRevisionsPage extends StatefulWidget {
  const SalaryRevisionsPage({super.key});

  @override
  State<SalaryRevisionsPage> createState() => _SalaryRevisionsPageState();
}

class _SalaryRevisionsPageState extends State<SalaryRevisionsPage> {
  List<SalaryRevision> _rows = const [];
  String _status = 'PENDING';
  bool _loading = true;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final rows = await payrollService.listRevisions(_status);
      if (mounted && id == _loadId) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  Future<void> _act(SalaryRevision r, String action) async {
    var note = '';
    if (action == 'reject') {
      final v = await promptText(context, 'Reason for rejecting', confirm: 'Reject');
      if (v == null) return;
      note = v;
    }
    try {
      await payrollService.revisionAction(r.id, action, note);
      if (!mounted) return;
      showToast(context, action == 'approve' ? 'Salary change applied' : 'Rejected');
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    }
  }

  Future<void> _import() async {
    await showImportSheet(
      context,
      title: 'Import salary changes',
      help: const [
        'The template lists your employees with their current salary. Fill Effective from (YYYY-MM-DD) and the new amounts '
            'for the people who change; leave the others empty.',
        'Payout month (YYYY-MM) is optional: the change is paid from that month, with arrears since the effective date.',
      ],
      onTemplate: payrollService.downloadRevisionTemplate,
      onUpload: (path, name) async {
        final (created, pending) = await payrollService.importRevisions(path, name);
        return pending ? '$created changes waiting for approval' : '$created salaries updated';
      },
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
          children: [
            PayPageHeader(
              icon: Icons.trending_up,
              title: 'Salary changes',
              subtitle: 'Raises and other salary changes. Backdated changes are paid as arrears in the payout month.',
              action: payButton('Import from Excel', icon: Icons.upload_outlined, onPressed: _import),
            ),
            const SizedBox(height: 16),
            const PayrollNav(current: '/admin/payroll/revisions'),
            const SizedBox(height: 16),
            PayCard(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledSelect<String>(
                        label: 'Show',
                        value: _status,
                        options: const [
                          ('PENDING', 'Waiting for approval'),
                          ('APPLIED', 'Applied'),
                          ('REJECTED', 'Rejected'),
                          ('', 'All'),
                        ],
                        onChanged: (v) {
                          setState(() => _status = v ?? '');
                          _load();
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Changes wait here only when "Salary changes need approval" is on in ',
                            style: TextStyle(fontSize: 12, color: PayColors.gray500),
                          ),
                          InkWell(
                            onTap: () => context.go('/admin/payroll/settings'),
                            child: const Text('Settings',
                                style: TextStyle(
                                    fontSize: 12, color: PayColors.indigo600, decoration: TextDecoration.underline)),
                          ),
                          const Text('.', style: TextStyle(fontSize: 12, color: PayColors.gray500)),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: PayColors.gray100),
                if (_loading && _rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
                DividedList(
                  empty: _loading ? 'Loading...' : 'Nothing here.',
                  children: [for (final r in _rows) _row(r)],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(SalaryRevision r) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.go('/admin/employees/${r.employeeId}?tab=salary'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.employeeName,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                      Text('#${r.employeeCode}',
                          style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
                    ],
                  ),
                ),
              ),
              statusBadge(r.status, label: _statusLabel[r.status]),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              text: 'From ${fmtDay(r.effectiveFrom)}',
              style: const TextStyle(fontSize: 13, color: PayColors.gray700),
              children: [
                if (r.payoutYear != null && r.payoutMonth != null)
                  TextSpan(
                    text: ' · paid from ${monthLabel(r.payoutYear!, r.payoutMonth!)}',
                    style: const TextStyle(color: PayColors.gray500),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (final l in r.lines)
            Builder(builder: (context) {
              final old = r.current?['${l.componentId}'];
              return Text.rich(
                TextSpan(
                  text: '${l.name}: ',
                  style: const TextStyle(fontSize: 13, color: PayColors.gray800),
                  children: [
                    if (old != null && old != l.amount)
                      TextSpan(
                        text: '${fmtMoney(old)} ',
                        style: const TextStyle(color: PayColors.gray400, decoration: TextDecoration.lineThrough),
                      ),
                    TextSpan(text: fmtMoney(l.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              );
            }),
          if (r.note.isNotEmpty)
            Text('"${r.note}"', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
          const SizedBox(height: 4),
          Text(
            [
              if (r.createdBy.isNotEmpty) r.createdBy,
              _source[r.source] ?? r.source,
              if (r.createdAt.isNotEmpty) fmtDay(r.createdAt),
            ].join(' · '),
            style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
          ),
          if (r.decidedBy.isNotEmpty && r.status != 'PENDING')
            Text('by ${r.decidedBy}${r.decisionNote.isNotEmpty ? ' · ${r.decisionNote}' : ''}',
                style: const TextStyle(fontSize: 11.5, color: PayColors.gray500))
          else if (r.decisionNote.isNotEmpty)
            Text(r.decisionNote, style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
          if (r.status == 'PENDING') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                payButton('Approve', color: PayColors.emerald600, onPressed: () => _act(r, 'approve')),
                const SizedBox(width: 8),
                payButton('Reject', outlined: true, onPressed: () => _act(r, 'reject')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
