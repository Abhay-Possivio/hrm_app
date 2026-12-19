// Port of features/employee/payslips/MyLeaveSalaryPage.tsx (/portal/leave-salary):
// ask for the salary of an annual leave to be paid before the leave starts.
// It is then taken from the salary of the leave month.
//
// Compact layout:
//   [Payroll paused note]
//   Header (one line): icon · Leave salary · subtitle
//   New request card: title · balance | first day · last day · note · Send (one row on wide screens)
//   My requests card: one row per request (dates · days · details | status · Withdraw)

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart' show PayrollSuspendedNote;
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo600 = Color(0xFF4F46E5);
  static const red600 = Color(0xFFDC2626);
}

/// Status → (label, background, text colour)
const _status = <String, (String, Color, Color)>{
  'PENDING': ('Waiting for approval', Color(0xFFFEF3C7), Color(0xFF92400E)),
  'APPROVED': ('Approved', Color(0xFFE0E7FF), Color(0xFF3730A3)),
  'PAID': ('Paid', Color(0xFFD1FAE5), Color(0xFF065F46)),
  'REJECTED': ('Rejected', Color(0xFFFEE2E2), Color(0xFFB91C1C)),
  'CANCELLED': ('Cancelled', Color(0xFFF3F4F6), Color(0xFF4B5563)),
};

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);
const _label = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);

InputDecoration _dense({String? hint}) => fieldDecoration(hint: hint).copyWith(
      isDense: true,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    );

class LeaveSalaryPage extends StatefulWidget {
  const LeaveSalaryPage({super.key});

  @override
  State<LeaveSalaryPage> createState() => _LeaveSalaryPageState();
}

class _LeaveSalaryPageState extends State<LeaveSalaryPage> {
  List<LeaveSalaryRequest> _rows = const [];
  double? _balance;
  bool _loading = true;

