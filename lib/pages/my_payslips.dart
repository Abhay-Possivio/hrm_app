// Port of features/employee/payslips/MyPayslipsPage.tsx (/portal/payslips):
// the employee's published payslips, each as a PDF to save or share.
//
// Compact layout:
//   Header (one line): icon · My Payslips · subtitle
//   One card: a row per month (month · gross / deductions | net | PDF)
//             wide screens get Gross / Deductions / Net columns

import 'package:flutter/material.dart';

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
  static const gray900 = Color(0xFF111827);
  static const indigo50 = Color(0xFFEEF2FF);
  static const indigo100 = Color(0xFFE0E7FF);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
}

const _tabular = [FontFeature.tabularFigures()];
const _divider = Divider(height: 1, thickness: 1, color: _K.gray100);
const _head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _K.gray500);

class MyPayslipsPage extends StatefulWidget {
  const MyPayslipsPage({super.key});

  @override
  State<MyPayslipsPage> createState() => _MyPayslipsPageState();
}

class _MyPayslipsPageState extends State<MyPayslipsPage> {
  List<MyPayslip> _slips = const [];
  bool _loading = true;
  int? _downloading;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final slips = await payrollService.myPayslips();
      if (mounted) setState(() => _slips = slips);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Could not load payslips'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(MyPayslip p) async {
    setState(() => _downloading = p.id);
    try {
      await payrollService.downloadMyPayslip(p);
    } catch (e) {
      if (mounted) showToast(context, apiError(e, 'Download failed'), error: true);
    } finally {
      if (mounted) setState(() => _downloading = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          final pad = wide ? 20.0 : 12.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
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
                            child: const Icon(Icons.account_balance_wallet_outlined, size: 18, color: _K.indigo600),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text('My Payslips',
                                      style: TextStyle(
                                          fontSize: wide ? 19 : 17,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.2,
                                          color: _K.gray900)),
                                ),
                                const Text('Your monthly payslips, ready to download.',
                                    style: TextStyle(fontSize: 11.5, color: _K.gray500)),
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
                            if (_loading)
                              const LinearProgressIndicator(
                                  minHeight: 2, color: _K.indigo600, backgroundColor: _K.indigo50),
                            if (_slips.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    const Icon(Icons.receipt_long_outlined, size: 18, color: _K.gray400),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _loading
                                          ? const Text('Loading...',
                                              style: TextStyle(fontSize: 12.5, color: _K.gray500))
                                          : const Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('No payslips yet',
                                                    style: TextStyle(
                                                        fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900)),
                                                Text("They appear here once HR publishes the month's payroll.",
                                                    style: TextStyle(fontSize: 11.5, color: _K.gray500)),
                                              ],
                                            ),
                                    ),
                                  ],
                                ),
                              )
                            else ...[
                              if (wide)
                                Container(
                                  color: _K.gray50,
                                  padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                                  child: const Row(
                                    children: [
                                      Expanded(child: Text('Month', style: _head)),
                                      SizedBox(width: 120, child: Text('Gross', textAlign: TextAlign.right, style: _head)),
                                      SizedBox(
                                          width: 120, child: Text('Deductions', textAlign: TextAlign.right, style: _head)),
                                      SizedBox(width: 130, child: Text('Net', textAlign: TextAlign.right, style: _head)),
                                      SizedBox(width: 84),
                                    ],
                                  ),
                                ),
                              for (var i = 0; i < _slips.length; i++) ...[
                                if (i > 0 || wide) _divider,
                                _row(_slips[i], wide),
                              ],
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

  Widget _row(MyPayslip p, bool wide) {
    final busy = _downloading == p.id;
    final button = SizedBox(
      width: 74,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: _K.gray700,
          side: const BorderSide(color: _K.gray200),
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        onPressed: busy ? null : () => _download(p),
        icon: busy
            ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.download_outlined, size: 15),
        label: const Text('PDF'),
      ),
    );
    final month = Text(monthLabel(p.year, p.month),
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _K.gray900));
    const num = TextStyle(fontSize: 12.5, color: _K.gray600, fontFeatures: _tabular);
    final net = Text(fmtMoney(p.net, p.currency),
        textAlign: TextAlign.right,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.indigo700, fontFeatures: _tabular));

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      child: wide
          ? Row(
              children: [
                Expanded(child: month),
                SizedBox(width: 120, child: Text(fmtMoney(p.gross), textAlign: TextAlign.right, style: num)),
                SizedBox(width: 120, child: Text(fmtMoney(p.deductions), textAlign: TextAlign.right, style: num)),
                SizedBox(width: 130, child: net),
                const SizedBox(width: 10),
                button,
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      month,
                      Text('Gross ${fmtMoney(p.gross)} · Deductions ${fmtMoney(p.deductions)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: _K.gray500, fontFeatures: _tabular)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                net,
                const SizedBox(width: 8),
                button,
              ],
            ),
    );
  }
}
