// Pieces shared by the HR payroll pages: the section tabs (PayrollNav.tsx),
// the run status steps (RunStepper.tsx), the employee search
// (EmployeePicker.tsx), the Excel import sheet (ImportModal.tsx), a page
// header, cards, status badges and a one-line text prompt.

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/app/session.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/employee_service.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class PayColors {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray800 = Color(0xFF1F2937);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo200 = Color(0xFFC7D2FE);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const indigo800 = Color(0xFF3730A3);
  static const indigo900 = Color(0xFF312E81);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const emerald800 = Color(0xFF065F46);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
  static const amber800 = Color(0xFF92400E);
  static const amber900 = Color(0xFF78350F);
  static const red50 = Color(0xFFFEF2F2);
  static const red100 = Color(0xFFFEE2E2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const red800 = Color(0xFF991B1B);
  static const violet100 = Color(0xFFEDE9FE);
  static const violet600 = Color(0xFF7C3AED);
  static const violet700 = Color(0xFF6D28D9);
}

/// Page padding: 24 on tablets, 16 on phones.
double pagePadding(double width) => width >= 640 ? 24 : 16;

// ── Section tabs ────────────────────────────────────────────────────────────

const payrollTabs = <(String, String)>[
  ('/admin/payroll', 'Payroll runs'),
  ('/admin/payroll/requests', 'Requests'),
  ('/admin/payroll/revisions', 'Salary changes'),
  ('/admin/payroll/loans', 'Loans & advances'),
  ('/admin/payroll/settlements', 'Final settlements'),
  ('/admin/payroll/gratuity', 'Gratuity'),
  ('/admin/payroll/reports', 'Reports'),
];

/// Tabs shared by the payroll pages (scroll sideways on a phone), with Settings.
class PayrollNav extends StatelessWidget {
  const PayrollNav({super.key, required this.current});

  /// The path of the page showing it.
  final String current;

  @override
  Widget build(BuildContext context) {
    final suspended = context.select<AuthStore, bool>((s) => s.user?.payrollSuspended ?? false);
    final tabs = Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PayColors.gray200))),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (path, label) in payrollTabs)
                    InkWell(
                      onTap: path == current ? null : () => context.go(path),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: path == current ? PayColors.indigo600 : Colors.transparent, width: 2),
                          ),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: path == current ? PayColors.indigo700 : PayColors.gray500,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Payroll settings',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: PayColors.gray200),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => context.go('/admin/payroll/settings'),
            icon: const Icon(Icons.tune_rounded, size: 18, color: PayColors.gray700),
          ),
        ],
      ),
    );
    if (!suspended) return tabs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PayrollSuspendedNote(
          title: 'Payroll is suspended.',
          text: 'You can view and download everything, but changes are paused until your provider resumes it. '
              'Your data and settings are kept.',
        ),
        const SizedBox(height: 10),
        tabs,
      ],
    );
  }
}

/// Amber note shown while the provider has paused payroll for the company.
class PayrollSuspendedNote extends StatelessWidget {
  const PayrollSuspendedNote({super.key, this.title, required this.text});

  final String? title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PayColors.amber50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PayColors.amber200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.pause_circle_outline_rounded, size: 20, color: PayColors.amber700),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 13, height: 1.45, color: PayColors.amber800),
                children: [
                  if (title != null) TextSpan(text: '$title ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Page header and cards ───────────────────────────────────────────────────

class PayPageHeader extends StatelessWidget {
  const PayPageHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.onBack,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (onBack != null) ...[
              IconButton(
                tooltip: 'Back',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: PayColors.gray200),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, color: PayColors.gray600),
              ),
              const SizedBox(width: 10),
            ] else ...[
              Icon(icon, size: 26, color: PayColors.indigo500),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: PayColors.gray900)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(fontSize: 13, color: PayColors.gray500)),
        if (action != null) ...[
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: action),
        ],
      ],
    );
  }
}

/// White rounded card.
class PayCard extends StatelessWidget {
  const PayCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.border = PayColors.gray100,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final Color color;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// A list of rows with thin dividers, or [empty] when there are none.
class DividedList extends StatelessWidget {
  const DividedList({super.key, required this.children, this.empty = 'Nothing here.'});

  final List<Widget> children;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
        child: Text(empty, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: PayColors.gray400)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: PayColors.gray100),
          children[i],
        ],
      ],
    );
  }
}

