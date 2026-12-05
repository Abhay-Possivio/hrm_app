// The staff parts of features/admin/alerts/AlertsPage.tsx:
//   • showBroadcastComposer: send an announcement (HR / admins: everyone, team
//     leads only, or regular employees only; team leads: their team)
//   • BroadcastHistoryView: sent broadcasts with read receipts, and who has
//     or hasn't read each one
//   • DirectLeavesCard: leave requests from employees without a team lead,
//     which HR approves or declines directly

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'package:hrm_app/services/leave_service.dart';
import 'package:hrm_app/services/notification_service.dart';
import 'package:hrm_app/utils/attendance_format.dart';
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
  static const indigo500 = Color(0xFF6366F1);
  static const indigo600 = Color(0xFF4F46E5);
  static const indigo700 = Color(0xFF4338CA);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const teal600 = Color(0xFF0D9488);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber700 = Color(0xFFB45309);
  static const rose50 = Color(0xFFFFF1F2);
  static const rose100 = Color(0xFFFFE4E6);
  static const rose600 = Color(0xFFE11D48);
  static const rose700 = Color(0xFFBE123C);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Oct 29, 2026, 02:19 PM" from a server ISO time, in local time.
String _when(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${_months[d.month - 1]} ${d.day}, ${d.year}, '
      '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

String _serverError(Object err, String fallback) {
  if (err is DioException && err.response?.data is Map) {
    final e = (err.response!.data as Map)['error'];
    if (e is String && e.isNotEmpty) return e;
  }
  return apiError(err, fallback);
}

// ── Broadcast composer ──────────────────────────────────────────────────────

/// Opens the composer. Resolves true when an alert was sent.
Future<bool> showBroadcastComposer(BuildContext context, {required bool teamLead, required String senderName}) async {
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => _BroadcastComposer(teamLead: teamLead, senderName: senderName),
  );
  return sent == true;
}

class _BroadcastComposer extends StatefulWidget {
  const _BroadcastComposer({required this.teamLead, required this.senderName});

  final bool teamLead;
  final String senderName;

  @override
  State<_BroadcastComposer> createState() => _BroadcastComposerState();
}

class _BroadcastComposerState extends State<_BroadcastComposer> {
  late String _target = widget.teamLead ? 'MY_TEAM' : 'ALL';
  final _title = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  bool get _canSend => !_sending && _success == null && _title.text.trim().isNotEmpty && _message.text.trim().isNotEmpty;

