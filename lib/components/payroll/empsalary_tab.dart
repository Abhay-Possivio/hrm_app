// Port of features/admin/payroll/EmployeeSalaryTab.tsx and ScheduledPayCard.tsx:
// the employee profile's Salary tab (payroll users only). The salary
// structure with its history, payment and social insurance details, and
// payments made only in chosen months (e.g. a yearly air ticket).

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray800 = Color(0xFF1F2937);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo800 = Color(0xFF3730A3);
  static const indigo900 = Color(0xFF312E81);
  static const red600 = Color(0xFFDC2626);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
  static const amber900 = Color(0xFF78350F);
}

String _today() => dateKey(DateTime.now());

class EmployeeSalaryTab extends StatefulWidget {
  const EmployeeSalaryTab({super.key, required this.employeeId});

  final int employeeId;

  @override
  State<EmployeeSalaryTab> createState() => _EmployeeSalaryTabState();
}

class _EmployeeSalaryTabState extends State<EmployeeSalaryTab> {
  EmployeePayroll? _data;
  List<PayComponent> _components = const [];
  List<SocialScheme> _schemes = const [];
  List<SalaryTemplate> _templates = const [];
  String? _error;

  // Salary form
  final Map<int, TextEditingController> _amounts = {};
  String _from = _today();
  final _note = TextEditingController();
  String _payout = '';
  bool _savingSalary = false;

