import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// PKG-SCREEN-PROTECT-01: screenshot / screen-recording protection for sensitive screens.
///
/// Scope (owner spec): delivery code, payment / wallet / account data, ID and verification
/// photos, password and OTP screens. Product, store and cart pages stay unprotected so people
/// can keep sharing them.
///
/// Android: FLAG_SECURE while at least one protected screen is visible (blocks screenshots,
/// recordings, and the app-switcher thumbnail).
/// iOS: no screenshot blocking exists, so the native side covers the app in the app switcher
/// while a protected screen is up, and reports screenshots — we answer with the owner's warning.
class ScreenProtect {
  static const _channel = MethodChannel('edmn/screen_protect');
  static int _depth = 0;
  static bool _listenerInstalled = false;

  /// Called by the native side when the user takes a screenshot on a protected screen (iOS).
  /// Set by [SecureScreen] so the warning uses the app's localizations.
  @visibleForTesting
  static void Function()? onScreenshot;

  static Future<void> secure() async {
    _depth++;
    if (_depth != 1) return;
    _installListener();
    try {
      await _channel.invokeMethod<void>('secure');
    } on MissingPluginException {
      // Tests and platforms without the native handler: nothing to do.
    }
  }

  static Future<void> unsecure() async {
    if (_depth == 0) return;
    _depth--;
    if (_depth != 0) return;
    try {
      await _channel.invokeMethod<void>('unsecure');
    } on MissingPluginException {
      // Tests and platforms without the native handler.
    }
  }

  static void _installListener() {
    if (_listenerInstalled) return;
    _listenerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onScreenshot') onScreenshot?.call();
    });
  }

  @visibleForTesting
  static void reset() {
    _depth = 0;
    _listenerInstalled = false;
    onScreenshot = null;
  }
}

/// Wraps a sensitive screen (or the sensitive sheet/dialog content). Protection starts on
/// mount and ends on dispose; nested protected widgets are reference-counted in [ScreenProtect].
class SecureScreen extends StatefulWidget {
  const SecureScreen({super.key, required this.child});

  final Widget child;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

class _SecureScreenState extends State<SecureScreen> {
  @override
  void initState() {
    super.initState();
    ScreenProtect.secure();
  }

  @override
  void dispose() {
    if (ScreenProtect.onScreenshot == _showWarning) ScreenProtect.onScreenshot = null;
    ScreenProtect.unsecure();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Only iOS sends onScreenshot (FLAG_SECURE blocks the shot on Android), but registering
    // unconditionally keeps the flow testable off-device.
    ScreenProtect.onScreenshot = _showWarning;
    return widget.child;
  }

  void _showWarning() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final t = Localizations.of<EdmnLocalizations>(context, EdmnLocalizations);
    if (messenger == null || t == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.screenshotWarning), duration: const Duration(seconds: 4)));
  }
}
