import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:edmn_customer/src/features/notifications/push_host.dart';
import 'package:edmn_customer/src/features/notifications/push_service.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:edmn_customer/src/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-APP-ESSENTIALS-01 — the explainer shows only at the owner's two moments and remembers
/// «مش دلوقتي»; enabling registers the token; a notification tap routes through the deep-link map.
class _Api extends MobileApi {
  _Api() : super(ApiClient(config: BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://10.0.2.2:3000', appVersion: 'test'), store: MemorySessionStore(), refreshPath: '/r', telemetry: Telemetry([])));
  final registered = <String>[];
  @override
  Future<SaveMyPushTokenResponse> registerPushToken({required String token, String? provider, required String idempotencyKey}) async {
    registered.add(token);
    return SaveMyPushTokenResponse.fromJson(const {'registered': true, 'platform': 'ANDROID'});
  }
}

void main() {
  late _Api api;
  late FakeDevicePushService service;

  setUp(() {
    api = _Api();
    service = FakeDevicePushService();
  });
  tearDown(() => service.dispose());

  Future<WidgetRef> pump(WidgetTester tester, {AppPrefs? prefs}) async {
    late WidgetRef out;
    final app = ProviderScope(
      overrides: [
        devicePushServiceProvider.overrideWithValue(service),
        mobileApiProvider.overrideWithValue(api),
        appPrefsProvider.overrideWithValue(prefs ?? MemoryAppPrefs({})),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: EdmnLocales.supported,
        localizationsDelegates: const [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Consumer(builder: (context, ref, _) {
          out = ref;
          return const Scaffold(body: Text('host'));
        }),
      ),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('the explainer shows, «مش دلوقتي» is remembered, and it never re-asks after an order', (tester) async {
    final prefs = MemoryAppPrefs({});
    final ref = await pump(tester, prefs: prefs);
    final ctx = tester.element(find.text('host'));
    var f = maybeShowPushExplainer(ctx, ref, fromSettings: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push-later')), findsOneWidget);
    expect(service.permissionRequests, 0); // the sheet never asks the OS by itself

    await tester.tap(find.byKey(const Key('push-later')));
    await tester.pumpAndSettle();
    await f;
    expect(await prefs.read('push_explainer_dismissed'), '1');

    await maybeShowPushExplainer(ctx, ref, fromSettings: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push-later')), findsNothing); // dismissed: no nagging

    // …but settings always offers it.
    f = maybeShowPushExplainer(ctx, ref, fromSettings: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push-later')), findsOneWidget);
    await tester.tap(find.byKey(const Key('push-later')));
    await tester.pumpAndSettle();
    await f;
  });

  testWidgets('enabling asks the OS once and registers the token when granted', (tester) async {
    service.permission = PushPermission.notDetermined;
    final ref = await pump(tester);
    final f = maybeShowPushExplainer(tester.element(find.text('host')), ref, fromSettings: true);
    await tester.pumpAndSettle();
    service.permission = PushPermission.granted; // the OS answer
    await tester.tap(find.byKey(const Key('push-enable')));
    await tester.pumpAndSettle();
    await f;
    expect(service.permissionRequests, 1);
    expect(api.registered, ['fake-token']);
  });

  testWidgets('an unavailable service (build without credentials) never shows the explainer', (tester) async {
    service.available = false;
    final ref = await pump(tester);
    await maybeShowPushExplainer(tester.element(find.text('host')), ref, fromSettings: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push-later')), findsNothing);
  });

  testWidgets('a notification tap routes a web link through the deep-link map', (tester) async {
    // Minimal router (the app's real one has a splash animation that never settles in tests);
    // PushHost reads whatever routerProvider exposes.
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (c, s) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/orders/:id', builder: (c, s) => Scaffold(body: Text('order ${s.pathParameters['id']}'))),
    ]);
    addTearDown(router.dispose);
    final container = ProviderContainer(overrides: [
      devicePushServiceProvider.overrideWithValue(service),
      mobileApiProvider.overrideWithValue(api),
      appPrefsProvider.overrideWithValue(MemoryAppPrefs({})),
      routerProvider.overrideWithValue(router),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        locale: const Locale('ar'),
        supportedLocales: EdmnLocales.supported,
        localizationsDelegates: const [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        routerConfig: router,
        builder: (context, child) => PushHost(child: child ?? const SizedBox()),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    service.tapController.add(const DevicePushMessage(title: 't', body: 'b', data: {'event': 'ORDER_CREATED', 'link': '/account/orders/EDMN-1'}));
    await tester.pumpAndSettle();
    expect(find.text('order EDMN-1'), findsOneWidget);
  });
}
