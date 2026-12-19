// Port of features/admin/overtime/OvertimeRequestsPage.tsx:
//   /admin/overtime/requests (scope "all"): HR's final decision, which makes
//     the overtime payable; HR may approve fewer minutes than claimed.
//   /team/overtime (scope "team"): the team lead's recommendation, which sends
//     the claim on to HR.
//
// Compact layout:
//   Header (one line): icon · title · subtitle (+ link to Overtime Approval for HR)
//   Card: status tabs | search (one row on tablets) · rows (wide: employee | day, minutes, work, site | status + Approve / Decline)

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/attendance/correction_req.dart' show correctionStatusStyle;
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/components/ui/pagination_bar.dart';
import 'package:hrm_app/services/overtime_request_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _pageSize = 20;
const _tabs = [('OPEN', 'Open'), ('APPROVED', 'Approved'), ('DECLINED', 'Declined'), ('ALL', 'All')];

String _dayLabel(String iso) {
  final d = parseDateOnly(iso);
  return d == null ? iso : '${formatEEE(d)}, ${formatDDMMMYYYY(d)}';
}

/// The status badge of a request.
Widget overtimeStatusBadge(OvertimeRequest r) {
  final s = correctionStatusStyle(r.status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: s.border)),
    child: Text(r.label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: s.fg)),
  );
}

/// Work done, site and the comments of a request.
class OvertimeRequestDetails extends StatelessWidget {
  const OvertimeRequestDetails({super.key, required this.req});

  final OvertimeRequest req;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(req.workDone, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.35, color: PayColors.gray700)),
        Text('@ ${req.site}', style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
        if (req.tlComment.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('Team lead: ${req.tlComment}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF0369A1))),
          ),
        if (req.hrComment.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('HR: ${req.hrComment}', style: const TextStyle(fontSize: 11.5, color: PayColors.gray700)),
          ),
      ],
    );
  }
}

class OvertimeRequestsPage extends StatefulWidget {
  const OvertimeRequestsPage({super.key, required this.scope});

  /// all (HR / admin) or team (team lead).
  final String scope;

  @override
  State<OvertimeRequestsPage> createState() => _OvertimeRequestsPageState();
}

class _OvertimeRequestsPageState extends State<OvertimeRequestsPage> {
  String _tab = 'OPEN';
  String _query = '';
  int _page = 1;
  OvertimeRequestList? _data;
  bool _loading = true;
  int _loadId = 0;
  Timer? _debounce;

