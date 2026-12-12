import 'package:edmn_api/admin.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/widgets.dart';

import 'net/cert_pins.dart';
import 'push/firebase_push_service.dart';
import 'push/push_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final buildConfigProvider = Provider<BuildConfig>((ref) => BuildConfig.fromDefines());

/// SEC-194: shows the server's CAPTCHA challenge (a web view of the server-hosted page) and returns its token. Tests override it.
final captchaSolverProvider = Provider<CaptchaSolver>((ref) => showCaptchaChallenge);
final telemetryProvider = Provider<Telemetry>((ref) => Telemetry());

/// Admin credentials: own namespace, never shared with the Customer App.
final sessionStoreProvider = Provider<SessionStore>((ref) => SecureSessionStore(namespace: 'edmn.admin'));

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(
    config: ref.watch(buildConfigProvider),
    store: ref.watch(sessionStoreProvider),
    refreshPath: AdminApiPaths.adminRefreshToken.path,
    telemetry: ref.watch(telemetryProvider),
    // MOBILE-REL-01 (SEC-163) + FIX-PIN-01: SPKI pinning per host when EDMN_ADMIN_CERT_PINS is set at
    // build time; a production build without pins refuses every connection instead of running unpinned.
    adapter: buildPinnedAdapter(production: ref.watch(buildConfigProvider).isProduction),
  );
  client.onSessionEnded = () => ref.read(adminSessionProvider.notifier).set(AdminSessionState.signedOut);
  return client;
});

final adminApiProvider = Provider<AdminApi>((ref) => AdminApi(ref.watch(apiClientProvider)));

/// PKG-APP-ESSENTIALS-01: staff device push. Builds without Firebase credentials get the
/// unavailable service (fails closed — no prompt, no token). The Firebase impl is selected at
/// build time by the EDMN_PUSH_FIREBASE dart-define (CI sets it only when the google-services
/// files exist, passing the ADMIN app's Firebase values).
final devicePushServiceProvider = Provider<DevicePushService>((_) => _devicePushService);

/// Resolved once at startup. Set before runApp in main().
DevicePushService _devicePushService = const UnavailableDevicePushService();

/// Called from main() before runApp. Without the define this is a no-op.
Future<void> initDevicePushService() async {
  const enabled = bool.fromEnvironment('EDMN_PUSH_FIREBASE');
  if (!enabled) return;
  _devicePushService = await FirebaseDevicePushService.create() ?? const UnavailableDevicePushService();
}

final pushSyncProvider = Provider<PushSync>((ref) {
  final sync = PushSync(api: ref.watch(adminApiProvider), service: ref.watch(devicePushServiceProvider), idempotencyKey: newIdempotencyKey);
  ref.onDispose(sync.dispose);
  return sync;
});

class LocaleController extends Notifier<Locale> {
  @override
  Locale build() => EdmnLocales.fallback;
  void set(Locale l) => state = l;
}

final localeProvider = NotifierProvider<LocaleController, Locale>(LocaleController.new);

/// signedOut → (password) → needsMfa → (TOTP) → ready. Every admin API is refused by the server before `ready`.
enum AdminSessionState { signedOut, needsMfa, ready }

class AdminSession extends Notifier<AdminSessionState> {
  @override
  AdminSessionState build() => AdminSessionState.signedOut;
  void set(AdminSessionState s) => state = s;
}

final adminSessionProvider = NotifierProvider<AdminSession, AdminSessionState>(AdminSession.new);

/// Whether the account still has to enrol an authenticator (from the login response or the profile).
///
/// FIX-TOTP-01: the default is "not enrolled". Assuming the opposite let a restored session skip the
/// enrolment screen and sit on a code field the account could not satisfy; the real state is read from the
/// server before any decision (see MfaScreen).
class TotpEnrolled extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final totpEnrolledProvider = NotifierProvider<TotpEnrolled, bool>(TotpEnrolled.new);
