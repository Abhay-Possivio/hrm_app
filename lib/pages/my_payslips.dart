// Port of features/employee/payslips/MyPayslipsPage.tsx (/portal/payslips):
// the employee's published payslips, each as a PDF to save or share.

import 'package:flutter/material.dart';

import 'package:hrm_app/services/payroll_service.dart';
import 'package:hrm_app/utils/toast.dart';

class _K {
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray400 = Color(0xFF9CA3AF);
  static const gray500 = Color(0xFF6B7280);
  static const gray700 = Color(0xFF374151);
  static const gray900 = Color(0xFF111827);
  static const indigo500 = Color(0xFF6366F1);
  static const indigo700 = Color(0xFF4338CA);
}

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
          final wide = constraints.maxWidth >= 768;
          final pad = constraints.maxWidth >= 640 ? 24.0 : 16.0;
          final inner = constraints.maxWidth - pad * 2;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            children: [
              const Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined, size: 24, color: _K.indigo500),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('My Payslips',
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: _K.gray900)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text('Your monthly payslips, ready to download.', style: TextStyle(fontSize: 13, color: _K.gray500)),
              const SizedBox(height: 20),
              if (_loading && _slips.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('Loading...', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: _K.gray400)),
                )
              else if (_slips.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _K.gray200, width: 2),
                  ),
                  child: const Column(
                    children: [
                      Text('No payslips yet',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _K.gray900)),
                      SizedBox(height: 4),
                      Text("They appear here once HR publishes the month's payroll.",
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: _K.gray500)),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    for (final p in _slips)
                      SizedBox(
                        width: wide ? (inner - 16) / 2 : inner,
                        child: _card(p),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(MyPayslip p) {
    final busy = _downloading == p.id;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(monthLabel(p.year, p.month),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _K.gray900)),
                const SizedBox(height: 2),
                Text('Gross ${fmtMoney(p.gross)} · Deductions ${fmtMoney(p.deductions)}',
                    style: const TextStyle(fontSize: 12, color: _K.gray500)),
                const SizedBox(height: 4),
                Text(fmtMoney(p.net, p.currency),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _K.indigo700)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: _K.gray700,
              side: const BorderSide(color: _K.gray200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: busy ? null : () => _download(p),
            icon: busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_outlined, size: 18),
            label: const Text('PDF', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
