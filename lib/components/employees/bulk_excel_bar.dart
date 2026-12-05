// Port of features/admin/employees/bulk/BulkExcelBar.tsx: the "Bulk import via
// Excel" option on each bulk page. Closed, it is one line; opened, it explains
// the three steps (download, edit, upload) and shows the two buttons.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

const _what = {
  'profile': 'names, designations, branches, departments, employment type, gender and dates',
  'login': 'login emails and phone numbers',
  'edit': 'profile and login details',
  'shifts': 'shift assignments',
  'mobile': 'mobile punch access, work locations and live location',
  'salary': 'salaries',
};

const _tip = {
  'profile': 'Branch and department must be typed exactly as they are named here.',
  'login': "A new email also creates the employee's portal login (first password: their employee ID).",
  'edit': 'Branch and department must match their names here; a new email creates the portal login.',
  'shifts': 'Fill New shift (the template name) and From only for the people who change shift.',
  'mobile': 'Use On/Off, Work locations or Anywhere, and separate several location names with ;',
  'salary': 'Fill Effective from (YYYY-MM-DD) and the new amounts for the people who change. Payout month is optional.',
};

class BulkExcelBar extends StatefulWidget {
  const BulkExcelBar({super.key, required this.kind, this.onDone});

  /// profile, login, edit, shifts, mobile or salary.
  final String kind;
  final VoidCallback? onDone;

  @override
  State<BulkExcelBar> createState() => _BulkExcelBarState();
}

class _BulkExcelBarState extends State<BulkExcelBar> {
  bool _open = false;

  String get _kind => widget.kind;

  Future<void> _template() =>
      _kind == 'salary' ? payrollService.downloadRevisionTemplate() : payrollService.downloadBulkSheet(_kind);

  Future<void> _download() async {
    try {
      await _template();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
    }
  }

  Future<void> _upload() async {
    await showImportSheet(
      context,
      title: 'Upload your Excel file',
      help: const [
        'Choose the template you filled in. Only the changed details are saved; empty cells keep their current value.',
      ],
      onTemplate: _template,
      onUpload: (path, name) async {
        if (_kind == 'salary') {
          final (created, pending) = await payrollService.importRevisions(path, name);
          widget.onDone?.call();
          return pending ? '$created salary changes waiting for approval' : '$created salaries updated';
        }
        final n = await payrollService.uploadBulkSheet(_kind, path, name);
        widget.onDone?.call();
        return n > 0 ? '$n employee${n == 1 ? '' : 's'} updated' : 'No changes found in the file';
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final what = _what[_kind] ?? 'details';
    if (!_open) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: PayColors.emerald50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PayColors.emerald300),
        ),
        child: Row(
          children: [
            const Icon(Icons.grid_on_rounded, size: 20, color: PayColors.emerald600),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Bulk import via Excel',
                      style: TextStyle(fontWeight: FontWeight.w700, color: PayColors.gray900),
                    ),
                    TextSpan(text: ' — prefer a spreadsheet? Update $what for many employees in Excel instead.'),
                  ],
                ),
                style: const TextStyle(fontSize: 13, color: PayColors.gray700),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: PayColors.emerald700,
                side: const BorderSide(color: PayColors.emerald300),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => setState(() => _open = true),
              child: const Text('Use Excel', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
    }

    const step = TextStyle(fontSize: 13, color: PayColors.gray600);
    const bold = TextStyle(fontWeight: FontWeight.w700, color: PayColors.gray900);
    return PayCard(
      border: PayColors.emerald300,
      children: [
        Row(
          children: [
            const Icon(Icons.grid_on_rounded, size: 20, color: PayColors.emerald600),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Bulk import via Excel',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PayColors.gray900)),
            ),
            IconButton(
              tooltip: 'Close Excel import',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _open = false),
              icon: const Icon(Icons.close, size: 18, color: PayColors.gray400),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text.rich(TextSpan(children: [
          const TextSpan(text: '1. Download the template', style: bold),
          TextSpan(text: ': it lists your employees with their current $what.'),
        ]), style: step),
        const SizedBox(height: 4),
        const Text.rich(TextSpan(children: [
          TextSpan(text: '2. Edit it in Excel', style: bold),
          TextSpan(text: ': change what you need and fill the empty cells. Cells you leave empty keep their current value.'),
        ]), style: step),
        const SizedBox(height: 4),
        const Text.rich(TextSpan(children: [
          TextSpan(text: '3. Upload it', style: bold),
          TextSpan(
              text: ': rows are matched by Employee ID. If any row has a problem, nothing is saved and the rows to fix are listed.'),
        ]), style: step),
        const SizedBox(height: 6),
        Text(_tip[_kind] ?? '', style: const TextStyle(fontSize: 12, color: PayColors.gray500)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            payButton('Download template', icon: Icons.download_outlined, outlined: true, onPressed: _download),
            payButton('Upload Excel', icon: Icons.upload_outlined, color: PayColors.emerald600, onPressed: _upload),
          ],
        ),
      ],
    );
  }
}
