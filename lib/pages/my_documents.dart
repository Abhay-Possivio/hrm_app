// Port of features/employee/documents/MyDocumentsPage.tsx (/portal/documents):
// the documents HR keeps for the employee, with their expiry dates.

import 'package:flutter/material.dart';

import 'package:hrm_app/components/documents/emp_documents.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/document_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray900 = Color(0xFF111827);
  static const indigo500 = Color(0xFF6366F1);
}

class MyDocumentsPage extends StatefulWidget {
  const MyDocumentsPage({super.key});

  @override
  State<MyDocumentsPage> createState() => _MyDocumentsPageState();
}

class _MyDocumentsPageState extends State<MyDocumentsPage> {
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
      final docs = await documentService.mine();
      if (mounted) setState(() => _docs = docs);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load documents'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(EmployeeDocument d) async {
    try {
      await documentService.downloadMine(d);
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
                Icon(Icons.description_outlined, size: 26, color: _K.indigo500),
                SizedBox(width: 10),
                Expanded(
                  child: Text('My Documents',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: _K.gray900)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Documents HR keeps for you. Renew them before they expire and give HR the new copy.',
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
                  if (_docs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(_loading ? 'Loading...' : 'No documents yet.',
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: _K.gray400)),
                    )
                  else
                    for (var i = 0; i < _docs.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _K.gray100),
                      _row(_docs[i]),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DocumentTitle(doc: d),
                const SizedBox(height: 2),
                Text('Issued ${fmtDay(d.issueDate)} · Expires ${fmtDay(d.expiryDate)}',
                    style: const TextStyle(fontSize: 12, color: _K.gray500)),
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
        ],
      ),
    );
  }
}
