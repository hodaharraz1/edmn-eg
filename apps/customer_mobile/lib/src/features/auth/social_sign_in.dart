import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../providers.dart';

/// PKG-ENGAGE-01 — «الدخول بـ Google / Apple».
///
/// The native SDKs only mint the provider's signed ID token; the server verifies it (signature, issuer, audience,
/// expiry). A button is shown ONLY when the server says that provider is configured, so nothing is offered that cannot
/// work. An email that already has an account is never linked automatically: the user confirms with that account's
/// password. iOS shows Apple whenever Google is offered (App Store rule 4.8).
class SocialSignInButtons extends ConsumerStatefulWidget {
  const SocialSignInButtons({super.key, required this.device});

  /// Built lazily: the installation id lives in secure storage, so resolving it needs an await.
  final Future<DeviceInfo> Function() device;

  @override
  ConsumerState<SocialSignInButtons> createState() => _SocialSignInButtonsState();
}

class _SocialSignInButtonsState extends ConsumerState<SocialSignInButtons> {
  AuthProviders? _providers;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(mobileApiProvider).authProviders();
      if (mounted) setState(() => _providers = p);
    } catch (_) {
      // Offline or the endpoint is unavailable: show nothing rather than a button that cannot work.
    }
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final gsi = GoogleSignIn.instance;
      await gsi.initialize();
      final account = await gsi.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw StateError('no id token');
      await _send('GOOGLE', token, account.displayName);
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) _error((t) => t.socialGoogleFailed);
    } catch (_) {
      _error((t) => t.socialGoogleFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apple() async {
    setState(() => _busy = true);
    try {
      final raw = base64Url.encode(List<int>.generate(32, (i) => DateTime.now().microsecondsSinceEpoch.toInt() % 251 + i));
      final nonce = sha256.convert(utf8.encode(raw)).toString();
      final cred = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: nonce,
      );
      final token = cred.identityToken;
      if (token == null) throw StateError('no id token');
      final name = [cred.givenName, cred.familyName].whereType<String>().join(' ').trim();
      await _send('APPLE', token, name.isEmpty ? null : name, nonce: nonce);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code != AuthorizationErrorCode.canceled) _error((t) => t.socialAppleFailed);
    } catch (_) {
      _error((t) => t.socialAppleFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(String provider, String idToken, String? fullName, {String? nonce}) async {
    final api = ref.read(mobileApiProvider);
    final device = await widget.device();
    final r = await api.socialSignIn(provider: provider, idToken: idToken, device: device, nonce: nonce, fullName: fullName);
    if (!mounted) return;
    if (r.status == 'SIGNED_IN') {
      if (r.phoneRequired) await _askPhone();
      if (!mounted) return;
      _afterSignIn();
      return;
    }
    if (r.status == 'LINK_REQUIRED' && r.linkToken != null) {
      final password = await _askPassword(r.email);
      if (password == null) return;
      final linked = await api.socialLink(linkToken: r.linkToken!, password: password, device: device);
      if (!mounted) return;
      if (linked.status == 'SIGNED_IN') {
        if (linked.phoneRequired) await _askPhone();
        if (!mounted) return;
        _afterSignIn();
      } else {
        _error((t) => t.socialLinkFailed);
      }
    }
  }

  Future<String?> _askPassword(String? email) => showDialog<String>(
        context: context,
        builder: (ctx) {
          final c = TextEditingController();
          return AlertDialog(
            title: Text(EdmnLocalizations.of(ctx).socialEmailRegisteredTitle),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(EdmnLocalizations.of(ctx).socialEmailRegisteredBody(email ?? ''), style: EdmnType.body),
              const SizedBox(height: EdmnSpacing.sm),
              TextField(controller: c, obscureText: true, autofocus: true, decoration: InputDecoration(labelText: EdmnLocalizations.of(ctx).passwordLabel)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(EdmnLocalizations.of(ctx).cancel)),
              TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(EdmnLocalizations.of(ctx).socialLinkAccount)),
            ],
          );
        },
      );

  Future<void> _askPhone() async {
    final phone = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = TextEditingController();
        return AlertDialog(
          title: Text(EdmnLocalizations.of(ctx).socialPhoneTitle),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(EdmnLocalizations.of(ctx).socialPhoneBody, style: const TextStyle(height: 1.5)),
            const SizedBox(height: EdmnSpacing.sm),
            TextField(controller: c, keyboardType: TextInputType.phone, autofocus: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: '01xxxxxxxxx')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(EdmnLocalizations.of(ctx).later)),
            TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(EdmnLocalizations.of(ctx).save)),
          ],
        );
      },
    );
    if (phone == null || phone.trim().isEmpty) return;
    try {
      await ref.read(mobileApiProvider).setMyPhone(phone.trim());
    } catch (_) {
      _error((t) => t.socialPhoneInvalid);
    }
  }

  void _afterSignIn() {
    ref.read(signedInProvider.notifier).set(true);
    ref.invalidate(profileProvider);
    context.go('/');
  }

  // FIX-SOCIALSTRINGS-01: every message on this screen was written in the code (Arabic and English) instead of
  // ARB, so it could not be translated or edited from one place. Messages arrive as a lookup now.
  void _error(String Function(EdmnLocalizations t) message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message(EdmnLocalizations.of(context)))));
  }

  @override
  Widget build(BuildContext context) {
    final p = _providers;
    if (p == null || (!p.google && !p.apple)) return const SizedBox.shrink();
    final showApple = p.apple || defaultTargetPlatform == TargetPlatform.iOS;
    return Column(children: [
      const SizedBox(height: EdmnSpacing.lg),
      Row(children: [
        const Expanded(child: Divider()),
        Padding(padding: const EdgeInsets.symmetric(horizontal: EdmnSpacing.sm), child: Text(EdmnLocalizations.of(context).or, style: EdmnType.caption)),
        const Expanded(child: Divider()),
      ]),
      const SizedBox(height: EdmnSpacing.md),
      if (p.google)
        OutlinedButton.icon(
          key: const Key('social-google'),
          onPressed: _busy ? null : _google,
          icon: const Icon(Icons.g_mobiledata, size: 28),
          label: Text(EdmnLocalizations.of(context).socialSignInGoogle),
        ),
      if (showApple) ...[
        const SizedBox(height: EdmnSpacing.sm),
        OutlinedButton.icon(
          key: const Key('social-apple'),
          onPressed: _busy ? null : _apple,
          icon: const Icon(Icons.apple, size: 22),
          label: Text(EdmnLocalizations.of(context).socialSignInApple),
        ),
      ],
    ]);
  }
}
