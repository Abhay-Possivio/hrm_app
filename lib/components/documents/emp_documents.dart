// Port of features/admin/documents/EmployeeDocumentsTab.tsx: the employee
// profile's Documents tab (passport, visa, Emirates ID ... with expiry dates
// and scans) for HR and admins. ExpiryBadge is shared with the Documents page
// and My Documents.

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/document_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const red50 = Color(0xFFFEF2F2);
  static const red100 = Color(0xFFFEE2E2);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber800 = Color(0xFF92400E);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald800 = Color(0xFF065F46);
}

const _maxFile = 5 * 1024 * 1024;

/// "Expires in 12 days" / "Expired 3 days ago" / "Valid · 31 Dec 2027" / "No expiry".
class ExpiryBadge extends StatelessWidget {
  const ExpiryBadge({super.key, required this.doc});

  final EmployeeDocument doc;

  @override
  Widget build(BuildContext context) {
    final left = doc.daysLeft;
    if (left == null) return const Text('No expiry', style: TextStyle(fontSize: 12, color: _K.gray400));
    final (label, bg, fg) = left < 0
        ? ('Expired ${-left} days ago', _K.red100, _K.red700)
        : left == 0
            ? ('Expires today', _K.red100, _K.red700)
            : left <= 60
                ? ('Expires in $left days', _K.amber100, _K.amber800)
                : ('Valid · ${fmtDay(doc.expiryDate)}', _K.emerald100, _K.emerald800);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// "Passport  P1234567" in one line, the number in monospace.
class DocumentTitle extends StatelessWidget {
  const DocumentTitle({super.key, required this.doc});

  final EmployeeDocument doc;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: doc.label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.gray900),
        children: [
          if (doc.number.isNotEmpty)
            TextSpan(
              text: '  ${doc.number}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, fontFamily: 'monospace', color: _K.gray500),
            ),
        ],
      ),
    );
  }
}

class EmployeeDocumentsTab extends StatefulWidget {
  const EmployeeDocumentsTab({super.key, required this.employeeId});

  final int employeeId;

  @override
  State<EmployeeDocumentsTab> createState() => _EmployeeDocumentsTabState();
}

class _EmployeeDocumentsTabState extends State<EmployeeDocumentsTab> {
  List<EmployeeDocument> _docs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final docs = await documentService.list(widget.employeeId);
      if (mounted) setState(() => _docs = docs);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load documents'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit(EmployeeDocument? doc) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => _DocumentSheet(employeeId: widget.employeeId, doc: doc),
    );
    if (saved == true) _load();
  }

  Future<void> _remove(EmployeeDocument d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete document?'),
        content: Text('Delete this ${d.typeLabel.toLowerCase()} and its file? This cannot be undone.'),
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
    if (ok != true) return;
    try {
      await documentService.remove(d.id);
      _load();
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not delete'), error: true);
    }
  }

  Future<void> _download(EmployeeDocument d) async {
    try {
      await documentService.download(d);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Reminders go to HR and the employee 60, 30 and 7 days before a document expires.',
          style: TextStyle(fontSize: 13, color: _K.gray600),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _K.indigo600,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _edit(null),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add document', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 12),
        if (_docs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(_loading ? 'Loading...' : 'No documents yet.',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: _K.gray400)),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _K.gray100),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _docs.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: _K.gray100),
                  _row(_docs[i]),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(EmployeeDocument d) {
    final details = [
      if (d.title.isNotEmpty) d.typeLabel,
      'Issued ${fmtDay(d.issueDate)}',
      'Expires ${fmtDay(d.expiryDate)}',
      if (!d.visibleToEmployee) 'hidden from the employee',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.description_outlined, size: 20, color: _K.indigo500),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DocumentTitle(doc: d),
                const SizedBox(height: 2),
                Text(details, style: const TextStyle(fontSize: 12, color: _K.gray500)),
                const SizedBox(height: 6),
                ExpiryBadge(doc: d),
              ],
            ),
          ),
          if (d.hasFile)
            IconButton(
              tooltip: 'Download ${d.typeLabel}',
              onPressed: () => _download(d),
              icon: const Icon(Icons.download_outlined, size: 20, color: _K.gray500),
            ),
          IconButton(
            tooltip: 'Edit ${d.typeLabel}',
            onPressed: () => _edit(d),
            icon: const Icon(Icons.edit_outlined, size: 20, color: _K.gray500),
          ),
          IconButton(
            tooltip: 'Delete ${d.typeLabel}',
            style: IconButton.styleFrom(hoverColor: _K.red50),
            onPressed: () => _remove(d),
            icon: const Icon(Icons.delete_outline, size: 20, color: _K.gray400),
          ),
        ],
      ),
    );
  }
}

