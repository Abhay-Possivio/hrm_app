// Small form pieces shared by the documents and payroll screens: a labelled
// text field, a dropdown, a date field and a month field (the web's
// <input type="date"> and <input type="month">), all in the same grey style.

import 'package:flutter/material.dart';

class FieldColors {
  static const gray50 = Color(0xFFF9FAFB);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsFull = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// "2026-12-31" from a date.
String dateKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// "2026-12" from a date.
String monthKey(DateTime d) => '${d.year}-${_two(d.month)}';

/// "31 Dec 2026" from "2026-12-31"; [empty] when there is no date.
String fmtDay(String? iso, {String empty = '—'}) {
  final d = iso == null || iso.isEmpty ? null : DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : iso);
  return d == null ? empty : '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "December 2026" from "2026-12".
String fmtMonthKey(String key) {
  final parts = key.split('-');
  if (parts.length < 2) return key;
  final m = int.tryParse(parts[1]) ?? 0;
  return m < 1 || m > 12 ? key : '${_monthsFull[m - 1]} ${parts[0]}';
}

InputDecoration fieldDecoration({String? hint, Widget? suffixIcon, Widget? prefixIcon}) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: FieldColors.gray400),
      isDense: true,
      filled: true,
      fillColor: FieldColors.gray50,
      suffixIcon: suffixIcon,
      prefixIcon: prefixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: FieldColors.gray200),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: FieldColors.gray200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: FieldColors.indigo500),
      ),
    );

/// A small grey label above a field.
class FieldLabel extends StatelessWidget {
  const FieldLabel({super.key, required this.label, required this.child, this.help});

  final String label;
  final Widget child;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FieldColors.gray600)),
        const SizedBox(height: 4),
        child,
        if (help != null) ...[
          const SizedBox(height: 4),
          Text(help!, style: const TextStyle(fontSize: 12, color: FieldColors.gray500)),
        ],
      ],
    );
  }
}

/// Labelled text field.
class LabeledTextField extends StatelessWidget {
  const LabeledTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.maxLength,
    this.keyboardType,
    this.onChanged,
    this.help,
    this.monospace = false,
    this.textCapitalization = TextCapitalization.none,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? help;
  final bool monospace;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      help: help,
      child: TextField(
        controller: controller,
        maxLength: maxLength,
        keyboardType: keyboardType,
        onChanged: onChanged,
        textCapitalization: textCapitalization,
        style: TextStyle(fontSize: 14, color: FieldColors.gray900, fontFamily: monospace ? 'monospace' : null),
        decoration: fieldDecoration(hint: hint).copyWith(counterText: ''),
      ),
    );
  }
}

/// Labelled dropdown of (value, text) pairs.
class LabeledSelect<T> extends StatelessWidget {
  const LabeledSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final known = options.any((o) => o.$1 == value);
    return FieldLabel(
      label: label,
      child: DropdownButtonFormField<T>(
        // Keyed by value so the field follows changes made elsewhere.
        key: ValueKey('$label-$value'),
        value: known ? value : null,
        isExpanded: true,
        hint: hint == null ? null : Text(hint!, style: const TextStyle(fontSize: 14, color: FieldColors.gray400)),
        decoration: fieldDecoration(),
        style: const TextStyle(fontSize: 14, color: FieldColors.gray900),
        items: [
          for (final (v, text) in options)
            DropdownMenuItem<T>(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Date field: shows "31 Dec 2026", picks with the calendar. [value] is yyyy-MM-dd or ''.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.clearable = true,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  /// Earliest date allowed (yyyy-MM-dd).
  final String? min;

  /// Latest date allowed (yyyy-MM-dd).
  final String? max;
  final bool clearable;

  Future<void> _pick(BuildContext context) async {
    final first = (min != null && min!.isNotEmpty ? DateTime.tryParse(min!) : null) ?? DateTime(2000);
    final last = (max != null && max!.isNotEmpty ? DateTime.tryParse(max!) : null) ?? DateTime(2100);
    var initial = DateTime.tryParse(value) ?? DateTime.now();
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) onChanged(dateKey(picked));
  }

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      child: _PickerBox(
        text: value.isEmpty ? 'Choose a date' : fmtDay(value),
        empty: value.isEmpty,
        icon: Icons.calendar_today_outlined,
        onTap: () => _pick(context),
        onClear: clearable && value.isNotEmpty ? () => onChanged('') : null,
      ),
    );
  }
}

/// Month field: shows "December 2026", picks a month. [value] is yyyy-MM or ''.
class MonthField extends StatelessWidget {
  const MonthField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min,
    this.clearable = true,
    this.help,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  /// Earliest month allowed (yyyy-MM).
  final String? min;
  final bool clearable;
  final String? help;

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      help: help,
      child: _PickerBox(
        text: value.isEmpty ? 'Choose a month' : fmtMonthKey(value),
        empty: value.isEmpty,
        icon: Icons.calendar_month_outlined,
        onTap: () async {
          final picked = await showMonthPicker(context, initial: value, min: min);
          if (picked != null) onChanged(picked);
        },
        onClear: clearable && value.isNotEmpty ? () => onChanged('') : null,
      ),
    );
  }
}

class _PickerBox extends StatelessWidget {
  const _PickerBox({required this.text, required this.empty, required this.icon, required this.onTap, this.onClear});

  final String text;
  final bool empty;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FieldColors.gray50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: FieldColors.gray200),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Row(
            children: [
              Icon(icon, size: 16, color: FieldColors.gray400),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(text,
                      style: TextStyle(fontSize: 14, color: empty ? FieldColors.gray400 : FieldColors.gray900)),
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Clear',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClear,
                  icon: const Icon(Icons.close, size: 16, color: FieldColors.gray400),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// A year with twelve month buttons. Returns yyyy-MM, or null when cancelled.
Future<String?> showMonthPicker(BuildContext context, {String initial = '', String? min}) {
  final now = DateTime.now();
  final start = DateTime.tryParse('$initial-01') ?? now;
  final minDate = min != null && min.isNotEmpty ? DateTime.tryParse('$min-01') : null;
  return showDialog<String>(
    context: context,
    builder: (context) {
      var year = start.year;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          title: Row(
            children: [
              IconButton(
                tooltip: 'Previous year',
                onPressed: () => setState(() => year--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text('$year',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Next year',
                onPressed: () => setState(() => year++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          content: SizedBox(
            width: 300,
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
              children: [
                for (var m = 1; m <= 12; m++)
                  Builder(builder: (context) {
                    final key = '$year-${_two(m)}';
                    final selected = key == initial;
                    final blocked = minDate != null && DateTime(year, m).isBefore(DateTime(minDate.year, minDate.month));
                    return Material(
                      color: selected ? FieldColors.indigo600 : (blocked ? Colors.white : FieldColors.gray50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: selected ? FieldColors.indigo600 : FieldColors.gray200),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: blocked ? null : () => Navigator.pop(context, key),
                        child: Center(
                          child: Text(
                            _months[m - 1],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : (blocked ? FieldColors.gray200 : FieldColors.gray900),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ],
        ),
      );
    },
  );
}
