import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// PKG-MOTION-01 showcase entry: one screen with every EDMN motion widget, no network, no login, no money.
///   flutter run -t lib/motion_showcase_main.dart
void main() => runApp(const _MotionShowcaseApp());

class _MotionShowcaseApp extends StatelessWidget {
  const _MotionShowcaseApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: EdmnLocales.supported,
      localizationsDelegates: const [
        EdmnLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: edmnTheme(),
      home: const EdmnMotionShowcase(),
    );
  }
}