  Future<void> _send() async {
    if (!_canSend) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final res = await notificationService.sendBroadcast(
        targetGroup: _target,
        title: _title.text.trim(),
        message: _message.text.trim(),
      );
      if (!mounted) return;
      setState(() => _success = res.message.isNotEmpty ? res.message : 'Alert broadcasted successfully!');
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) setState(() => _error = _serverError(err, 'Failed to send alert. Please try again.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13.5, color: _K.gray400),
        isDense: true,
        filled: true,
        fillColor: _K.gray50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _K.gray200)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _K.emerald500, width: 1.5)),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _K.gray400)),
      );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _K.emerald50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _K.emerald200),
                    ),
                    child: const Icon(Icons.campaign_outlined, color: _K.emerald600),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Broadcast alert',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _K.gray900)),
                        Text.rich(
                          TextSpan(
                            text: 'Sender: ',
                            style: const TextStyle(fontSize: 12, color: _K.gray500),
                            children: [
                              TextSpan(
                                text: '${widget.teamLead ? 'Team Lead' : 'HR Admin'} (${widget.senderName})',
                                style: const TextStyle(fontWeight: FontWeight.w700, color: _K.emerald700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: _K.gray400),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _Note(icon: Icons.error_outline_rounded, text: _error!, bg: _K.rose50, border: _K.rose100, fg: _K.rose700),
              ],
              if (_success != null) ...[
                const SizedBox(height: 12),
                _Note(
                  icon: Icons.check_circle_outline_rounded,
                  text: _success!,
                  bg: _K.emerald50,
                  border: _K.emerald100,
                  fg: _K.emerald700,
                ),
              ],
              const SizedBox(height: 16),
              _label('Target audience'),
              if (widget.teamLead)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: _K.gray50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _K.gray200),
                  ),
                  child: const Text('My Team Members',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _K.gray900)),
                )
              else
                DropdownButtonFormField<String>(
                  value: _target,
                  isExpanded: true,
                  decoration: _decoration(''),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All company employees & staff')),
                    DropdownMenuItem(value: 'TEAM_LEADS', child: Text('All team leads only')),
                    DropdownMenuItem(value: 'EMPLOYEES', child: Text('All regular employees only')),
                  ],
                  onChanged: (v) => setState(() => _target = v ?? 'ALL'),
                ),
              const SizedBox(height: 14),
              _label('Subject'),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration('e.g. Important shift update or policy announcement'),
              ),
              const SizedBox(height: 14),
              _label('Message'),
              TextField(
                controller: _message,
                minLines: 4,
                maxLines: 10,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration('Type your message details here...'),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _K.gray600,
                        side: const BorderSide(color: _K.gray200),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Opacity(
                      opacity: _canSend || _sending ? 1 : 0.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: const LinearGradient(colors: [_K.emerald500, _K.teal600]),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _canSend ? _send : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_sending)
                                    const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  else
                                    const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                                  const SizedBox(width: 8),
                                  Text(
                                    _sending ? 'Broadcasting...' : 'Send alert now',
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Broadcast history ───────────────────────────────────────────────────────

class BroadcastHistoryView extends StatefulWidget {
  const BroadcastHistoryView({super.key, required this.onCompose, this.onCount});

  final VoidCallback onCompose;

  /// Reports how many broadcasts there are (for the tab badge).
  final ValueChanged<int>? onCount;

  @override
  State<BroadcastHistoryView> createState() => _BroadcastHistoryViewState();
}

class _BroadcastHistoryViewState extends State<BroadcastHistoryView> {
  List<BroadcastRecord> _items = const [];
  bool _loading = true;
  bool _failed = false;
  String? _openingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final list = await notificationService.fetchBroadcastHistory();
      if (!mounted) return;
      setState(() => _items = list);
      widget.onCount?.call(list.length);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openRecipients(BroadcastRecord b) async {
    if (_openingId != null) return;
    setState(() => _openingId = b.broadcastId);
    try {
      final detail = await notificationService.fetchBroadcastDetail(b.broadcastId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.white,
        constraints: const BoxConstraints(maxWidth: 760),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => _RecipientsSheet(detail: detail),
      );
    } catch (_) {
      if (mounted) showToast(context, 'Could not load broadcast recipient details.', error: true);
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.campaign_outlined, size: 20, color: _K.indigo600),
                      SizedBox(width: 6),
                      Text('Broadcast history',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
                    ],
                  ),
                  SizedBox(height: 2),
                  Text('Announcements you sent, and who has read them.',
                      style: TextStyle(fontSize: 12, color: _K.gray500)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh_rounded, color: _K.gray500),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _K.emerald600,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: widget.onCompose,
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const Text('New broadcast', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loading && _items.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()))
          else if (_failed && _items.isEmpty)
            _Empty(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load broadcasts',
              message: 'Check your connection and try again.',
              action: TextButton(onPressed: _load, child: const Text('Retry')),
            )
          else if (_items.isEmpty)
            const _Empty(
              icon: Icons.campaign_outlined,
              title: 'No broadcasts sent yet',
              message: 'Use New broadcast to send an announcement to employees or your team.',
            )
          else
            for (final b in _items)
              _BroadcastCard(
                record: b,
                opening: _openingId == b.broadcastId,
                onRecipients: () => _openRecipients(b),
              ),
        ],
      ),
    );
  }
}

class _BroadcastCard extends StatelessWidget {
  const _BroadcastCard({required this.record, required this.opening, required this.onRecipients});

  final BroadcastRecord record;
  final bool opening;
  final VoidCallback onRecipients;

