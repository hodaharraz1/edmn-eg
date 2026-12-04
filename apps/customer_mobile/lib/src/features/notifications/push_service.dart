import 'dart:async';

import 'package:edmn_api/mobile.dart';

/// PKG-APP-ESSENTIALS-01 — device push in the customer app.
///
/// The service is an abstraction so tests, previews and builds WITHOUT the Firebase config never touch
/// firebase_messaging: a build with no push credentials gets [UnavailableDevicePushService], which fails
/// closed (no permission prompt, no token, no banner) exactly like a server with the master switch OFF.
/// The real FirebaseDevicePushService ships behind the EDMN_PUSH_FIREBASE dart-define (the CI workflows
/// set it only when the google-services files come from Secrets).

/// One delivered push notification.
class DevicePushMessage {
  const DevicePushMessage({required this.title, required this.body, this.data = const {}});
  final String title;
  final String body;

  /// Server payload: `event` always, `link` (web/app path) when the notification has one — tap routing.
  final Map<String, String> data;

  /// The in-app route a tap should open (from `data.link`), or null when there is none.
  String? get link => data['link'];
}

enum PushPermission { granted, denied, notDetermined }

abstract class DevicePushService {
  /// False in builds without push credentials: every other member is then a safe no-op.
  bool get isAvailable;
  Future<PushPermission> permissionStatus();

  /// Shows the OS prompt. The app calls this ONLY from the explainer moments (after the first order /
  /// deal, or from notification settings) — never on app start.
  Future<PushPermission> requestPermission();
  Future<String?> currentToken();
  Stream<String> get onTokenRefresh;

  /// A push arrived while the app is open (show the in-app banner).
  Stream<DevicePushMessage> get onForegroundMessage;

  /// The user tapped a notification (app in background/terminated) — route to [DevicePushMessage.link].
  Stream<DevicePushMessage> get onMessageTap;

  /// Removes the token on this device (sign-out). Server-side removal happens via the API.
  Future<void> deleteToken();
}

/// Builds without push credentials: fail closed, never prompt.
class UnavailableDevicePushService implements DevicePushService {
  const UnavailableDevicePushService();
  @override
  bool get isAvailable => false;
  @override
  Future<PushPermission> permissionStatus() async => PushPermission.denied;
  @override
  Future<PushPermission> requestPermission() async => PushPermission.denied;
  @override
  Future<String?> currentToken() async => null;
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<DevicePushMessage> get onForegroundMessage => const Stream.empty();
  @override
  Stream<DevicePushMessage> get onMessageTap => const Stream.empty();
  @override
  Future<void> deleteToken() async {}
}

/// Test double: scripted permission and token, controllable streams, recorded deletions.
class FakeDevicePushService implements DevicePushService {
  FakeDevicePushService({this.available = true, this.permission = PushPermission.notDetermined, this.token = 'fake-token'});

  bool available;
  PushPermission permission;
  String? token;
  int permissionRequests = 0;
  int tokenDeletions = 0;
  final refreshController = StreamController<String>.broadcast();
  final foregroundController = StreamController<DevicePushMessage>.broadcast();
  final tapController = StreamController<DevicePushMessage>.broadcast();

  @override
  bool get isAvailable => available;
  @override
  Future<PushPermission> permissionStatus() async => permission;
  @override
  Future<PushPermission> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<String?> currentToken() async => token;
  @override
  Stream<String> get onTokenRefresh => refreshController.stream;
  @override
  Stream<DevicePushMessage> get onForegroundMessage => foregroundController.stream;
  @override
  Stream<DevicePushMessage> get onMessageTap => tapController.stream;
  @override
  Future<void> deleteToken() async {
    tokenDeletions++;
    token = null;
  }

  Future<void> dispose() async {
    await refreshController.close();
    await foregroundController.close();
    await tapController.close();
  }
}

/// Keeps the server in sync with this device's push token. Never asks for permission by itself:
/// it registers only when permission is ALREADY granted (the explainer flow owns the ask).
class PushSync {
  PushSync({required this.api, required this.service, required this.idempotencyKey});

  final MobileApi api;
  final DevicePushService service;

  /// New key per call site (UUID).
  final String Function() idempotencyKey;
  StreamSubscription<String>? _refreshSub;

  /// After sign-in (and once after a granted permission prompt): register the current token and
  /// keep listening for refreshes. No-op when the build has no push credentials or permission is
  /// not granted — the server simply has no token for this device and sends nothing.
  Future<void> onSignedIn() async {
    if (!service.isAvailable) return;
    if (await service.permissionStatus() != PushPermission.granted) return;
    await registerCurrentToken();
    _refreshSub ??= service.onTokenRefresh.listen((token) async {
      await api.registerPushToken(token: token, idempotencyKey: idempotencyKey());
    });
  }

  Future<void> registerCurrentToken() async {
    final token = await service.currentToken();
    if (token == null || token.isEmpty) return;
    await api.registerPushToken(token: token, idempotencyKey: idempotencyKey());
  }

  /// On sign-out: tell the server to forget this device's token, then delete it locally.
  Future<void> onSignedOut() async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    if (!service.isAvailable) return;
    await api.unregisterPushToken(idempotencyKey: idempotencyKey());
    await service.deleteToken();
  }

  Future<void> dispose() async {
    await _refreshSub?.cancel();
    _refreshSub = null;
  }
}