class PayBadge extends StatelessWidget {
  const PayBadge(this.label, this.bg, this.fg, {super.key});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// Status → (label, background, text)
const payStatus = <String, (String, Color, Color)>{
  'PENDING': ('Pending', PayColors.amber100, PayColors.amber800),
  'APPROVED': ('Approved, to be paid', PayColors.indigo100, PayColors.indigo800),
  'PAID': ('Paid', PayColors.emerald100, PayColors.emerald800),
  'REJECTED': ('Rejected', PayColors.red100, PayColors.red700),
  'CANCELLED': ('Cancelled', PayColors.gray100, PayColors.gray600),
  'HELD': ('Held', PayColors.amber100, PayColors.amber800),
  'RELEASE_PENDING': ('To be released', PayColors.indigo100, PayColors.indigo800),
  'RELEASED': ('Released', PayColors.emerald100, PayColors.emerald800),
  'APPLIED': ('Applied', PayColors.emerald100, PayColors.emerald800),
  'ACTIVE': ('Active', PayColors.emerald100, PayColors.emerald800),
  'PAUSED': ('Paused', PayColors.amber100, PayColors.amber800),
  'CLOSED': ('Closed', PayColors.gray100, PayColors.gray600),
  'DRAFT': ('Draft', PayColors.gray100, PayColors.gray700),
};

Widget statusBadge(String status, {String? label}) {
  final (text, bg, fg) = payStatus[status] ?? (status, PayColors.gray100, PayColors.gray600);
  return PayBadge(label ?? text, bg, fg);
}

/// Small filled or outlined action button.
Widget payButton(
  String label, {
  required VoidCallback? onPressed,
  IconData? icon,
  Color? color,
  bool outlined = false,
  bool busy = false,
  Color? foreground,
}) {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const padding = EdgeInsets.symmetric(horizontal: 14, vertical: 11);
  final child = Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (busy)
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: outlined ? PayColors.gray500 : Colors.white),
        )
      else if (icon != null)
        Icon(icon, size: 17),
      if (busy || icon != null) const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
  if (outlined) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: foreground ?? PayColors.gray700,
        side: const BorderSide(color: PayColors.gray200),
        padding: padding,
        shape: shape,
      ),
      onPressed: busy ? null : onPressed,
      child: child,
    );
  }
  return FilledButton(
    style: FilledButton.styleFrom(backgroundColor: color ?? PayColors.indigo600, padding: padding, shape: shape),
    onPressed: busy ? null : onPressed,
    child: child,
  );
}

/// Yes / no question. Returns true when confirmed.
Future<bool> confirmDialog(
  BuildContext context,
  String message, {
  String title = 'Are you sure?',
  String confirm = 'OK',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? PayColors.red600 : PayColors.indigo600),
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true;
}

/// One line of text (the web's window.prompt). Null when cancelled.
Future<String?> promptText(BuildContext context, String title, {String hint = '', String confirm = 'OK'}) async {
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 17)),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 255,
        decoration: fieldDecoration(hint: hint).copyWith(counterText: ''),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PayColors.indigo600),
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  final text = controller.text.trim();
  controller.dispose();
  return ok == true ? text : null;
}

/// A bottom sheet with a title, scrollable body and actions at the bottom.
Future<T?> showPaySheet<T>(BuildContext context, {required String title, required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: PayColors.gray500),
                  ),
                ],
              ),
            ),
            Flexible(child: builder(context)),
          ],
        ),
      ),
    ),
  );
}

/// Cancel + main button row for the bottom of a sheet.
class SheetActions extends StatelessWidget {
  const SheetActions({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: PayColors.gray600),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Flexible(child: payButton(label, onPressed: onPressed, busy: busy, color: color)),
          ],
        ),
      ),
    );
  }
}

// ── Run status steps ────────────────────────────────────────────────────────

const _steps = [('DRAFT', 'Draft'), ('CALCULATED', 'Review'), ('APPROVED', 'Approved'), ('PAID', 'Paid')];

/// Where a payroll run is: Draft → Review → Approved → Paid.
class RunStepper extends StatelessWidget {
  const RunStepper({super.key, required this.status, this.compact = false});