  @override
  Widget build(BuildContext context) {
    final b = record;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _K.gray50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: _K.indigo50, borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.campaign_outlined, size: 12, color: _K.indigo700),
                    const SizedBox(width: 4),
                    Text(b.senderName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _K.indigo700)),
                  ],
                ),
              ),
              Text(_when(b.createdAt), style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
            ],
          ),
          const SizedBox(height: 8),
          Text(b.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _K.gray900)),
          const SizedBox(height: 4),
          Text(b.message,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.45, color: _K.gray600)),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Read receipts', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _K.gray500)),
              const Spacer(),
              Text('${b.readCount} / ${b.totalRecipients}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _K.gray900)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: b.totalRecipients > 0 ? b.readCount / b.totalRecipients : 0,
              minHeight: 6,
              color: _K.emerald500,
              backgroundColor: _K.gray200,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('${b.readPercent}% opened', style: const TextStyle(fontSize: 11, color: _K.gray500)),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: _K.indigo600, visualDensity: VisualDensity.compact),
                onPressed: opening ? null : onRecipients,
                icon: opening
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.groups_outlined, size: 17),
                label: const Text('View recipients', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecipientsSheet extends StatefulWidget {
  const _RecipientsSheet({required this.detail});

  final BroadcastDetail detail;

  @override
  State<_RecipientsSheet> createState() => _RecipientsSheetState();
}

class _RecipientsSheetState extends State<_RecipientsSheet> {
  String _filter = 'ALL'; // ALL | READ | UNREAD
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final b = d.record;
    final readN = d.recipients.where((r) => r.isRead).length;
    final q = _search.trim().toLowerCase();
    final shown = d.recipients
        .where((r) => _filter == 'ALL' || (_filter == 'READ' ? r.isRead : !r.isRead))
        .where((r) =>
            q.isEmpty ||
            r.name.toLowerCase().contains(q) ||
            r.email.toLowerCase().contains(q) ||
            r.department.toLowerCase().contains(q))
        .toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.groups_outlined, color: _K.indigo600),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Delivery & read receipts',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _K.gray900)),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: _K.gray400),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _K.gray900)),
                const SizedBox(height: 4),
                Text(b.message, maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _K.gray600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text('Sent ${_when(b.createdAt)}', style: const TextStyle(fontSize: 11.5, color: _K.gray500)),
                    Text('${b.readCount} of ${b.totalRecipients} read (${b.readPercent}%)',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _K.emerald700)),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (final (id, label) in [
                      ('ALL', 'All (${d.recipients.length})'),
                      ('READ', 'Read ($readN)'),
                      ('UNREAD', 'Unread (${d.recipients.length - readN})'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _filter == id,
                        selectedColor: _K.indigo50,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _filter == id ? _K.indigo600 : _K.gray600,
                        ),
                        onSelected: (_) => setState(() => _filter = id),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search recipient...',
                    hintStyle: const TextStyle(fontSize: 13.5, color: _K.gray400),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _K.gray400),
                    isDense: true,
                    filled: true,
                    fillColor: _K.gray50,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _K.gray200),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _K.indigo500),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: Text('No recipients match.', style: TextStyle(fontSize: 13, color: _K.gray400)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: _K.gray100),
                    itemBuilder: (_, i) {
                      final r = shown[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.name,
                                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _K.gray900)),
                                  Text(
                                    [r.email, r.role, r.department].where((x) => x.isNotEmpty).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, color: _K.gray500),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: r.isRead ? _K.emerald50 : _K.amber50,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: r.isRead ? _K.emerald200 : _K.amber200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(r.isRead ? Icons.check_circle_outline_rounded : Icons.schedule_rounded,
                                      size: 12, color: r.isRead ? _K.emerald700 : _K.amber700),
                                  const SizedBox(width: 4),
                                  Text(r.isRead ? 'Read' : 'Unread',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: r.isRead ? _K.emerald700 : _K.amber700,
                                      )),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Direct leave approvals ──────────────────────────────────────────────────

/// Pending leave requests from employees with no team lead: HR decides here.
class DirectLeavesCard extends StatelessWidget {
  const DirectLeavesCard({super.key, required this.requests, required this.onView, required this.onChanged});

  final List<LeaveRequest> requests;
  final ValueChanged<int> onView;

  /// Called after a decision, to reload.
  final VoidCallback onChanged;