/// Add / edit one document. Pops true when saved.
class _DocumentSheet extends StatefulWidget {
  const _DocumentSheet({required this.employeeId, required this.doc});

  final int employeeId;
  final EmployeeDocument? doc;

  @override
  State<_DocumentSheet> createState() => _DocumentSheetState();
}

class _DocumentSheetState extends State<_DocumentSheet> {
  late String _type = widget.doc?.docType.isNotEmpty == true ? widget.doc!.docType : 'PASSPORT';
  late final _title = TextEditingController(text: widget.doc?.title ?? '');
  late final _number = TextEditingController(text: widget.doc?.number ?? '');
  late String _issue = widget.doc?.issueDate ?? '';
  late String _expiry = widget.doc?.expiryDate ?? '';
  late bool _visible = widget.doc?.visibleToEmployee ?? true;
  PlatformFile? _file;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
    );
    final f = result?.files.single;
    if (f == null || !mounted) return;
    if (f.size > _maxFile) {
      showToast(context, 'The file is too large (5 MB at most)', error: true);
      return;
    }
    setState(() => _file = f);
  }

  Future<void> _save() async {
    if (_issue.isNotEmpty && _expiry.isNotEmpty && _expiry.compareTo(_issue) < 0) {
      showToast(context, 'The expiry date is before the issue date.', error: true);
      return;
    }
    setState(() => _saving = true);
    final input = DocumentInput(
      docType: _type,
      title: _title.text.trim(),
      number: _number.text.trim(),
      issueDate: _issue,
      expiryDate: _expiry,
      note: widget.doc?.note ?? '',
      visibleToEmployee: _visible,
      filePath: _file?.path,
      fileName: _file?.name,
    );
    try {
      final doc = widget.doc;
      if (doc != null) {
        await documentService.update(doc.id, input);
      } else {
        await documentService.create(widget.employeeId, input);
      }
      if (!mounted) return;
      showToast(context, 'Document saved');
      Navigator.pop(context, true);
    } catch (e) {
      // No answer at all with a file attached: the web server refused the upload size before the app saw it.
      final noReply = _file != null && e is DioException && e.response == null &&
          e.type != DioExceptionType.connectionError && e.type != DioExceptionType.connectionTimeout;
      if (mounted) {
        showToast(
          context,
          noReply
              ? 'The server refused the file (it may be too large). Try a smaller scan, or ask support to raise the upload limit.'
              : apiError(e, 'Could not save the document'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.doc != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(editing ? 'Edit document' : 'Add document',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _K.gray900)),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: _K.gray500),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                children: [
                  LabeledSelect<String>(
                    label: 'Type',
                    value: _type,
                    options: docTypes,
                    onChanged: (v) => setState(() => _type = v ?? _type),
                  ),
                  const SizedBox(height: 12),
                  LabeledTextField(label: 'Number', controller: _number, maxLength: 60, monospace: true),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DateField(label: 'Issue date', value: _issue, onChanged: (v) => setState(() => _issue = v)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DateField(
                          label: 'Expiry date',
                          value: _expiry,
                          min: _issue.isEmpty ? null : _issue,
                          onChanged: (v) => setState(() => _expiry = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LabeledTextField(
                    label: 'Title (optional)',
                    controller: _title,
                    maxLength: 100,
                    hint: 'e.g. Indian passport',
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    label: 'Scan (PDF, PNG or JPG, up to 5 MB)'
                        '${widget.doc?.hasFile == true ? ' — leave empty to keep the current file' : ''}',
                    child: Row(
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _K.indigo50,
                            foregroundColor: _K.indigo700,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: _pickFile,
                          icon: const Icon(Icons.attach_file, size: 16),
                          label: const Text('Choose file', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _file?.name ?? (widget.doc?.hasFile == true ? widget.doc!.fileName : 'No file chosen'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: _K.gray700),
                          ),
                        ),
                        if (_file != null)
                          IconButton(
                            tooltip: 'Remove the chosen file',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _file = null),
                            icon: const Icon(Icons.close, size: 16, color: _K.gray400),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: _visible,
                    onChanged: (v) => setState(() => _visible = v ?? true),
                    activeColor: _K.indigo600,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('The employee can see it in their portal',
                        style: TextStyle(fontSize: 14, color: _K.gray700)),
                  ),
                  const Text(
                    'The number is stored encrypted. Files are kept private and only HR, admins and the employee can download them.',
                    style: TextStyle(fontSize: 12, color: _K.gray500),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: _K.gray600),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _K.indigo600,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Save', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
