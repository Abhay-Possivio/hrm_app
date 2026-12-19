// Port of features/admin/payroll/SalaryRevisionsPage.tsx (/admin/payroll/revisions):
// every salary change, the ones waiting for approval first, and the Excel import.
//
// Compact layout:
//   Header (one line): icon · Salary changes · subtitle · Import from Excel
//   Payroll nav
//   Card: status tabs (Waiting · Applied · Rejected · All) + settings note
//         one block per change: employee · status | from / payout | old → new per component | who · source · date
//         Approve / Reject inline for pending changes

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

const _filters = [
  ('PENDING', 'Waiting for approval'),
  ('APPLIED', 'Applied'),
  ('REJECTED', 'Rejected'),
  ('', 'All'),
];

const _tabular = [FontFeature.tabularFigures()];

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
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              _Header(
                icon: Icons.trending_up,
                title: 'Salary changes',
                subtitle: 'Raises and other salary changes. Backdated changes are paid as arrears in the payout month.',
                wide: wide,
                action: payButton(wide ? 'Import from Excel' : 'Import', icon: Icons.upload_outlined, onPressed: _import),
              ),
              const SizedBox(height: 10),
              const PayrollNav(current: '/admin/payroll/revisions'),
              const SizedBox(height: 12),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  // Status tabs
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      children: [
                        for (final (v, label) in _filters) ...[
                          _Tab(
                            label: label,
                            count: v == _status && !_loading ? _rows.length : null,
                            selected: v == _status,
                            onTap: () {
                              if (v == _status) return;
                              setState(() => _status = v);
                              _load();
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Changes wait here only when "Salary changes need approval" is on in ',
                          style: TextStyle(fontSize: 11.5, color: PayColors.gray500),
                        ),
                        InkWell(
                          onTap: () => context.go('/admin/payroll/settings'),
                          child: const Text('Settings',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: PayColors.indigo600,
                                  decoration: TextDecoration.underline)),
                        ),
                        const Text('.', style: TextStyle(fontSize: 11.5, color: PayColors.gray500)),
                      ],
                    ),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    const Divider(height: 1, thickness: 1, color: PayColors.gray100),
                  DividedList(
                    empty: _loading ? 'Loading...' : 'Nothing here.',
                    children: [for (final r in _rows) _row(r, wide)],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(SalaryRevision r, bool wide) {
    final pending = r.status == 'PENDING';
    final meta = [
      if (r.createdBy.isNotEmpty) r.createdBy,
      _source[r.source] ?? r.source,
      if (r.createdAt.isNotEmpty) fmtDay(r.createdAt),
    ].join(' · ');
    String? decision;
    if (r.decidedBy.isNotEmpty && r.status != 'PENDING') {
      decision = 'by ${r.decidedBy}${r.decisionNote.isNotEmpty ? ' · ${r.decisionNote}' : ''}';
    } else if (r.decisionNote.isNotEmpty) {
      decision = r.decisionNote;
    }

    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        payButton('Reject', outlined: true, onPressed: () => _act(r, 'reject')),
        const SizedBox(width: 6),
        payButton('Approve', color: PayColors.emerald600, onPressed: () => _act(r, 'approve')),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.go('/admin/employees/${r.employeeId}?tab=salary'),
                  child: Text.rich(
                    TextSpan(
                      text: r.employeeName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
                      children: [
                        TextSpan(
                            text: '  #${r.employeeCode}',
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w400, fontFamily: 'monospace', color: PayColors.gray500)),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              statusBadge(r.status, label: _statusLabel[r.status]),
            ],
          ),
          const SizedBox(height: 3),
          Text.rich(
            TextSpan(
              text: 'From ${fmtDay(r.effectiveFrom)}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: PayColors.gray700),
              children: [
                if (r.payoutYear != null && r.payoutMonth != null)
                  TextSpan(
                    text: ' · paid from ${monthLabel(r.payoutYear!, r.payoutMonth!)}',
                    style: const TextStyle(fontWeight: FontWeight.w400, color: PayColors.gray500),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final l in r.lines)
                Builder(builder: (context) {
                  final old = r.current?['${l.componentId}'];
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: PayColors.gray50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: PayColors.gray100),
                    ),
                    child: Text.rich(
                      TextSpan(
                        text: '${l.name}: ',
                        style: const TextStyle(fontSize: 12, color: PayColors.gray800, fontFeatures: _tabular),
                        children: [
                          if (old != null && old != l.amount)
                            TextSpan(
                              text: '${fmtMoney(old)} ',
                              style: const TextStyle(color: PayColors.gray400, decoration: TextDecoration.lineThrough),
                            ),
                          TextSpan(text: fmtMoney(l.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
          if (r.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('"${r.note}"', style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(meta, style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
                    if (decision != null)
                      Text(decision, style: const TextStyle(fontSize: 11, color: PayColors.gray500)),
                  ],
                ),
              ),
              if (pending && wide) buttons,
            ],
          ),
          if (pending && !wide) ...[
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: buttons),
          ],
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? PayColors.indigo100 : PayColors.gray200),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? PayColors.indigo50 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: Text(
                count == null ? label : '$label  $count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? PayColors.indigo600 : PayColors.gray600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.wide,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool wide;
  final Widget? action;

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
          child: Icon(icon, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title,
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              Text(subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500)),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 10), action!],
      ],
    );
  }
}
