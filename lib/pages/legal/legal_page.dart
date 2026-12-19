// Port of pages/legal/LegalLayout.tsx: the public Privacy Policy (/privacy)
// and Terms of Service (/terms) pages. No sign-in needed.
//
// Header with the two documents and Sign in, the title and "Last updated",
// an "On this page" list that jumps to each section, the numbered sections,
// and a contact line. Email addresses are copied when tapped (the app has no
// mail-link package); the web's "Print or save as PDF" button is left out.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/pages/legal/legal_content.dart';
import 'package:hrm_app/utils/toast.dart';

const _bg = Color(0xFFF6F2FC);
const _brandDeep = Color(0xFF4E2F68);
const _brand = Color(0xFF6A3FC2);
const _gray100 = Color(0xFFF3F4F6);
const _gray200 = Color(0xFFE5E7EB);
const _gray500 = Color(0xFF6B7280);
const _gray700 = Color(0xFF374151);
const _gray900 = Color(0xFF111827);

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) => const LegalPage(doc: privacyPolicy);
}

class TermsOfServicePage extends StatelessWidget {
  const TermsOfServicePage({super.key});

  @override
  Widget build(BuildContext context) => const LegalPage(doc: termsOfService);
}

class LegalPage extends StatefulWidget {
  const LegalPage({super.key, required this.doc});

  final LegalDoc doc;

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  late final _keys = [for (final _ in widget.doc.sections) GlobalKey()];

  void _jumpTo(int i) {
    final ctx = _keys[i].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  Future<void> _copyEmail(String email) async {
    await Clipboard.setData(ClipboardData(text: email));
    if (mounted) showToast(context, '$email copied');
  }

  /// Text with bold runs, tappable emails and links to the other document.
  Widget _rich(List<LegalSpan> spans, TextStyle base) {
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final s in spans)
            if (s.email != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: () => _copyEmail(s.email!),
                  child: Text(s.text, style: base.copyWith(color: _brand, decoration: TextDecoration.underline)),
                ),
              )
            else if (s.route != null)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: () => context.go(s.route!),
                  child: Text(s.text, style: base.copyWith(color: _brand, decoration: TextDecoration.underline)),
                ),
              )
            else
              TextSpan(
                text: s.text,
                style: s.bold ? const TextStyle(fontWeight: FontWeight.w600, color: _gray900) : null,
              ),
        ],
      ),
    );
  }

  List<Widget> _blocks(List<LegalBlock> blocks) {
    const body = TextStyle(fontSize: 13.5, height: 1.55, color: _gray700);
    return [
      for (final b in blocks)
        switch (b.kind) {
          LegalBlockKind.heading => Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: _rich(b.spans, const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: _gray900)),
            ),
          LegalBlockKind.paragraph => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _rich(b.spans, body),
            ),
          LegalBlockKind.list => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in b.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 8, left: 4, right: 9),
                            child: CircleAvatar(radius: 2.5, backgroundColor: _gray500),
                          ),
                          Expanded(child: _rich(item, body)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final signedIn = Provider.of<AuthStore>(context, listen: false).user != null;
    final isPrivacy = doc.otherRoute == '/terms';

    Widget navLink(String label, String route, {bool current = false}) => TextButton(
          style: TextButton.styleFrom(
            foregroundColor: current ? _brandDeep : _gray500,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: TextStyle(fontSize: 13, fontWeight: current ? FontWeight.w700 : FontWeight.w500),
          ),
          onPressed: current ? null : () => context.go(route),
          child: Text(label),
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: _gray200)),
                ),
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                child: Row(
                  children: [
                    Image.asset('assets/logoname.png', height: 24, semanticLabel: Legal.brand),
                    const Spacer(),
                    navLink('Privacy', '/privacy', current: isPrivacy),
                    navLink('Terms', '/terms', current: !isPrivacy),
                    const SizedBox(width: 4),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _brandDeep,
                        side: const BorderSide(color: _gray200),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => context.go(signedIn ? '/' : '/login'),
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: Text(signedIn ? 'Back' : 'Sign in', style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),

              // Document
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _brandDeep.withValues(alpha: 0.08)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(doc.title,
                                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: _gray900)),
                            ),
                            const SizedBox(height: 2),
                            Text('Last updated: ${doc.updated}', style: const TextStyle(fontSize: 12, color: _gray500)),
                            const SizedBox(height: 12),
                            ..._blocks(doc.intro),

                            // On this page
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: _bg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Theme(
                                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                                child: ExpansionTile(
                                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                                  title: const Text('On this page',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _brandDeep)),
                                  childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                                  children: [
                                    for (final (i, s) in doc.sections.indexed)
                                      ListTile(
                                        dense: true,
                                        visualDensity: VisualDensity.compact,
                                        title: Text('${i + 1}. ${s.title}',
                                            style: const TextStyle(fontSize: 12.5, color: _gray700)),
                                        onTap: () => _jumpTo(i),
                                      ),
                                  ],
                                ),
                              ),
                            ),

                            for (final (i, s) in doc.sections.indexed)
                              Padding(
                                key: _keys[i],
                                padding: const EdgeInsets.only(top: 6, bottom: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        '${i + 1}. ${s.title}',
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _gray900),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ..._blocks(s.blocks),
                                  ],
                                ),
                              ),

                            const Divider(height: 22, color: _gray100),
                            _rich(
                              [
                                const LegalSpan('Questions about this document? Contact us at '),
                                const LegalSpan(Legal.contactEmail, email: Legal.contactEmail),
                                const LegalSpan('. See also our '),
                                LegalSpan(doc.otherLabel, route: doc.otherRoute),
                                const LegalSpan('.'),
                              ],
                              const TextStyle(fontSize: 12.5, height: 1.5, color: _gray500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}