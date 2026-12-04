import 'dart:async';

import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../deep_links.dart';
import '../../providers.dart';
import '../../router.dart';
import 'push_service.dart';

/// PKG-APP-ESSENTIALS-01 — invisible host mounted above the app shell:
/// • signs the device in/out of push with the session (PushSync — never prompts by itself),
/// • routes notification taps to the matching screen (web links via the deep-link map),
/// • shows an in-app banner for pushes that arrive while the app is open.
class PushHost extends ConsumerStatefulWidget {
  const PushHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PushHost> createState() => _PushHostState();
}

class _PushHostState extends ConsumerState<PushHost> {
  StreamSubscription<DevicePushMessage>? _tapSub;
  StreamSubscription<DevicePushMessage>? _fgSub;

  @override
  void initState() {
    super.initState();
    final service = ref.read(devicePushServiceProvider);
    _tapSub = service.onMessageTap.listen(_routeTap);
    _fgSub = service.onForegroundMessage.listen(_showBanner);
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    _fgSub?.cancel();
    super.dispose();
  }

  void _routeTap(DevicePushMessage m) {
    final link = m.link;
    if (link == null || link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    // Server links are WEB paths; map them first. App-native paths (already mapped server-side) go as-is.
    final target = appLocationForWebUri(uri) ?? link;
    ref.read(routerProvider).go(target);
  }

  void _showBanner(DevicePushMessage m) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final t = EdmnLocalizations.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        key: const Key('push-banner'),
        behavior: SnackBarBehavior.floating,
        content: Text(m.title.isEmpty ? m.body : '${m.title} — ${m.body}', maxLines: 2, overflow: TextOverflow.ellipsis),
        action: m.link == null
            ? null
            : SnackBarAction(label: t.pushBannerView, onPressed: () => _routeTap(m)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(signedInProvider, (prev, signedIn) {
      final sync = ref.read(pushSyncProvider);
      if (signedIn) {
        sync.onSignedIn();
      } else if (prev == true) {
        sync.onSignedOut();
      }
    });
    return widget.child;
  }
}

/// The push-permission explainer (PKG-APP-ESSENTIALS-01). Shown ONLY at the two moments the owner
/// picked: right after the first order/deal, and from notification settings. «مش دلوقتي» is
/// remembered so an order never nags twice; settings always offers the button.
Future<void> maybeShowPushExplainer(BuildContext context, WidgetRef ref, {required bool fromSettings}) async {
  const dismissedKey = 'push_explainer_dismissed';
  final service = ref.read(devicePushServiceProvider);
  if (!service.isAvailable) return;
  if (await service.permissionStatus() != PushPermission.notDetermined) return;
  final prefs = ref.read(appPrefsProvider);
  if (!fromSettings && await prefs.read(dismissedKey) == '1') return;

  if (!context.mounted) return;
  final t = EdmnLocalizations.of(context);
  final enable = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, 0, EdmnSpacing.screen, EdmnSpacing.screen),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.pushExplainerTitle, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark)),
          const SizedBox(height: EdmnSpacing.xs),
          Text(t.pushExplainerBody, style: EdmnType.body.copyWith(color: EdmnColors.textSecondary)),
          const SizedBox(height: EdmnSpacing.md),
          FilledButton.icon(
            key: const Key('push-enable'),
            onPressed: () => Navigator.of(c).pop(true),
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(t.pushExplainerEnable),
          ),
          TextButton(
            key: const Key('push-later'),
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(t.pushExplainerLater),
          ),
        ]),
      ),
    ),
  );
  if (enable == true) {
    final granted = await service.requestPermission();
    if (granted == PushPermission.granted) await ref.read(pushSyncProvider).registerCurrentToken();
  } else if (enable == false && !fromSettings) {
    await prefs.write(dismissedKey, '1');
  }
}
