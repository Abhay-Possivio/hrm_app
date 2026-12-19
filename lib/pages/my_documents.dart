// Port of features/employee/documents/MyDocumentsPage.tsx (/portal/documents):
// the documents HR keeps for the employee, with their expiry dates.
//
// Compact layout:
//   Header (one line): icon · My Documents · subtitle
//   One card: a row per document (title · issued / expires · expiry badge | download)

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
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo600 = Color(0xFF4F46E5);
}

const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);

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
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(wide ? 20 : 12),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: _K.indigo50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _K.indigo100),
                            ),
                            child: const Icon(Icons.description_outlined, size: 18, color: _K.indigo600),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text('My Documents',
                                      style: TextStyle(
                                          fontSize: wide ? 19 : 17,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                          color: _K.gray900)),
                                ),
                                const Text(
                                  'Documents HR keeps for you. Renew them before they expire and give HR the new copy.',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: _K.gray500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _K.gray100),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                              child: Text.rich(TextSpan(
                                text: 'Documents',
                                style: const TextStyle(
                                    fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900),
                                children: [
                                  if (_docs.isNotEmpty)
                                    TextSpan(
                                        text: '  ${_docs.length}',
                                        style: const TextStyle(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: _K.gray400)),
                                ],
                              )),
                            ),
                            if (_loading)
                              const LinearProgressIndicator(
                                  minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50)
                            else
                              _divider,
                            if (_docs.isEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                                child: Row(
                                  children: [
                                    const Icon(Icons.folder_open_outlined, size: 16, color: _K.gray400),
                                    const SizedBox(width: 8),
                                    Text(_loading ? 'Loading...' : 'No documents yet.',
                                        style: const TextStyle(fontSize: 12.5, color: _K.gray500)),
                                  ],
                                ),
                              )
                            else
                              for (var i = 0; i < _docs.length; i++) ...[
                                if (i > 0) _divider,
                                _row(_docs[i], wide),
                              ],
                          ],
                        ),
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

  Widget _row(EmployeeDocument d, bool wide) {
    final dates = Text('Issued ${fmtDay(d.issueDate)} · Expires ${fmtDay(d.expiryDate)}',
        style: const TextStyle(fontSize: 11.5, color: _K.gray500));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 6, 9),
      child: Row(
        children: [
          Expanded(
            child: wide
                ? Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [DocumentTitle(doc: d), dates],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ExpiryBadge(doc: d),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DocumentTitle(doc: d),
                      dates,
                      const SizedBox(height: 4),
                      ExpiryBadge(doc: d),
                    ],
                  ),
          ),
          if (d.hasFile)
            IconButton(
              tooltip: 'Download ${d.typeLabel}',
              onPressed: () => _download(d),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.download_outlined, size: 18, color: _K.gray500),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