  String _from = '';
  String _to = '';
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (balance, rows) = await payrollService.myLeaveSalary();
      if (mounted) {
        setState(() {
          _balance = balance;
          _rows = rows;
        });
      }
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_from.isEmpty || _to.isEmpty) {
      showToast(context, 'Choose the first and the last day of your leave', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await payrollService.requestLeaveSalary(leaveFrom: _from, leaveTo: _to, note: _note.text.trim());
      if (!mounted) return;
      showToast(context, 'Request sent to payroll');
      setState(() {
        _from = '';
        _to = '';
        _note.clear();
      });
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not send the request'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _withdraw(LeaveSalaryRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Withdraw this request?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _K.red600),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await payrollService.withdrawLeaveSalary(r.id);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not withdraw'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suspended = context.select<AuthStore, bool>((s) => s.user?.payrollSuspended ?? false);
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final phone = constraints.maxWidth < 640;
          final wide = constraints.maxWidth >= 820;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(phone ? 12 : 20),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (suspended) ...[
                        const PayrollSuspendedNote(
                            text: 'New leave salary requests are paused for now. You can still see your earlier requests.'),
                        const SizedBox(height: 10),
                      ],
                      _header(phone),
                      const SizedBox(height: 12),
                      _requestCard(wide),
                      const SizedBox(height: 12),
                      _listCard(),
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

  Widget _header(bool phone) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _K.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _K.indigo100),
          ),
          child: const Icon(Icons.flight_takeoff_rounded, size: 18, color: _K.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('Leave salary',
                    style: TextStyle(
                        fontSize: phone ? 17 : 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: _K.gray900)),
              ),
              const Text(
                'Get the salary for your annual leave before you go. It is then taken from the salary of the leave month.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, height: 1.35, color: _K.gray500),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _requestCard(bool wide) {
    final from = _Labeled(
      label: 'First day of leave',
      child: _DateBox(
        value: _from,
        onChanged: (v) => setState(() {
          _from = v;
          if (_to.isNotEmpty && v.isNotEmpty && _to.compareTo(v) < 0) _to = '';
        }),
      ),
    );
    final to = _Labeled(
      label: 'Last day of leave',
      child: _DateBox(
        value: _to,
        min: _from.isEmpty ? null : _from,
        onChanged: (v) => setState(() => _to = v),
      ),
    );
    final note = _Labeled(
      label: 'Note (optional)',
      child: TextField(
        controller: _note,
        maxLength: 255,
        style: const TextStyle(fontSize: 13, color: _K.gray900),
        decoration: _dense(hint: 'e.g. Annual vacation'),
      ),
    );
    final send = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: _K.indigo600,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      onPressed: _saving ? null : _submit,
      child: _saving
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Text('Send request'),
    );

    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text('New request', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900)),
              ),
              if (_balance != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _K.indigo50,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: _K.indigo100),
                  ),
                  child: Text.rich(
                    TextSpan(
                      text: 'Annual leave balance: ',
                      style: const TextStyle(fontSize: 11.5, color: _K.gray600),
                      children: [
                        TextSpan(
                          text: '${fmtDays(_balance)} days',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: _K.gray900),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        _divider,
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(width: 170, child: from),
                    const SizedBox(width: 8),
                    SizedBox(width: 170, child: to),
                    const SizedBox(width: 8),
                    Expanded(child: note),
                    const SizedBox(width: 8),
                    send,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: from),
                        const SizedBox(width: 8),
                        Expanded(child: to),
                      ],
                    ),
                    const SizedBox(height: 8),
                    note,
                    const SizedBox(height: 10),
                    send,
                  ],
                ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Text('Apply for the leave itself under Apply for Leave as usual.',
              style: TextStyle(fontSize: 11.5, color: _K.gray500)),
        ),
      ],
    );
  }

  Widget _listCard() {
    return _Card(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Text.rich(TextSpan(
            text: 'My requests',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900),
            children: [
              if (_rows.isNotEmpty)
                TextSpan(
                    text: '  ${_rows.length}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray400)),
            ],
          )),
        ),
        if (_loading)
          const LinearProgressIndicator(minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
        else
          _divider,
        if (_rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.flight_takeoff_rounded, size: 16, color: _K.gray400),
                const SizedBox(width: 8),
                Text(_loading ? 'Loading...' : 'No leave salary requests yet.',
                    style: const TextStyle(fontSize: 12.5, color: _K.gray500)),
              ],
            ),
          )
        else
          for (final (i, r) in _rows.indexed) ...[
            if (i > 0) _divider,
            _row(r),
          ],
      ],
    );
  }

  Widget _row(LeaveSalaryRequest r) {
    final (label, bg, fg) = _status[r.status] ?? (r.status, const Color(0xFFF3F4F6), const Color(0xFF4B5563));
    final details = [
      if (r.amount.isNotEmpty) fmtMoney(r.amount),
      if (r.status == 'APPROVED' && r.payYear != null && r.payMonth != null)
        'paid with the ${monthLabel(r.payYear!, r.payMonth!)} payroll',
      if (r.decisionNote.isNotEmpty) r.decisionNote,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: '${fmtDay(r.leaveFrom)} – ${fmtDay(r.leaveTo)}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900),
                    children: [
                      TextSpan(
                        text: ' (${r.days} days)',
                        style: const TextStyle(fontWeight: FontWeight.w400, color: _K.gray500),
                      ),
                    ],
                  ),
                ),
                if (details.isNotEmpty)
                  Text(details, style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
            child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          ),
          if (r.status == 'PENDING')
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: _K.red600,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              onPressed: () => _withdraw(r),
              child: const Text('Withdraw'),
            )
          else
            const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [Text(label, style: _label), const SizedBox(height: 4), child],
    );
  }
}

/// A date shown as "18 Dec 2026"; tapping opens the picker. The value is yyyy-MM-dd.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.value, required this.onChanged, this.min});

  final String value;
  final String? min;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(value);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final first = DateTime.tryParse(min ?? '') ?? DateTime(2000);
        final last = DateTime(2100);
        var initial = d ?? DateTime.now();
        if (initial.isBefore(first)) initial = first;
        final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
        if (picked != null) {
          onChanged('${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
        }
      },
      child: InputDecorator(
        isEmpty: d == null,
        decoration: _dense(hint: 'Pick a date').copyWith(
          suffixIcon: const Icon(Icons.event_outlined, size: 16, color: _K.gray500),
          suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 0),
        ),
        child: Text(
          d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}',
          style: const TextStyle(fontSize: 13, color: _K.gray900),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
