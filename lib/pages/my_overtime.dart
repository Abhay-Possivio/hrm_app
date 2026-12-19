// Port of features/employee/overtime/MyOvertimePage.tsx (/portal/overtime):
// claim recorded overtime with the work done and the site, and follow the
// requests. Overtime that needs approval is paid only after it is approved.
//
// Compact layout:
//   Header (one line): icon · My Overtime · who approves
//   [Auto-approved note]
//   Overtime to claim: one row per day (day · recorded | Claim)
//   My requests: one block per request (day · minutes | status, details, Cancel)

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/pages/overtime_requests.dart' show OvertimeRequestDetails, overtimeStatusBadge;
import 'package:hrm_app/services/overtime_request_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
import 'package:hrm_app/utils/toast.dart';

const _divider = Divider(height: 1, thickness: 1, color: PayColors.gray100);

String _dayLabel(String iso) {
  final d = parseDateOnly(iso);
  return d == null ? iso : '${formatEEE(d)}, ${formatDDMMMYYYY(d)}';
}

class MyOvertimePage extends StatefulWidget {
  const MyOvertimePage({super.key});

  @override
  State<MyOvertimePage> createState() => _MyOvertimePageState();
}

class _MyOvertimePageState extends State<MyOvertimePage> {
  ClaimableOvertime? _data;
  List<OvertimeRequest> _requests = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        overtimeRequestService.claimable(),
        overtimeRequestService.list(scope: 'mine', status: 'ALL', pageSize: 100),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0] as ClaimableOvertime;
        _requests = (results[1] as OvertimeRequestList).results;
      });
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load your overtime'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _claim(ClaimableOvertimeDay d) async {
    final sent = await showPaySheet<bool>(
      context,
      title: 'Claim overtime',
      builder: (context) => _ClaimBody(day: d, hasTeamLead: _data?.hasTeamLead ?? false),
    );
    if (sent == true) _load();
  }

  Future<void> _cancel(OvertimeRequest r) async {
    final d = parseDateOnly(r.date);
    if (!await confirmDialog(
      context,
      'Cancel your overtime request for ${d == null ? r.date : formatDDMMM(d)}?',
      confirm: 'Cancel request',
      danger: true,
    )) {
      return;
    }
    try {
      await overtimeRequestService.act(r.id, 'cancel');
      if (!mounted) return;
      showToast(context, 'Request cancelled');
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not cancel'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final claimable = [for (final d in data?.days ?? const <ClaimableOvertimeDay>[]) if (d.canClaim) d];
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        phone: phone,
                        subtitle: 'Overtime that needs approval is paid only after you claim it here and it is approved'
                            '${data?.hasTeamLead == true ? ' by your team lead and HR.' : ' by HR.'}',
                      ),
                      const SizedBox(height: 12),
                      if (data != null && !data.requiresApproval) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: PayColors.emerald50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PayColors.emerald100),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_outline_rounded, size: 16, color: PayColors.emerald700),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('Your overtime is approved automatically, so there is nothing to claim.',
                                    style: TextStyle(fontSize: 12.5, color: PayColors.emerald800)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      PayCard(
                        padding: EdgeInsets.zero,
                        children: [
                          _CardHead(
                            title: 'Overtime to claim',
                            count: claimable.length,
                            subtitle: 'Last 60 days, recorded from your punches.',
                          ),
                          if (_loading) const _Progress() else _divider,
                          DividedList(
                            empty: _loading ? 'Loading...' : 'No overtime waiting to be claimed.',
                            children: [
                              for (final d in claimable)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: PayColors.emerald50,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.timer_outlined, size: 15, color: PayColors.emerald700),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(_dayLabel(d.date),
                                                style: const TextStyle(
                                                    fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                                            Text.rich(
                                              TextSpan(
                                                text: 'Recorded overtime: ',
                                                style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
                                                children: [
                                                  TextSpan(
                                                    text: fmtMinutes(d.calculatedMinutes),
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.w600, color: PayColors.gray800),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      payButton('Claim',
                                          icon: Icons.send_outlined,
                                          color: PayColors.emerald600,
                                          onPressed: () => _claim(d)),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      PayCard(
                        padding: EdgeInsets.zero,
                        children: [
                          _CardHead(title: 'My requests', count: _requests.length),
                          if (_loading) const _Progress() else _divider,
                          DividedList(
                            empty: _loading ? 'Loading...' : 'You have not claimed any overtime yet.',
                            children: [for (final r in _requests) _requestRow(r)],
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
      ),
    );
  }

  Widget _requestRow(OvertimeRequest r) {
    final partial = r.status == 'APPROVED' && r.approvedMinutes != null && r.approvedMinutes != r.minutes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: _dayLabel(r.date),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
                    children: [
                      TextSpan(text: ' · ${fmtMinutes(r.minutes)}', style: const TextStyle(fontWeight: FontWeight.w400)),
                      if (partial)
                        TextSpan(
                          text: '  Approved ${fmtMinutes(r.approvedMinutes)}',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w600, color: PayColors.emerald700),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              overtimeStatusBadge(r),
              if (r.canCancel)
                IconButton(
                  tooltip: 'Cancel request',
                  onPressed: () => _cancel(r),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                  icon: const Icon(Icons.close_rounded, size: 16, color: PayColors.red600),
                ),
            ],
          ),
          const SizedBox(height: 3),
          DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 12),
            child: OvertimeRequestDetails(req: r),
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) =>
      const LinearProgressIndicator(minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50);
}

class _CardHead extends StatelessWidget {
  const _CardHead({required this.title, this.count = 0, this.subtitle});

  final String title;
  final int count;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(
            text: title,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900),
            children: [
              if (count > 0)
                TextSpan(
                    text: '  $count',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray400)),
            ],
          )),
          if (subtitle != null)
            Text(subtitle!, style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.phone, required this.subtitle});

  final bool phone;
  final String subtitle;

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
          child: const Icon(Icons.timer_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('My Overtime',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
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
      ],
    );
  }
}

class _ClaimBody extends StatefulWidget {
  const _ClaimBody({required this.day, required this.hasTeamLead});

  final ClaimableOvertimeDay day;
  final bool hasTeamLead;

  @override
  State<_ClaimBody> createState() => _ClaimBodyState();
}

class _ClaimBodyState extends State<_ClaimBody> {
  final _work = TextEditingController();
  final _site = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _work.dispose();
    _site.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_work.text.trim().isEmpty || _site.text.trim().isEmpty) {
      showToast(context, 'Fill in the work done and the site / location', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await overtimeRequestService.create(date: widget.day.date, workDone: _work.text.trim(), site: _site.text.trim());
      if (!mounted) return;
      showToast(context, widget.hasTeamLead ? 'Sent to your team lead' : 'Sent to HR');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not send the request'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.day;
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
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: PayColors.gray50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PayColors.gray100),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined, size: 16, color: PayColors.gray500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_dayLabel(d.date),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900)),
                    ),
                    Text('Recorded ${fmtMinutes(d.calculatedMinutes)}',
                        style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              FieldLabel(
                label: 'Work done *',
                child: TextField(
                  controller: _work,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 13),
                  decoration: fieldDecoration(hint: 'What did you work on?').copyWith(counterText: '', isDense: true),
                ),
              ),
              const SizedBox(height: 10),
              LabeledTextField(
                label: 'Site / location *',
                controller: _site,
                maxLength: 200,
                hint: 'e.g. Head office, Client site – Al Quoz',
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 6),
              Text(
                widget.hasTeamLead
                    ? 'Your team lead reviews it first, then HR gives the final approval.'
                    : 'HR reviews and approves it.',
                style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
              ),
            ],
          ),
        ),
        SheetActions(label: 'Send request', color: PayColors.emerald600, busy: _saving, onPressed: _send),
      ],
    );
  }
}
