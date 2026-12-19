// Port of features/employee/assets/MyAssetsPage.tsx (/portal/assets):
// company property handed over to the employee (read-only).
//
// Compact layout:
//   Header (one line): icon · My Assets · summary
//   With me now: one row per asset (name · category | tag · serial · model | received)
//   Returned (only when there are any)

import 'package:flutter/material.dart';

import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/services/asset_service.dart';
import 'package:hrm_app/utils/toast.dart';

class MyAssetsPage extends StatefulWidget {
  const MyAssetsPage({super.key});

  @override
  State<MyAssetsPage> createState() => _MyAssetsPageState();
}

class _MyAssetsPageState extends State<MyAssetsPage> {
  List<MyAsset>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await assetService.mine();
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (!mounted) return;
      showToast(context, apiError(e, 'Could not load'), error: true);
      setState(() => _rows = const []);
    }
  }

  Widget _row(MyAsset r) {
    final returned = r.returnedOn != null;
    final ids = [
      if (r.assetTag.isNotEmpty) 'No. ${r.assetTag}',
      if (r.serialNumber.isNotEmpty) 'Serial ${r.serialNumber}',
      if (r.brandModel.isNotEmpty) r.brandModel,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: returned ? PayColors.gray100 : PayColors.indigo50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.inventory_2_outlined,
                size: 15, color: returned ? PayColors.gray500 : PayColors.indigo600),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: r.name,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PayColors.gray900),
                    children: [
                      TextSpan(
                          text: ' · ${r.category}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w400, color: PayColors.gray500)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (ids.isNotEmpty)
                  Text(ids,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: PayColors.gray500)),
                Text(
                  'Received ${fmtDay(r.assignedOn)} (${r.conditionOut.toLowerCase()})'
                  '${returned ? ' · returned ${fmtDay(r.returnedOn)}' : ''}',
                  style: const TextStyle(fontSize: 11.5, color: PayColors.gray600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final holding = [for (final r in rows ?? const <MyAsset>[]) if (r.returnedOn == null) r];
    final returned = [for (final r in rows ?? const <MyAsset>[]) if (r.returnedOn != null) r];

    Widget section(String title, List<MyAsset> items, String empty) => PayCard(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Text.rich(
                TextSpan(
                  text: title,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900),
                  children: [
                    if (items.isNotEmpty)
                      TextSpan(
                          text: '  ${items.length}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PayColors.gray400)),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, thickness: 1, color: PayColors.gray100),
            DividedList(empty: empty, children: [for (final r in items) _row(r)]),
          ],
        );

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 640;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding(constraints.maxWidth)),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (rows == null) ...[
                        const LinearProgressIndicator(
                            minHeight: 2, color: PayColors.indigo600, backgroundColor: PayColors.indigo50),
                        const SizedBox(height: 10),
                      ],
                      _Header(
                        wide: wide,
                        summary: rows == null
                            ? null
                            : holding.isEmpty
                                ? 'Nothing with you right now.'
                                : '${holding.length} with you. Please take care of it and return it when asked.',
                      ),
                      const SizedBox(height: 12),
                      section('With me now', holding, rows == null ? 'Loading...' : 'No company assets with you.'),
                      if (returned.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        section('Returned', returned, ''),
                      ],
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
}

class _Header extends StatelessWidget {
  const _Header({required this.wide, this.summary});

  final bool wide;
  final String? summary;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: PayColors.indigo50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PayColors.indigo100),
          ),
          child: const Icon(Icons.inventory_2_outlined, size: 18, color: PayColors.indigo600),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text('My Assets',
                    style: TextStyle(
                        fontSize: wide ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: PayColors.gray900)),
              ),
              Text(
                summary ?? 'Company property handed over to you. Please take care of it and return it when asked.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: PayColors.gray500),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
