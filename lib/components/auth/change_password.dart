// Passwords without email (password reset by email is off):
//  • ChangePasswordForm / showChangePasswordSheet: the signed-in user changes their own password
//    (current + new). Port of components/auth/ChangePasswordCard.tsx.
//  • showSetPasswordSheet: an admin / HR sets a new password for someone else
//    (components/auth/SetPasswordModal.tsx).
//  • showFirstPasswordPrompt: "Choose your own password" after signing in with a password HR gave.
//  • showPortalLogins: the first passwords of new portal logins, shown once
//    (components/ui/PortalLoginsDialog.tsx).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:hrm_app/auth/auth_service.dart';
import 'package:hrm_app/auth/auth_store.dart';
import 'package:hrm_app/components/payroll/payroll_widgets.dart';
import 'package:hrm_app/components/ui/form_fields.dart';
import 'package:hrm_app/utils/toast.dart';

const _amber50 = Color(0xFFFFFBEB);
const _amber200 = Color(0xFFFDE68A);
const _amber600 = Color(0xFFD97706);
const _amber800 = Color(0xFF92400E);
const _red600 = Color(0xFFDC2626);
const _emerald700 = Color(0xFF047857);

/// A password box with a show / hide eye.
class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.label, required this.controller, this.autofill, this.onSubmitted});

  final String label;
  final TextEditingController controller;
  final String? autofill;
  final ValueChanged<String>? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: widget.label,
      child: TextField(
        controller: widget.controller,
        obscureText: !_show,
        enableSuggestions: false,
        autocorrect: false,
        autofillHints: widget.autofill == null ? null : [widget.autofill!],
        onSubmitted: widget.onSubmitted,
        style: const TextStyle(fontSize: 14, color: FieldColors.gray900),
        decoration: fieldDecoration(
          suffixIcon: IconButton(
            tooltip: _show ? 'Hide password' : 'Show password',
            onPressed: () => setState(() => _show = !_show),
            icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                size: 18, color: FieldColors.gray500),
          ),
        ),
      ),
    );
  }
}

/// Current + new + confirm password. [onChanged] runs after a successful change.
class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, this.temporary = false, this.onChanged, this.color = PayColors.indigo600});

  /// Still using the first password they were given: show the amber note.
  final bool temporary;
  final VoidCallback? onChanged;
  final Color color;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _done = false;
    });
    final current = _current.text;
    final next = _next.text;
    String? problem;
    if (current.isEmpty) {
      problem = 'Enter your current password.';
    } else if (next.length < 8) {
      problem = 'The new password must be at least 8 characters long.';
    } else if (next != _confirm.text) {
      problem = 'The new password and the confirmation do not match.';
    } else if (next == current) {
      problem = 'Choose a new password that is different from the current one.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() => _busy = true);
    try {
      await authService.changePassword(current, next);
      if (!mounted) return;
      context.read<AuthStore>().clearMustChangePassword();
      _current.clear();
      _next.clear();
      _confirm.clear();
      setState(() => _done = true);
      widget.onChanged?.call();
    } catch (err) {
      if (mounted) setState(() => _error = apiError(err, 'Could not change the password. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.temporary && !_done) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _amber50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _amber200),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: _amber600),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You are still using the first password you were given. Please choose your own password now.',
                      style: TextStyle(fontSize: 12.5, height: 1.4, color: _amber800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          _PasswordField(label: 'Current password', controller: _current, autofill: AutofillHints.password),
          const SizedBox(height: 12),
          _PasswordField(
              label: 'New password (at least 8 characters)', controller: _next, autofill: AutofillHints.newPassword),
          const SizedBox(height: 12),
          _PasswordField(
            label: 'Confirm new password',
            controller: _confirm,
            autofill: AutofillHints.newPassword,
            onSubmitted: (_) => _busy ? null : _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _red600)),
          ],
          if (_done) ...[
            const SizedBox(height: 10),
            const Row(
              children: [
                Icon(Icons.check_circle_outline_rounded, size: 16, color: _emerald700),
                SizedBox(width: 6),
                Expanded(
                  child: Text('Password changed. Use the new password next time you sign in.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _emerald700)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: payButton(_busy ? 'Saving...' : 'Change password',
                onPressed: _busy ? null : _submit, busy: _busy, color: widget.color),
          ),
        ],
      ),
    );
  }
}

/// The change-password form in a bottom sheet. Returns true when the password was changed.
Future<bool> showChangePasswordSheet(BuildContext context, {bool temporary = false, Color? color}) async {
  var changed = false;
  await showPaySheet<void>(
    context,
    title: 'Change password',
    builder: (sheet) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: ChangePasswordForm(
        temporary: temporary,
        color: color ?? PayColors.indigo600,
        onChanged: () {
          changed = true;
          showToast(sheet, 'Password changed');
          Navigator.pop(sheet);
        },
      ),
    ),
  );
  return changed;
}

/// Lets an admin / HR set a new password for someone else. [onSave] sends it; throw to show the error.
Future<bool> showSetPasswordSheet(
  BuildContext context, {
  required String who,
  required Future<void> Function(String password) onSave,
}) async {
  final ok = await showPaySheet<bool>(
    context,
    title: 'Set new password',
    builder: (_) => _SetPasswordBody(who: who, onSave: onSave),
  );
  return ok == true;
}