  bool get _hr => widget.scope == 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    try {
      final d = await overtimeRequestService.list(
          scope: widget.scope, status: _tab, q: _query, page: _page, pageSize: _pageSize);
      if (mounted && id == _loadId) setState(() => _data = d);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load requests'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _page = 1;
    });
    _load();
  }

  bool _canAct(OvertimeRequest r) => _hr ? r.canApproveHr : r.canApproveTl;

  Future<void> _act(OvertimeRequest r, String action) async {
    final done = await showPaySheet<bool>(
      context,
      title: action == 'approve' ? 'Approve overtime' : 'Decline overtime',
      builder: (context) => _ActBody(req: r, action: action, hr: _hr),
    );
    if (done == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _data?.results ?? const <OvertimeRequest>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final wide = constraints.maxWidth >= 900;
          final search = SizedBox(
            width: phone ? double.infinity : 280,
            child: TextField(
              onChanged: (text) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () {
                  if (text.trim() != _query) _filter(() => _query = text.trim());
                });
              },
              style: const TextStyle(fontSize: 13, color: PayColors.gray900),
              decoration: fieldDecoration(
                hint: 'Search employee name or code...',
                prefixIcon: const Icon(Icons.search, size: 17, color: PayColors.gray400),
              ).copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
            ),
          );
          final tabs = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (id, label) in _tabs) ...[
                  _Tab(
                    label: id == 'OPEN' && _data != null ? '$label ${_data!.openCount}' : label,
                    selected: _tab == id,
                    onTap: () {
                      if (_tab != id) _filter(() => _tab = id);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          );

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: PayColors.indigo50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PayColors.indigo100),
                    ),
                    child: const Icon(Icons.assignment_turned_in_outlined, size: 18, color: PayColors.indigo600),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(_hr ? 'Overtime Requests' : 'Team Overtime Requests',
                              style: TextStyle(
                                  fontSize: phone ? 17 : 19,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: PayColors.gray900)),
                        ),
                        Text(
                          _hr
                              ? 'Overtime claimed by employees. Your approval makes it payable.'
                              : 'Overtime claimed by your team. Your approval sends it to HR for the final decision.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, height: 1.35, color: PayColors.gray500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_hr)
                Padding(
                  padding: const EdgeInsets.only(left: 46, top: 2),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: () => context.go('/admin/overtime'),
                      child: const Text('You can still approve any day directly on Overtime Approval',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: PayColors.indigo600,
                              decoration: TextDecoration.underline)),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              PayCard(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: phone
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [SizedBox(height: 30, child: tabs), const SizedBox(height: 8), search],
                          )
                        : Row(
                            children: [
                              Expanded(child: SizedBox(height: 30, child: tabs)),
                              const SizedBox(width: 8),
                              search,
                            ],
                          ),
                  ),
                  if (_loading)
                    const LinearProgressIndicator(
                        minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50)
                  else
                    const Divider(height: 1, thickness: 1, color: PayColors.gray100),
                  DividedList(
                    empty: _loading ? 'Loading...' : 'No requests here.',
                    children: [for (final r in rows) _row(r, wide)],
                  ),
                ],
              ),
              if ((_data?.count ?? 0) > _pageSize)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PaginationBar(
                    page: _page,
                    total: _data!.count,
                    pageSize: _pageSize,
                    onPage: (p) {
                      setState(() => _page = p);
                      _load();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(OvertimeRequest r, bool wide) {
    final partial = r.status == 'APPROVED' && r.approvedMinutes != null && r.approvedMinutes != r.minutes;
    final by = [
      if (r.tlStatus == 'APPROVED' && r.tlProcessedBy != null) 'TL: ${r.tlProcessedBy}',
      if (r.processedBy != null) 'By ${r.processedBy}',
    ].join(' · ');
    final actions = _canAct(r)
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              payButton('Decline',
                  icon: Icons.close, outlined: true, foreground: PayColors.red600, onPressed: () => _act(r, 'decline')),
              const SizedBox(width: 6),
              payButton('Approve', icon: Icons.check, color: PayColors.emerald600, onPressed: () => _act(r, 'approve')),
            ],
          )
        : null;

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r.employeeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
        Text('${r.employeeCode} · ${r.branchName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: PayColors.gray500)),
      ],
    );
    final when = Text.rich(
      TextSpan(
        text: _dayLabel(r.date),
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PayColors.gray900),
        children: [
          TextSpan(text: ' · ${fmtMinutes(r.minutes)} overtime', style: const TextStyle(fontWeight: FontWeight.w400)),
          if (partial)
            TextSpan(
              text: ' · approved ${fmtMinutes(r.approvedMinutes)}',
              style: const TextStyle(fontWeight: FontWeight.w600, color: PayColors.emerald700),
            ),
        ],
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OvertimeRequestDetails(req: r),
        if (by.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(by, style: const TextStyle(fontSize: 11, color: PayColors.gray400)),
          ),
      ],
    );

    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 200, child: who),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [when, const SizedBox(height: 2), details],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                overtimeStatusBadge(r),
                if (actions != null) ...[const SizedBox(height: 8), actions],
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: who),
              const SizedBox(width: 8),
              overtimeStatusBadge(r),
            ],
          ),
          const SizedBox(height: 4),
          when,
          const SizedBox(height: 2),
          details,
          if (actions != null) ...[
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? PayColors.gray900 : PayColors.gray200),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? PayColors.gray900 : Colors.white,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : PayColors.gray600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActBody extends StatefulWidget {
  const _ActBody({required this.req, required this.action, required this.hr});

  final OvertimeRequest req;
  final String action;
  final bool hr;

  @override
  State<_ActBody> createState() => _ActBodyState();
}

class _ActBodyState extends State<_ActBody> {
  late final _minutes = TextEditingController(text: '${widget.req.minutes}');
  final _comment = TextEditingController();
  bool _saving = false;

  bool get _approve => widget.action == 'approve';

  int get _paidMinutes => (int.tryParse(_minutes.text.trim()) ?? 0).clamp(0, widget.req.minutes);

  @override
  void dispose() {
    _minutes.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final r = widget.req;
    final partial = widget.hr && _approve && _paidMinutes != r.minutes;
    setState(() => _saving = true);
    try {
      await overtimeRequestService.act(r.id, widget.action,
          comment: _comment.text.trim(), minutes: partial ? _paidMinutes : null);
      if (!mounted) return;
      showToast(
        context,
        _approve ? (widget.hr ? 'Approved — the overtime will be paid' : 'Approved — sent to HR') : 'Request declined',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Action failed'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.req;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: PayColors.gray50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PayColors.gray100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.employeeName,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    Text('${_dayLabel(r.date)} · ${fmtMinutes(r.minutes)} overtime',
                        style: const TextStyle(fontSize: 13, color: PayColors.gray600)),
                    const SizedBox(height: 4),
                    Text(r.workDone, style: const TextStyle(fontSize: 13, color: PayColors.gray600)),
                    Text('@ ${r.site}', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
                  ],
                ),
              ),
              if (_approve && widget.hr) ...[
                const SizedBox(height: 12),
                LabeledTextField(
                  label: 'Minutes to pay (up to ${r.minutes})',
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  help: '= ${fmtMinutes(_paidMinutes)}',
                ),
              ],
              const SizedBox(height: 12),
              FieldLabel(
                label: 'Comment (optional)',
                child: TextField(
                  controller: _comment,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 1000,
                  style: const TextStyle(fontSize: 14),
                  decoration: fieldDecoration().copyWith(counterText: ''),
                ),
              ),
            ],
          ),
        ),
        SheetActions(
          label: _approve ? 'Approve' : 'Decline',
          color: _approve ? PayColors.emerald600 : PayColors.red600,
          busy: _saving,
          onPressed: _save,
        ),
      ],
    );
  }
}