  final String status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final current = _steps.indexWhere((s) => s.$1 == status);
    final paid = status == 'PAID';
    final size = compact ? 20.0 : 26.0;
    return Semantics(
      label: 'Status: ${current >= 0 ? _steps[current].$2 : status}',
      child: Row(
        children: [
          for (var i = 0; i < _steps.length; i++) ...[
            Builder(builder: (context) {
              final done = i < current || paid;
              final active = i == current && !paid;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: size,
                    height: size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? PayColors.emerald500 : (active ? PayColors.indigo600 : PayColors.gray100),
                      border: active ? Border.all(color: PayColors.indigo100, width: 3) : null,
                    ),
                    child: done
                        ? const Icon(Icons.check, size: 12, color: Colors.white)
                        : Text('${i + 1}',
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.w700, color: active ? Colors.white : PayColors.gray400)),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _steps[i].$2,
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w600,
                      color: active ? PayColors.indigo700 : (done ? PayColors.emerald700 : PayColors.gray400),
                    ),
                  ),
                ],
              );
            }),
            if (i < _steps.length - 1)
              Expanded(
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  color: (i < current || paid) ? PayColors.emerald300 : PayColors.gray200,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ── Employee search ─────────────────────────────────────────────────────────

/// Search-as-you-type employee chooser (name or code). Shows the chosen one
/// with a button to change it, unless [keepSearching] (then it just reports picks).
class EmployeePicker extends StatefulWidget {
  const EmployeePicker({super.key, required this.value, required this.onChanged, this.keepSearching = false});

  final Employee? value;
  final ValueChanged<Employee?> onChanged;
  final bool keepSearching;

  @override
  State<EmployeePicker> createState() => _EmployeePickerState();
}

class _EmployeePickerState extends State<EmployeePicker> {
  final _q = TextEditingController();
  List<Employee> _matches = const [];
  Timer? _debounce;
  int _searchId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() => _matches = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final id = ++_searchId;
      try {
        final page = await employeeService.fetchEmployees(q: text.trim(), pageSize: 8);
        if (mounted && id == _searchId) setState(() => _matches = page.results);
      } catch (_) {
        if (mounted && id == _searchId) setState(() => _matches = const []);
      }
    });
  }

  void _pick(Employee e) {
    widget.onChanged(e);
    setState(() {
      _matches = const [];
      _q.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    if (v != null && !widget.keepSearching) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(
          color: PayColors.indigo50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PayColors.indigo200),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: v.name,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PayColors.gray900),
                  children: [
                    TextSpan(
                      text: '  #${v.employeeCode}',
                      style: const TextStyle(fontWeight: FontWeight.w400, fontFamily: 'monospace', color: PayColors.gray500),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Change employee',
              onPressed: () => widget.onChanged(null),
              icon: const Icon(Icons.close, size: 18, color: PayColors.gray500),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _q,
          onChanged: _onChanged,
          style: const TextStyle(fontSize: 14, color: PayColors.gray900),
          decoration: fieldDecoration(
            hint: 'Type a name or code...',
            prefixIcon: const Icon(Icons.search, size: 18, color: PayColors.gray400),
          ),
        ),
        if (_matches.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PayColors.gray200),
              boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _matches.length,
              separatorBuilder: (context, i) => const Divider(height: 1, color: PayColors.gray100),
              itemBuilder: (context, i) {
                final m = _matches[i];
                return InkWell(
                  onTap: () => _pick(m),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Text.rich(
                      TextSpan(
                        text: m.name,
                        style: const TextStyle(fontSize: 14, color: PayColors.gray900),
                        children: [
                          TextSpan(
                            text: '  #${m.employeeCode} · ${m.branchName}',
                            style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: PayColors.gray500),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ── Excel import ────────────────────────────────────────────────────────────

/// Download the Excel template, fill it, upload it. All rows are checked;
/// nothing is saved if one is wrong. [onUpload] gets (path, name) and returns
/// the success message.
Future<void> showImportSheet(
  BuildContext context, {
  required String title,
  required List<String> help,
  required Future<void> Function() onTemplate,
  required Future<String> Function(String path, String name) onUpload,
}) {
  return showPaySheet<void>(
    context,
    title: title,
    builder: (context) => _ImportBody(help: help, onTemplate: onTemplate, onUpload: onUpload),
  );
}

class _ImportBody extends StatefulWidget {
  const _ImportBody({required this.help, required this.onTemplate, required this.onUpload});

  final List<String> help;
  final Future<void> Function() onTemplate;
  final Future<String> Function(String path, String name) onUpload;

  @override
  State<_ImportBody> createState() => _ImportBodyState();
}

class _ImportBodyState extends State<_ImportBody> {
  PlatformFile? _file;
  List<String> _errors = const [];
  bool _busy = false;

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx', 'csv']);
    final f = r?.files.single;
    if (f != null && mounted) {
      setState(() {
        _file = f;
        _errors = const [];
      });
    }
  }

  Future<void> _send() async {
    final f = _file;
    if (f == null || f.path == null) {
      showToast(context, 'Choose the filled file', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _errors = const [];
    });
    try {
      final message = await widget.onUpload(f.path!, f.name);
      if (!mounted) return;
      showToast(context, message);
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errors = importErrors(e));
      showToast(context, apiError(e, 'Upload failed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            children: [
              for (final h in widget.help)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(h, style: const TextStyle(fontSize: 13, color: PayColors.gray600)),
                ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: payButton(
                  'Download Excel template',
                  icon: Icons.download_outlined,
                  outlined: true,
                  onPressed: () => widget.onTemplate().catchError((Object e) {
                    if (context.mounted) showToast(context, apiError(e, 'Download failed'), error: true);
                  }),
                ),
              ),
              const SizedBox(height: 14),
              FieldLabel(
                label: 'Filled file (.xlsx or .csv)',
                child: Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: PayColors.indigo50,
                        foregroundColor: PayColors.indigo700,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _pick,
                      icon: const Icon(Icons.attach_file, size: 16),
                      label: const Text('Choose file', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_file?.name ?? 'No file chosen',
                          overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: PayColors.gray700)),
                    ),
                  ],
                ),
              ),
              if (_errors.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  constraints: const BoxConstraints(maxHeight: 200),
                  decoration: BoxDecoration(
                    color: PayColors.red50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PayColors.red200),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, size: 16, color: PayColors.red800),
                            SizedBox(width: 6),
                            Text('Nothing was saved:',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.red800)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        for (final e in _errors) Text(e, style: const TextStyle(fontSize: 13, color: PayColors.red800)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        SheetActions(label: 'Upload', busy: _busy, onPressed: _file == null ? null : _send),
      ],
    );
  }
}
