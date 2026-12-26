import 'package:edmn_api/admin.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers.dart';
import '../monitoring/monitoring_screens.dart';

final adminProfileProvider = FutureProvider<Profile>((ref) => ref.watch(adminApiProvider).me());

/// Phase 1 home: who am I, what may I do (server permissions), my sessions and account security. Operational
/// modules (KPIs, reports, exports, fees, settings, content, system health — Phase 0 decision 10) arrive in Phase 2 on
/// top of this shell; the app never shows a module the server would refuse.
class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final me = ref.watch(adminProfileProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.appNameAdmin), actions: [
        IconButton(
          tooltip: t.language,
          icon: const Icon(Icons.translate),
          onPressed: () => ref.read(localeProvider.notifier).set(ref.read(localeProvider).languageCode == 'ar' ? EdmnLocales.english : EdmnLocales.arabic),
        ),
        IconButton(
          tooltip: t.signOut,
          icon: const Icon(Icons.logout),
          onPressed: () async {
            // PKG-APP-ESSENTIALS-01: forget this staff device's push token BEFORE the session ends.
            await ref.read(pushSyncProvider).onSignedOut().catchError((_) {});
            // FIX-SIGNOUT-01: the local session is cleared in every case (the API clears it even when the
            // server call fails). A server failure is no longer swallowed: the user is told the server
            // session may still be open, instead of a silent sign-out that looks complete.
            Object? failure;
            try {
              await ref.read(adminApiProvider).logout();
            } catch (e) {
              failure = e;
            }
            ref.read(adminSessionProvider.notifier).set(AdminSessionState.signedOut);
            if (failure != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(context, failure))));
            }
          },
        ),
      ]),
      body: me.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(adminProfileProvider)),
        data: (p) {
          final canRevoke = p.permissions.contains('customers.manage') || p.permissions.contains('roles.manage');
          return ListView(children: [
            ListTile(title: Text(p.fullName, style: Theme.of(context).textTheme.titleLarge), subtitle: Text(p.email ?? '')),
            if (p.permissions.contains('dashboard.view'))
              ListTile(
                key: const Key('open-dashboard'),
                leading: const Icon(Icons.dashboard_outlined),
                title: Text(t.adminDashboard),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/dashboard'),
              ),
            ListTile(leading: const Icon(Icons.verified_user), title: Text(t.permissions), trailing: Text('${p.permissions.length}', key: const Key('permission-count'))),
            // Monitoring: an entry appears only when the server-issued profile carries that screen's permission.
            for (final spec in monitorSpecs)
              if (spec.allowedFor(p.permissions))
                ListTile(
                  key: Key('open-${spec.path}'),
                  leading: Icon(spec.icon),
                  title: Text(spec.title(t)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(spec.path),
                ),
            if (p.permissions.contains('safety.review'))
              ListTile(
                key: const Key('open-safety'),
                leading: const Icon(Icons.flag_outlined),
                title: Text(t.adminSafetyReports),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/safety'),
              ),
            if (canRevoke)
              ListTile(
                key: const Key('revoke-user-sessions'),
                leading: const Icon(Icons.phonelink_erase),
                title: Text(t.signOutOtherDevices),
                onTap: () => context.push('/security/revoke-sessions'),
              ),
          ]);
        },
      ),
    );
  }
}
