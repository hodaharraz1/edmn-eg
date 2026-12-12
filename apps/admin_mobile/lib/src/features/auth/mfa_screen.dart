import 'package:edmn_api/mobile.dart' show PushTokenRegistrar;
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// Mandatory TOTP for every Admin App session (enrolment first if the account has no authenticator yet).
/// The enrolment secret is shown once on screen, never logged or stored by the app.
class MfaScreen extends ConsumerStatefulWidget {
  const MfaScreen({super.key});

  @override
  ConsumerState<MfaScreen> createState() => _MfaState();
}

class _MfaState extends ConsumerState<MfaScreen> {
  final _code = TextEditingController();
  String? _secret;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  /// FIX-TOTP-01: the flag defaults to "not enrolled", so the server is asked before anything else. A
  /// restored session therefore never creates a second authenticator for an account that already has one.
  Future<void> _bootstrap() async {
    final api = ref.read(adminApiProvider);
    if (!ref.read(totpEnrolledProvider)) {
      try {
        final me = await api.me();
        ref.read(totpEnrolledProvider.notifier).set(me.totpEnrolled);
      } catch (e) {
        if (mounted) setState(() => _error = e);
        return;
      }
    }
    if (ref.read(totpEnrolledProvider)) return;
    try {
      final r = await api.enrollTotp();
      if (mounted) setState(() => _secret = r.secret);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    // FIX-TOTPSECRET-01: never leave the enrolment secret behind when the screen goes away.
    _secret = null;
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(adminApiProvider).verifyTotp(_code.text.trim());
      // FIX-TOTPSECRET-01: the enrolment secret is only needed until the code is confirmed; drop it from
      // the widget state instead of keeping it in memory for the rest of the session.
      if (mounted) setState(() => _secret = null);
      ref.read(adminSessionProvider.notifier).set(AdminSessionState.ready);
      // Push token registration (PKG-PUSH-01): no-op until a push SDK is wired — the default provider has no token.
      final api = ref.read(adminApiProvider);
      await PushTokenRegistrar(register: (t, k) => api.registerPushToken(token: t, idempotencyKey: k), unregister: (k) => api.unregisterPushToken(idempotencyKey: k)).registerIfAvailable(newIdempotencyKey);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.mfaTitle)),
      body: ListView(padding: const EdgeInsetsDirectional.all(16), children: [
        if (_secret != null) ...[
          Text(t.mfaEnrollHint),
          const SizedBox(height: 8),
          SelectableText(_secret!, key: const Key('totp-secret'), style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
          const SizedBox(height: 16),
        ],
        Text(t.mfaEnterCode),
        const SizedBox(height: 8),
        TextField(
          key: const Key('totp'),
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textDirection: TextDirection.ltr,
        ),
        if (_error != null) Text(apiErrorMessage(context, _error!), key: const Key('error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
        FilledButton(key: const Key('verify'), onPressed: _busy ? null : _verify, child: Text(t.verify)),
      ]),
    );
  }
}

/// Fresh 2FA prompt for sensitive actions. Returns true only when the server accepted the code (valid 10 minutes).
///
/// FIX-STEPUP-01: the dialog stays open while the code is checked and reports the failure inside itself.
/// A rejected code and a network failure read differently, and the dialog closes only on success.
Future<bool> promptStepUp(BuildContext context, WidgetRef ref) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _StepUpDialog(stepUp: (code) => ref.read(adminApiProvider).stepUp(code)),
  );
  return accepted == true;
}

class _StepUpDialog extends StatefulWidget {
  const _StepUpDialog({required this.stepUp});

  final Future<void> Function(String code) stepUp;

  @override
  State<_StepUpDialog> createState() => _StepUpDialogState();
}

class _StepUpDialogState extends State<_StepUpDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final t = EdmnLocalizations.of(context);
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = t.mfaEnterCode);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.stepUp(code);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      // A network failure did not reach the server, so it is reported as connectivity, not as a bad code.
      final network = e is ApiFailure && e.code == ApiErrorCode.network;
      setState(() {
        _busy = false;
        _error = network ? t.errorNetwork : apiErrorMessage(context, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return AlertDialog(
      title: Text(t.mfaTitle),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          key: const Key('step-up-code'),
          controller: _code,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(helperText: t.mfaEnterCode),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ]),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(t.cancel)),
        FilledButton(
          key: const Key('step-up-confirm'),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(t.verify),
        ),
      ],
    );
  }
}
