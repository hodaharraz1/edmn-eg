import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_customer/src/features/notifications/push_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-APP-ESSENTIALS-01 — token sync fails closed: nothing registers without push credentials or a
/// granted permission, sign-out forgets the token on both sides, refreshes re-register.
class _Api extends MobileApi {
  _Api() : super(ApiClient(config: _config, store: MemorySessionStore(), refreshPath: '/r', telemetry: Telemetry([])));
  final registered = <String>[];
  int unregistered = 0;
  @override
  Future<SaveMyPushTokenResponse> registerPushToken({required String token, String? provider, required String idempotencyKey}) async {
    registered.add('$token|$idempotencyKey');
    return SaveMyPushTokenResponse.fromJson(const {'registered': true, 'platform': 'ANDROID'});
  }

  @override
  Future<DeleteMyPushTokenResponse> unregisterPushToken({required String idempotencyKey}) async {
    unregistered++;
    return DeleteMyPushTokenResponse.fromJson(const {'registered': false});
  }
}

final _config = BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://10.0.2.2:3000', appVersion: 'test');
var _keySeq = 0;
String _key() => 'key-${_keySeq++}';

void main() {
  late _Api api;
  late FakeDevicePushService service;
  late PushSync sync;

  setUp(() {
    api = _Api();
    service = FakeDevicePushService();
    sync = PushSync(api: api, service: service, idempotencyKey: _key);
  });
  tearDown(() async {
    await sync.dispose();
    await service.dispose();
  });

  test('a build without push credentials registers nothing (fails closed)', () async {
    service.available = false;
    await sync.onSignedIn();
    expect(api.registered, isEmpty);
    await sync.onSignedOut();
    expect(api.unregistered, 0);
  });

  test('nothing registers before permission is granted — and no prompt happens here', () async {
    service.permission = PushPermission.notDetermined;
    await sync.onSignedIn();
    expect(api.registered, isEmpty);
    expect(service.permissionRequests, 0); // the explainer flow owns the ask, never the sync
  });

  test('granted permission registers the current token once and re-registers on refresh', () async {
    service.permission = PushPermission.granted;
    await sync.onSignedIn();
    expect(api.registered, hasLength(1));
    expect(api.registered.single, startsWith('fake-token|'));
    service.refreshController.add('refreshed-token');
    await Future<void>.delayed(Duration.zero);
    expect(api.registered.last, startsWith('refreshed-token|'));
  });

  test('an empty token registers nothing', () async {
    service.permission = PushPermission.granted;
    service.token = null;
    await sync.onSignedIn();
    expect(api.registered, isEmpty);
  });

  test('sign-out forgets the token on the server and on the device', () async {
    service.permission = PushPermission.granted;
    await sync.onSignedIn();
    await sync.onSignedOut();
    expect(api.unregistered, 1);
    expect(service.tokenDeletions, 1);
    // After sign-out the refresh listener is gone too.
    service.refreshController.add('late-token');
    await Future<void>.delayed(Duration.zero);
    expect(api.registered, hasLength(1));
  });

  test('sign-out without push credentials never calls the API', () async {
    service.available = false;
    await sync.onSignedOut();
    expect(api.unregistered, 0);
    expect(service.tokenDeletions, 0);
  });
}
