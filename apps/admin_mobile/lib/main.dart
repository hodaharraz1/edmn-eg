import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';
import 'src/providers.dart';

/// EDMN Admin App — a separate binary and identity from the Customer App. Build per environment:
///   flutter run --dart-define=EDMN_ENV=local|staging|production [--dart-define=EDMN_API_BASE_URL=...]
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PKG-APP-ESSENTIALS-01: resolve the staff push driver (no-op without the EDMN_PUSH_FIREBASE define).
  await initDevicePushService();
  runApp(const ProviderScope(child: AdminApp()));
}
