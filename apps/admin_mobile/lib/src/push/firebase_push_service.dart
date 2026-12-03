import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_service.dart';

/// PKG-APP-ESSENTIALS-01 — the live push driver for the ADMIN app (FCM on Android AND iOS).
///
/// Selected by `devicePushServiceProvider` only when built with `--dart-define=EDMN_PUSH_FIREBASE=1`
/// AND the build-time Firebase options (`FIREBASE_OPTION_*` dart-defines written by CI from GitHub
/// Secrets — never a real value in the repo). The admin app is its own Firebase app: CI passes the
/// ADMIN app's values for the same define names. Without the define the app keeps the fail-closed
/// [UnavailableDevicePushService] and this class is never constructed.
class FirebaseDevicePushService implements DevicePushService {
  FirebaseDevicePushService._(this._messaging);

  final FirebaseMessaging _messaging;

  /// Builds the service from build-time options, or null when they are incomplete (fail closed).
  static Future<DevicePushService?> create() async {
    const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    const appId = String.fromEnvironment('FIREBASE_APP_ID');
    const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
    if (projectId.isEmpty || apiKey.isEmpty || appId.isEmpty || senderId.isEmpty) return null;
    await Firebase.initializeApp(
      options: const FirebaseOptions(apiKey: apiKey, appId: appId, messagingSenderId: senderId, projectId: projectId),
    );
    return FirebaseDevicePushService._(FirebaseMessaging.instance);
  }

  static PushPermission _permission(NotificationSettings s) => switch (s.authorizationStatus) {
        AuthorizationStatus.authorized || AuthorizationStatus.provisional => PushPermission.granted,
        AuthorizationStatus.notDetermined => PushPermission.notDetermined,
        _ => PushPermission.denied,
      };

  static DevicePushMessage _message(RemoteMessage m) => DevicePushMessage(
        title: m.notification?.title ?? '',
        body: m.notification?.body ?? '',
        data: m.data.map((k, v) => MapEntry(k, '$v')),
      );

  @override
  bool get isAvailable => true;

  @override
  Future<PushPermission> permissionStatus() async => _permission(await _messaging.getNotificationSettings());

  @override
  Future<PushPermission> requestPermission() async => _permission(await _messaging.requestPermission());

  // The server contract is the FCM REGISTRATION TOKEN. The v17 register()/onRegistered model issues
  // a Firebase Installation ID instead — a different send target the server does not know — so the
  // token APIs stay until the server side moves (same choice as the customer app).
  @override
  // ignore: deprecated_member_use
  Future<String?> currentToken() => _messaging.getToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<DevicePushMessage> get onForegroundMessage => FirebaseMessaging.onMessage.map(_message);

  @override
  Stream<DevicePushMessage> get onMessageTap => FirebaseMessaging.onMessageOpenedApp.map(_message);

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();
}