class _SetPasswordBody extends StatefulWidget {
  const _SetPasswordBody({required this.who, required this.onSave});

  final String who;
  final Future<void> Function(String password) onSave;

  @override
  State<_SetPasswordBody> createState() => _SetPasswordBodyState();
}

class _SetPasswordBodyState extends State<_SetPasswordBody> {
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (_pw.text.length < 8) {
      setState(() => _error = 'The password must be at least 8 characters long.');
      return;
    }
    if (_pw.text != _confirm.text) {
      setState(() => _error = 'The two passwords do not match.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onSave(_pw.text);
      if (mounted) Navigator.pop(context, true);
    } catch (err) {
      if (mounted) setState(() => _error = apiError(err, 'Could not set the password. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('For ${widget.who}', style: const TextStyle(fontSize: 12.5, color: PayColors.gray500)),
                const SizedBox(height: 14),
                _PasswordField(label: 'New password (at least 8 characters)', controller: _pw),
                const SizedBox(height: 12),
                _PasswordField(label: 'Confirm new password', controller: _confirm),
                const SizedBox(height: 12),
                const Text(
                  'Give the new password to the person privately and ask them to change it after they sign in.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: PayColors.gray500),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _red600)),
                ],
              ],
            ),
          ),
        ),
        SheetActions(label: _busy ? 'Saving...' : 'Set password', busy: _busy, onPressed: _busy ? null : _submit),
      ],
    );
  }
}

/// "Later" hides the prompt until the app is opened again.
bool _firstPasswordLater = false;

/// After signing in with a password HR gave (or the employee ID): ask the employee to choose their own.
Future<void> showFirstPasswordPrompt(BuildContext context, {Color color = const Color(0xFF059669)}) async {
  if (_firstPasswordLater) return;
  final now = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      icon: const Icon(Icons.shield_outlined, color: _amber600, size: 30),
      title: const Text('Choose your own password', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      content: const Text(
        'You are signed in with a password HR gave you (or your employee ID). Change it now so only you know it.',
        style: TextStyle(fontSize: 14, height: 1.45, color: PayColors.gray600),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Later', style: TextStyle(fontWeight: FontWeight.w600, color: PayColors.gray600)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Change password now', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
  if (now != true) {
    _firstPasswordLater = true;
    return;
  }
  if (context.mounted) await showChangePasswordSheet(context, temporary: true, color: color);
}

/// A portal login the server just created, with its random first password (shown once).
class PortalLogin {
  const PortalLogin({required this.employeeCode, required this.name, required this.username, required this.password});

  final String employeeCode;
  final String name;
  final String username;
  final String password;

  static PortalLogin? fromJson(Object? j) {
    if (j is! Map) return null;
    final pw = '${j['temporary_password'] ?? ''}';
    if (pw.isEmpty) return null;
    return PortalLogin(
      employeeCode: '${j['employee_code'] ?? ''}',
      name: '${j['name'] ?? ''}',
      username: '${j['username'] ?? ''}',
      password: pw,
    );
  }

  /// Reads `portal_login` (one) and `portal_logins` (many) from an API answer.
  static List<PortalLogin> fromAnswer(Object? data) {
    if (data is! Map) return const [];
    return [
      if (fromJson(data['portal_login']) case final one?) one,
      if (data['portal_logins'] is List)
        for (final l in data['portal_logins'] as List)
          if (fromJson(l) case final p?) p,
    ];
  }
}

/// Shows the first passwords of portal logins the server just created (nothing when the list is empty).
Future<void> showPortalLogins(BuildContext context, List<PortalLogin> logins) async {
  if (logins.isEmpty || !context.mounted) return;

  Future<void> copy(BuildContext ctx, String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (ctx.mounted) showToast(ctx, 'Copied');
    } catch (_) {
      if (ctx.mounted) showToast(ctx, 'Could not copy. Select the text and copy it.', error: true);
    }
  }

  final all = logins
      .map((l) => '${l.name} (${l.employeeCode})\tUsername: ${l.username}\tPassword: ${l.password}')
      .join('\n');

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => AlertDialog(
      title: const Text('Portal logins created', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 13, height: 1.45, color: PayColors.gray600),
                children: [
                  TextSpan(text: 'Give each employee their first password privately. It is shown '),
                  TextSpan(text: 'only now', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: '. They are asked to choose their own password after signing in. If a password is lost, '
                          "set a new one from the employee's profile (Portal Access)."),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: PayColors.gray100),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: logins.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: PayColors.gray100),
                  itemBuilder: (ctx, i) {
                    final l = logins[i];
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                      child: Row(
                        children: [
                          const Icon(Icons.key_outlined, size: 18, color: PayColors.indigo600),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${l.name} (${l.employeeCode})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13.5, fontWeight: FontWeight.w700, color: PayColors.gray900)),
                                Text('Username: ${l.username}',
                                    style: const TextStyle(fontSize: 12, color: PayColors.gray600)),
                                SelectableText('Password: ${l.password}',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                        color: PayColors.gray900)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy username and password',
                            onPressed: () => copy(ctx, 'Username: ${l.username}\nPassword: ${l.password}'),
                            icon: const Icon(Icons.copy_rounded, size: 18, color: PayColors.gray500),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (logins.length > 1)
          TextButton(onPressed: () => copy(dialog, all), child: const Text('Copy all')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PayColors.indigo600),
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