  Future<void> _decide(BuildContext context, LeaveRequest r, String action) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _DecisionDialog(request: r, action: action),
    );
    if (done == true) {
      notificationEvents.countsChanged();
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.gray100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.how_to_reg_outlined, size: 20, color: _K.indigo600),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Direct approvals',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: _K.gray900)),
              ),
              if (requests.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: _K.indigo100, borderRadius: BorderRadius.circular(99)),
                  child: Text('${requests.length}',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _K.indigo700)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Leaves submitted by employees without an assigned team lead. HR processes these directly.',
            style: TextStyle(fontSize: 12, height: 1.4, color: _K.gray500),
          ),
          const SizedBox(height: 12),
          if (requests.isEmpty)
            const _Empty(
              icon: Icons.verified_user_outlined,
              title: 'Queue clear',
              message: 'No leaves require direct HR processing at this moment.',
            )
          else
            for (final r in requests)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _K.gray50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _K.gray100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: _K.indigo100,
                          child: Text(
                            r.employeeName.isEmpty ? '?' : r.employeeName.characters.first.toUpperCase(),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _K.indigo700),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.employeeName,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray900)),
                              Text(r.leaveTypeName, style: const TextStyle(fontSize: 11.5, color: _K.indigo600)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'View request details',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => onView(r.id),
                          icon: const Icon(Icons.visibility_outlined, size: 19, color: _K.gray500),
                        ),
                        IconButton(
                          tooltip: 'Approve',
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(backgroundColor: _K.emerald50),
                          onPressed: () => _decide(context, r, 'APPROVED'),
                          icon: const Icon(Icons.check_rounded, size: 19, color: _K.emerald600),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Decline',
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(backgroundColor: _K.rose50),
                          onPressed: () => _decide(context, r, 'DECLINED'),
                          icon: const Icon(Icons.close_rounded, size: 19, color: _K.rose600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 13, color: _K.gray400),
                        const SizedBox(width: 6),
                        Text(_dateRange(r), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _K.gray700)),
                      ],
                    ),
                    if (r.reason.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('"${r.reason}"',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: _K.gray600)),
                    ],
                  ],
                ),
              ),
        ],
      ),
    );
  }

  static String _dateRange(LeaveRequest r) {
    final a = parseDateOnly(r.startDate);
    final b = parseDateOnly(r.endDate);
    if (a == null) return r.startDate;
    final start = formatDDMMMYYYY(a);
    if (b == null || r.endDate == r.startDate) return start;
    return '$start → ${formatDDMMMYYYY(b)}';
  }
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.request, required this.action});

  final LeaveRequest request;
  final String action; // APPROVED | DECLINED

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _comment = TextEditingController();
  bool _saving = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await leaveService.updateLeaveRequestStatus(widget.request.id, widget.action, _comment.text.trim());
      if (!mounted) return;
      setState(() => _success = 'Request ${widget.action.toLowerCase()} successfully!');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) setState(() => _error = _serverError(err, 'Failed to update request. Please try again.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.action == 'APPROVED';
    final color = approve ? _K.emerald600 : _K.rose600;
    return AlertDialog(
      icon: Icon(approve ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, color: color),
      title: Text('${approve ? 'Approve' : 'Decline'} leave request'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.request.employeeName} · ${widget.request.leaveTypeName}',
              style: const TextStyle(fontWeight: FontWeight.w600, color: _K.gray900),
            ),
            const SizedBox(height: 6),
            const Text(
              'Optional: add a comment about this decision. The employee will be notified.',
              style: TextStyle(fontSize: 13, color: _K.gray500),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              autofocus: true,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(hintText: 'Provide additional details...', border: OutlineInputBorder()),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              _Note(icon: Icons.error_outline_rounded, text: _error!, bg: _K.rose50, border: _K.rose100, fg: _K.rose700),
            ],
            if (_success != null) ...[
              const SizedBox(height: 10),
              _Note(
                icon: Icons.check_circle_outline_rounded,
                text: _success!,
                bg: _K.emerald50,
                border: _K.emerald100,
                fg: _K.emerald700,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: (_saving || _success != null) ? null : _submit,
          child: Text(_saving ? 'Saving...' : (approve ? 'Approve' : 'Decline')),
        ),
      ],
    );
  }
}

// ── Small pieces ────────────────────────────────────────────────────────────

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, required this.bg, required this.border, required this.fg});

  final IconData icon;
  final String text;
  final Color bg;
  final Color border;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
        child: Row(
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg))),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(color: _K.gray50, borderRadius: BorderRadius.circular(12), border: Border.all(color: _K.gray100)),
      child: Column(
        children: [
          Icon(icon, size: 30, color: _K.gray400),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _K.gray700)),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: _K.gray500)),
          if (action != null) ...[const SizedBox(height: 6), action!],
        ],
      ),
    );
  }
}
