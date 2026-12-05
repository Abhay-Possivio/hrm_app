// Port of features/employee/payslips/MyLeaveSalaryPage.tsx (/portal/leave-salary):
// ask for the salary of an annual leave to be paid before the leave starts.
// It is then taken from the salary of the leave month.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo500 = Color(0xFF6366F1);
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
        title: const Text('Withdraw this request?'),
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
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 24 : 16),
          children: [
            const Row(
              children: [
                Icon(Icons.flight_takeoff_rounded, size: 26, color: _K.indigo500),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Leave salary',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: _K.gray900)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Get the salary for your annual leave before you go. It is then taken from the salary of the leave month.',
              style: TextStyle(fontSize: 13, color: _K.gray500),
            ),
            const SizedBox(height: 20),
            _Card(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('New request', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
                if (_balance != null) ...[
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      text: 'Annual leave balance: ',
                      style: const TextStyle(fontSize: 13, color: _K.gray600),
                      children: [
                        TextSpan(
                          text: '${fmtDays(_balance)} days',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: _K.gray900),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DateField(
                        label: 'First day of leave',
                        value: _from,
                        onChanged: (v) => setState(() {
                          _from = v;
                          if (_to.isNotEmpty && v.isNotEmpty && _to.compareTo(v) < 0) _to = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DateField(
                        label: 'Last day of leave',
                        value: _to,
                        min: _from.isEmpty ? null : _from,
                        onChanged: (v) => setState(() => _to = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. Annual vacation'),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _K.indigo600,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Send request', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 8),
                const Text('Apply for the leave itself under Apply for Leave as usual.',
                    style: TextStyle(fontSize: 12, color: _K.gray500)),
              ],
            ),
            const SizedBox(height: 16),
            _Card(
              children: [
                if (_rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Text(_loading ? 'Loading...' : 'No leave salary requests yet.',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: _K.gray400)),
                  )
                else
                  for (final (i, r) in _rows.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: _K.gray100),
                    _row(r),
                  ],
              ],
            ),
          ],
        ),
      ),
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
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: '${fmtDay(r.leaveFrom)} – ${fmtDay(r.leaveTo)}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.gray900),
                    children: [
                      TextSpan(
                        text: ' (${r.days} days)',
                        style: const TextStyle(fontWeight: FontWeight.w400, color: _K.gray500),
                      ),
                    ],
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details, style: const TextStyle(fontSize: 12, color: _K.gray500)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
                child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
              ),
              if (r.status == 'PENDING')
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: _K.red600, visualDensity: VisualDensity.compact),
                  onPressed: () => _withdraw(r),
                  child: const Text('Withdraw', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding = EdgeInsets.zero});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