  // Payment details form
  String _method = 'BANK';
  final _bankName = TextEditingController();
  final _iban = TextEditingController();
  final _routing = TextEditingController();
  final _wps = TextEditingController();
  final _opening = TextEditingController();
  String _group = 'EXPAT';
  String _social = ''; // '' automatic, 'exempt', or a scheme id
  String _registeredOn = '';
  String _lastDay = '';
  String _probationEnd = '';
  String _openingDate = '';
  bool _savingProfile = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _amounts.values) {
      c.dispose();
    }
    for (final c in [_note, _bankName, _iban, _routing, _wps, _opening]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        payrollService.getEmployee(widget.employeeId),
        payrollService.listComponents(),
        payrollService.listSchemes(),
      ]);
      if (!mounted) return;
      setState(() {
        _components = [for (final c in results[1] as List<PayComponent>) if (c.isActive) c];
        _schemes = results[2] as List<SocialScheme>;
        _apply(results[0] as EmployeePayroll);
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiError(e, 'Could not load salary'));
    }
    try {
      final t = await payrollService.listTemplates();
      if (mounted) setState(() => _templates = t);
    } catch (_) {}
  }

  TextEditingController _amount(int componentId) => _amounts.putIfAbsent(componentId, TextEditingController.new);

  void _setAmounts(List<SalaryLine> lines) {
    for (final c in _amounts.values) {
      c.text = '';
    }
    for (final l in lines) {
      _amount(l.componentId).text = l.amount;
    }
  }

  /// Shows a fresh server copy in both forms.
  void _apply(EmployeePayroll d) {
    _data = d;
    _setAmounts(d.structures.isEmpty ? const [] : d.structures.first.lines);
    final p = d.profile;
    _method = p.paymentMethod;
    _bankName.text = p.bankName;
    _iban.text = p.iban;
    _routing.text = p.routingCode;
    _wps.text = p.wpsPersonId;
    _opening.text = p.leaveOpeningBalance;
    _group = p.nationalityGroup;
    _social = p.socialExempt ? 'exempt' : (p.socialSchemeId == null ? '' : '${p.socialSchemeId}');
    _registeredOn = p.socialRegisteredOn ?? '';
    _lastDay = p.lastWorkingDay ?? '';
    _probationEnd = p.probationEnd ?? '';
    _openingDate = p.leaveOpeningDate ?? '';
  }

  double get _basic => _components
      .where((c) => c.isBasic)
      .fold(0.0, (s, c) => s + amountOf(_amounts[c.id]?.text));

  double _valueOf(PayComponent c) =>
      c.calc == 'PERCENT_BASIC' ? _basic * amountOf(c.percent) / 100 : amountOf(_amounts[c.id]?.text);

  double get _monthly => _components.fold(
      0.0, (s, c) => s + (c.kind == 'EARNING' ? _valueOf(c) : (c.kind == 'DEDUCTION' ? -_valueOf(c) : 0)));

  Future<void> _saveSalary() async {
    if (_basic == 0) {
      showToast(context, 'Enter the basic salary', error: true);
      return;
    }
    setState(() => _savingSalary = true);
    try {
      final d = await payrollService.setSalary(
        widget.employeeId,
        effectiveFrom: _from,
        note: _note.text.trim(),
        payoutMonth: _payout,
        lines: [
          for (final c in _components)
            if (c.calc == 'FIXED')
              (componentId: c.id, amount: _amounts[c.id]?.text.trim().isNotEmpty == true ? _amounts[c.id]!.text.trim() : '0'),
        ],
      );
      if (!mounted) return;
      showToast(context, d.revisionStatus == 'PENDING' ? 'Salary change sent for approval' : 'Salary saved');
      setState(() {
        _apply(d);
        _note.clear();
        _payout = '';
      });
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save the salary'), error: true);
    } finally {
      if (mounted) setState(() => _savingSalary = false);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    String? orNull(String v) => v.isEmpty ? null : v;
    try {
      final d = await payrollService.saveProfile(widget.employeeId, {
        'payment_method': _method,
        'bank_name': _bankName.text.trim(),
        'iban': _iban.text.trim().toUpperCase(),
        'routing_code': _routing.text.trim(),
        'wps_person_id': _wps.text.trim(),
        'nationality_group': _group,
        'social_exempt': _social == 'exempt',
        'social_scheme_id': _social.isEmpty || _social == 'exempt' ? null : int.tryParse(_social),
        'social_registered_on': orNull(_registeredOn),
        'last_working_day': orNull(_lastDay),
        'probation_end': orNull(_probationEnd),
        'leave_opening_balance': _opening.text.trim().isEmpty ? '0' : _opening.text.trim(),
        'leave_opening_date': orNull(_openingDate),
      });
      if (!mounted) return;
      showToast(
          context,
          d.bankChange == 'PENDING'
              ? 'Saved. The new bank details wait for another payroll user to approve them.'
              : 'Payment details saved');
      setState(() => _apply(d));
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _decideBank(String action) async {
    setState(() => _savingProfile = true);
    try {
      final d = await payrollService.decideBankChange(widget.employeeId, action);
      if (!mounted) return;
      showToast(context, action == 'approve' ? 'Bank change approved' : 'Bank change rejected');
      setState(() => _apply(d));
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not decide the bank change'), error: true);
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _certificate() async {
    final purpose = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Salary certificate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('What is it for? (optional)', style: TextStyle(fontSize: 13, color: _K.gray600)),
            const SizedBox(height: 8),
            TextField(
              controller: purpose,
              autofocus: true,
              decoration: fieldDecoration(hint: 'e.g. bank loan, visa'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _K.indigo600),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create PDF'),
          ),
        ],
      ),
    );
    final text = purpose.text.trim();
    purpose.dispose();
    if (ok != true) return;
    try {
      await payrollService.downloadCertificate(widget.employeeId, purpose: text);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not create the certificate'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Text(_error ?? 'Loading salary...',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: _K.gray400)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _salaryCard(d),
        const SizedBox(height: 16),
        _paymentCard(d),
        const SizedBox(height: 16),
        _ScheduledPayCard(employeeId: widget.employeeId, currency: d.currency),
      ],
    );
  }

  // ── Salary ──

  Widget _salaryCard(EmployeePayroll d) {
    final names = {for (final c in _components) c.id: c.name};
    final pending = d.pendingFrom;
    return _Card(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Salary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
            ),
            if (d.structures.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: _K.indigo600, visualDensity: VisualDensity.compact),
                onPressed: _certificate,
                child: const Text('Salary certificate', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        Text.rich(
          TextSpan(
            text: 'Monthly ',
            style: const TextStyle(fontSize: 13, color: _K.gray600),
            children: [
              TextSpan(
                text: fmtMoney(_monthly, d.currency),
                style: const TextStyle(fontWeight: FontWeight.w700, color: _K.gray900),
              ),
            ],
          ),
        ),
        if (pending.isNotEmpty) ...[
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => context.go('/admin/payroll/revisions'),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _K.amber50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _K.amber200),
              ),
              child: Text.rich(
                TextSpan(
                  text: '${pending.length == 1 ? 'A salary change' : '${pending.length} salary changes'} from '
                      '${pending.join(', ')} ${pending.length == 1 ? 'is' : 'are'} waiting for approval in ',
                  children: const [
                    TextSpan(
                      text: 'Payroll › Salary changes',
                      style: TextStyle(fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
                    ),
                    TextSpan(text: '.'),
                  ],
                ),
                style: const TextStyle(fontSize: 13, color: _K.amber900),
              ),
            ),
          ),
        ],
        if (_templates.isNotEmpty) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ValueKey('template-${_templates.length}'),
            value: null,
            isExpanded: true,
            hint: const Text('Fill from a salary template...', style: TextStyle(fontSize: 14, color: _K.gray700)),
            decoration: fieldDecoration(),
            items: [for (final t in _templates) DropdownMenuItem(value: t.id, child: Text(t.name))],
            onChanged: (id) {
              final t = _templates.where((x) => x.id == id).firstOrNull;
              if (t != null) setState(() => _setAmounts(t.lines));
            },
          ),
        ],
        const SizedBox(height: 12),
        for (final c in _components)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: c.name,
                      style: const TextStyle(fontSize: 14, color: _K.gray800),
                      children: [
                        if (c.kind == 'DEDUCTION')
                          const TextSpan(
                            text: '  DEDUCTION',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _K.red600),
                          ),
                        if (c.kind == 'BENEFIT')
                          const TextSpan(
                            text: '  EMPLOYER-PAID, NOT IN NET',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _K.gray500),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 140,
                  child: switch (c.calc) {
                    'PERCENT_BASIC' => Text(
                        '${c.percent}% of basic = ${fmtMoney(_valueOf(c))}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 13, color: _K.gray600),
                      ),
                    'FORMULA' => Tooltip(
                        message: c.formula,
                        child: Text(
                          '= ${c.formula}',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: _K.gray500),
                        ),
                      ),
                    _ => TextField(
                        controller: _amount(c.id),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.right,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 14, color: _K.gray900),
                        decoration: fieldDecoration(hint: '0.00'),
                      ),
                  },
                ),
              ],
            ),
          ),
        const Divider(height: 24, color: _K.gray100),
        DateField(
          label: 'Applies from',
          value: _from,
          clearable: false,
          onChanged: (v) => setState(() {
            _from = v;
            if (_payout.isNotEmpty && _payout.compareTo(v.substring(0, 7)) < 0) _payout = '';
          }),
        ),
        const SizedBox(height: 12),
        LabeledTextField(label: 'Note (optional)', controller: _note, maxLength: 255, hint: 'e.g. Annual increment'),
        const SizedBox(height: 12),
        MonthField(
          label: 'Pay it from (optional)',
          value: _payout,
          min: _from.length >= 7 ? _from.substring(0, 7) : null,
          onChanged: (v) => setState(() => _payout = v),
          help: 'Payroll keeps the old salary until this month, then pays the difference since "Applies from" as arrears.',
        ),
        const SizedBox(height: 14),
        _SaveButton(
          label: 'Save salary',
          saving: _savingSalary,
          color: _K.indigo600,
          onPressed: _saveSalary,
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'A new date keeps the old salary in history; payroll prorates a change in the middle of a month. '
              'Components are managed in ',
              style: TextStyle(fontSize: 12, color: _K.gray500),
            ),
            InkWell(
              onTap: () => context.go('/admin/payroll/settings'),
              child: const Text('Payroll › Settings',
                  style: TextStyle(fontSize: 12, color: _K.indigo600, decoration: TextDecoration.underline)),
            ),
            const Text('.', style: TextStyle(fontSize: 12, color: _K.gray500)),
          ],
        ),
        if (d.structures.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.history, size: 14, color: _K.gray400),
              SizedBox(width: 6),
              Text('HISTORY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: _K.gray400)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _K.gray100),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < d.structures.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: _K.gray100),
                  _historyRow(d.structures[i], names),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _historyRow(SalaryStructure s, Map<int, String> names) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: 'From ${s.effectiveFrom}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray900),
              children: [
                if (s.payoutYear != null && s.payoutMonth != null)
                  TextSpan(
                    text: ' · paid from ${monthLabel(s.payoutYear!, s.payoutMonth!)}',
                    style: const TextStyle(fontWeight: FontWeight.w400, color: _K.gray500),
                  ),
                if (s.note.isNotEmpty)
                  TextSpan(text: ' · ${s.note}', style: const TextStyle(fontWeight: FontWeight.w400, color: _K.gray500)),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.lines.map((l) => '${names[l.componentId] ?? 'Component'} ${fmtMoney(l.amount)}').join(' · '),
            style: const TextStyle(fontSize: 12, color: _K.gray500),
          ),
        ],
      ),
    );
  }

  // ── Payment and social insurance ──

  /// A bank change waiting for a second payroll user.
  Widget _pendingBank(PendingBankChange b) {
    const amber50 = Color(0xFFFFFBEB);
    const amber200 = Color(0xFFFDE68A);
    const amber600 = Color(0xFFD97706);
    const amber900 = Color(0xFF78350F);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: amber50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: amber200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 13, height: 1.45, color: amber900),
              children: [
                const TextSpan(text: 'Bank change waiting for approval', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' (asked by ${b.requestedBy}): '),
                if (b.paymentMethod == 'BANK') ...[
                  const TextSpan(text: 'bank transfer to '),
                  TextSpan(
                      text: b.bankName.isEmpty ? 'bank' : b.bankName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const TextSpan(text: ', IBAN '),
                  TextSpan(
                      text: b.ibanMasked.isEmpty ? '-' : b.ibanMasked,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                ] else
                  TextSpan(text: 'paid by ${b.paymentMethod.toLowerCase()}'),
                const TextSpan(
                    text: '. Salaries keep going to the current account until another payroll user approves it.'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: amber600,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _savingProfile ? null : () => _decideBank('approve'),
                child: const Text('Approve', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: amber900,
                  side: const BorderSide(color: amber200),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _savingProfile ? null : () => _decideBank('reject'),
                child: const Text('Reject', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentCard(EmployeePayroll d) {
    final schemes = [for (final s in _schemes) if (s.country == d.country) s];
    final ibanProblem = d.profile.ibanProblem.isNotEmpty && _iban.text.trim().toUpperCase() == d.profile.iban;
    final leave = d.leave;
    const gap = SizedBox(height: 12);

    return _Card(
      children: [
        const Text('Payment and social insurance',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
        const SizedBox(height: 12),
        if (d.pendingBank != null) ...[
          _pendingBank(d.pendingBank!),
          gap,
        ],
        LabeledSelect<String>(
          label: 'Paid by',
          value: _method,
          options: const [('BANK', 'Bank transfer'), ('CASH', 'Cash'), ('CHEQUE', 'Cheque')],
          onChanged: (v) => setState(() => _method = v ?? _method),
        ),
        gap,
        LabeledTextField(label: 'Bank name', controller: _bankName, maxLength: 100),
        gap,
        LabeledTextField(
          label: 'IBAN',
          controller: _iban,
          maxLength: 40,
          monospace: true,
          textCapitalization: TextCapitalization.characters,
          hint: d.country == 'SA' ? 'SA00 0000 0000 0000 0000 0000' : 'AE00 0000 0000 0000 0000 000',
          onChanged: (_) => setState(() {}),
        ),
        if (ibanProblem)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 14, color: _K.amber700),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(d.profile.ibanProblem, style: const TextStyle(fontSize: 12, color: _K.amber700)),
                ),
              ],
            ),
          ),
        gap,
        LabeledTextField(label: 'Bank routing code', controller: _routing, maxLength: 20),
        if (d.country == 'AE') ...[
          gap,
          LabeledTextField(label: 'WPS personal ID (MoHRE)', controller: _wps, maxLength: 20),
        ],
        gap,
        LabeledSelect<String>(
          label: 'Nationality group',
          value: _group,
          options: nationalityGroups,
          onChanged: (v) => setState(() => _group = v ?? _group),
        ),
        gap,
        LabeledSelect<String>(
          label: 'Social insurance',
          value: _social,
          options: [
            ('', 'Automatic (by nationality group)'),
            for (final s in schemes) ('${s.id}', '${s.name}${s.isActive ? '' : ' (inactive)'}'),
            ('exempt', 'Not covered'),
          ],
          onChanged: (v) => setState(() => _social = v ?? ''),
        ),
        if (d.country == 'SA') ...[
          gap,
          DateField(
            label: 'First registered with GOSI on',
            value: _registeredOn,
            onChanged: (v) => setState(() => _registeredOn = v),
          ),
        ],
        gap,
        Row(
          children: [
            Expanded(
              child: DateField(label: 'Last working day', value: _lastDay, onChanged: (v) => setState(() => _lastDay = v)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DateField(
                label: 'Probation ends on',
                value: _probationEnd,
                onChanged: (v) => setState(() => _probationEnd = v),
              ),
            ),
          ],
        ),
        gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LabeledTextField(
                label: 'Opening leave balance (days)',
                controller: _opening,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DateField(
                label: 'Opening balance date',
                value: _openingDate,
                onChanged: (v) => setState(() => _openingDate = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _K.indigo50, borderRadius: BorderRadius.circular(12)),
          child: leave == null
              ? const Text('Add the date of joining to see the leave balance.',
                  style: TextStyle(fontSize: 13, color: _K.indigo900))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Annual leave balance: ${fmtDays(leave.balance)} days',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.indigo900)),
                    const SizedBox(height: 2),
                    Text(
                      '${leave.opening != 0 ? '${fmtDays(leave.opening)} opening + ' : ''}'
                      '${fmtDays(leave.accrued)} earned since ${leave.openingDate} − ${fmtDays(leave.taken)} taken. '
                      'Earns 2 days a month after 6 months in the first year, then the yearly entitlement.',
                      style: const TextStyle(fontSize: 12, color: _K.indigo800),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SaveButton(
          label: 'Save payment details',
          saving: _savingProfile,
          color: _K.gray900,
          onPressed: _saveProfile,
        ),
        const SizedBox(height: 8),
        const Text('The IBAN is stored encrypted and shown only to payroll users.',
            style: TextStyle(fontSize: 12, color: _K.gray500)),
      ],
    );
  }
}

// ── Scheduled payments ──────────────────────────────────────────────────────

const _repeat = <(int, String)>[
  (0, 'Only once'),
  (1, 'Every month'),
  (3, 'Every 3 months'),
  (6, 'Every 6 months'),
  (12, 'Every year'),
  (24, 'Every 2 years'),
];

String _repeatLabel(int n) {
  for (final (v, label) in _repeat) {
    if (v == n) return label;
  }
  return 'Every $n months';
}

class _ScheduledPayCard extends StatefulWidget {
  const _ScheduledPayCard({required this.employeeId, required this.currency});

  final int employeeId;
  final String currency;

  @override
  State<_ScheduledPayCard> createState() => _ScheduledPayCardState();
}

class _ScheduledPayCardState extends State<_ScheduledPayCard> {
  List<ScheduledPay> _rows = const [];
  bool _adding = false;

  final _name = TextEditingController(text: 'Air ticket allowance');
  final _amount = TextEditingController();
  String _kind = 'EARNING';
  String _month = monthKey(DateTime.now());
  int _every = 12;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await payrollService.listScheduled(widget.employeeId);
      if (mounted) setState(() => _rows = rows);
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  void _reset() {
    _name.text = 'Air ticket allowance';
    _amount.clear();
    _kind = 'EARNING';
    _month = monthKey(DateTime.now());
    _every = 12;
  }

  Future<void> _add() async {
    final parts = _month.split('-');
    setState(() => _saving = true);
    try {
      await payrollService.createScheduled(
        widget.employeeId,
        name: _name.text.trim(),
        kind: _kind,
        amount: _amount.text.trim(),
        firstYear: int.parse(parts[0]),
        firstMonth: int.parse(parts[1]),
        everyMonths: _every,
      );
      if (!mounted) return;
      showToast(context, 'Scheduled payment added');
      setState(() {
        _reset();
        _adding = false;
      });
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not add'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _guard(Future<void> Function() fn) async {
    try {
      await fn();
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not save'), error: true);
    }
  }

  Future<void> _delete(ScheduledPay r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${r.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _K.red600),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await _guard(() => payrollService.deleteScheduled(r.id));
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _name.text.trim().isNotEmpty && amountOf(_amount.text) > 0 && !_saving;
    return _Card(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.event_repeat_outlined, size: 16, color: _K.indigo500),
                      SizedBox(width: 6),
                      Text('Scheduled payments',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
                    ],
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Paid or deducted only in the chosen months by the monthly payroll, e.g. a yearly air ticket.',
                    style: TextStyle(fontSize: 12, color: _K.gray500),
                  ),
                ],
              ),
            ),
            if (!_adding) ...[
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _K.gray900,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => setState(() => _adding = true),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (_rows.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _K.gray100),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: _K.gray100),
                  _row(_rows[i]),
                ],
              ],
            ),
          )
        else if (!_adding)
          const Text('None.', style: TextStyle(fontSize: 14, color: _K.gray400)),
        if (_adding) ...[
          if (_rows.isNotEmpty) const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _K.gray50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _K.gray200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LabeledTextField(label: 'Name', controller: _name, maxLength: 80, onChanged: (_) => setState(() {})),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: LabeledSelect<String>(
                        label: 'Type',
                        value: _kind,
                        options: const [('EARNING', 'Payment'), ('DEDUCTION', 'Deduction')],
                        onChanged: (v) => setState(() => _kind = v ?? _kind),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LabeledTextField(
                        label: 'Amount',
                        controller: _amount,
                        hint: '0.00',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: MonthField(
                        label: 'First month',
                        value: _month,
                        clearable: false,
                        onChanged: (v) => setState(() => _month = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LabeledSelect<int>(
                        label: 'Repeat',
                        value: _every,
                        options: _repeat,
                        onChanged: (v) => setState(() => _every = v ?? _every),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: _K.gray600),
                      onPressed: () => setState(() => _adding = false),
                      child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _K.indigo600,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: canSave ? _add : null,
                      child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(ScheduledPay r) {
    final deduction = r.kind == 'DEDUCTION';
    return Opacity(
      opacity: r.isActive ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: r.name,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900),
                      children: [
                        TextSpan(
                          text: ' ${deduction ? '−' : ''}${fmtMoney(r.amount, widget.currency)}',
                          style: TextStyle(fontWeight: FontWeight.w400, color: deduction ? _K.red600 : _K.gray900),
                        ),
                      ],
                    ),
                  ),
                  Text('${_repeatLabel(r.everyMonths)} from ${monthLabel(r.firstYear, r.firstMonth)}',
                      style: const TextStyle(fontSize: 12, color: _K.gray500)),
                ],
              ),
            ),
            Switch(
              value: r.isActive,
              onChanged: (on) => _guard(() => payrollService.setScheduledActive(r.id, on)),
            ),
            IconButton(
              tooltip: 'Delete ${r.name}',
              onPressed: () => _delete(r),
              icon: const Icon(Icons.delete_outline, size: 20, color: _K.gray400),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared bits ─────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.label, required this.saving, required this.color, required this.onPressed});

  final String label;
  final bool saving;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: saving ? null : onPressed,
      icon: saving
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.save_outlined, size: 18),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}
