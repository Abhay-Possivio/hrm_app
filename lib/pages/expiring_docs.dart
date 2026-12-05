// Port of features/admin/documents/ExpiringDocumentsPage.tsx (/admin/documents,
// People › Documents): everything expired or expiring soon across your
// employees. Documents are added on each employee's Documents tab.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hrm_app/components/documents/emp_documents.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/document_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray600 = Color(0xFF4B5563);
  static const gray900 = Color(0xFF111827);
  static const indigo500 = Color(0xFF6366F1);
}

const _ranges = <(int, String)>[
  (0, 'Expired only'),
  (30, 'Expired or within 30 days'),
  (60, 'Expired or within 60 days'),
  (90, 'Expired or within 90 days'),
  (180, 'Expired or within 6 months'),
];

class ExpiringDocumentsPage extends StatefulWidget {
  const ExpiringDocumentsPage({super.key});

  @override
  State<ExpiringDocumentsPage> createState() => _ExpiringDocumentsPageState();
}

class _ExpiringDocumentsPageState extends State<ExpiringDocumentsPage> {
  List<EmployeeDocument> _rows = const [];
  int _days = 60;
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
      final rows = await documentService.expiring(days: _days);
      if (mounted && id == _loadId) setState(() => _rows = rows);
    } catch (e) {
      if (mounted && id == _loadId) showToast(context, apiError(e, 'Could not load documents'), error: true);
    } finally {
      if (mounted && id == _loadId) setState(() => _loading = false);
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
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(constraints.maxWidth >= 640 ? 24 : 16),
          children: [
            const Row(
              children: [
                Icon(Icons.assignment_late_outlined, size: 26, color: _K.indigo500),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Expiring documents',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: _K.gray900)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              "Passports, visas, Emirates IDs, labour cards and insurance to renew. Add documents on each employee's Documents tab.",
              style: TextStyle(fontSize: 13, color: _K.gray500),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _K.gray100),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LabeledSelect<int>(
                          label: 'Show',
                          value: _days,
                          options: _ranges,
                          onChanged: (v) {
                            if (v == null || v == _days) return;
                            setState(() => _days = v);
                            _load();
                          },
                        ),
                        const SizedBox(height: 8),
                        Text('${_rows.length} document${_rows.length == 1 ? '' : 's'}',
                            style: const TextStyle(fontSize: 13, color: _K.gray600)),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: _K.gray100),
                  if (_loading && _rows.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
                  if (_rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
                      child: Text(
                        _loading ? 'Loading...' : 'Nothing expiring. All documents are valid.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: _K.gray400),
                      ),
                    )
                  else
                    for (var i = 0; i < _rows.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _K.gray100),
                      _row(_rows[i]),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(EmployeeDocument d) {
    return InkWell(
      onTap: () => context.go('/admin/employees/${d.employeeId}?tab=documents'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.employeeName,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.gray900)),
                  Text('#${d.employeeCode}',
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: _K.gray500)),
                  const SizedBox(height: 6),
                  DocumentTitle(doc: d),
                  const SizedBox(height: 6),
                  ExpiryBadge(doc: d),
                ],
              ),
            ),
            if (d.hasFile)
              IconButton(
                tooltip: 'Download',
                onPressed: () => _download(d),
                icon: const Icon(Icons.download_outlined, size: 20, color: _K.gray500),
              ),
          ],
        ),
      ),
    );
  }
}
