import 'dart:typed_data';

import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-CATEGORIES-01: the category grid shows a real photo per category. `EdmnCategoryItem`
/// renders the photo with the label on a bottom scrim when `image` is given, and keeps the
/// icon tile when it is not (subcategories and future slugs without a bundled photo).
Widget _app(Widget child) => MaterialApp(
      locale: EdmnLocales.arabic,
      supportedLocales: EdmnLocales.supported,
      localizationsDelegates: const [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      theme: edmnTheme(),
      home: Scaffold(body: Center(child: SizedBox(width: 120, height: 146, child: child))),
    );

/// 1x1 transparent PNG so the photo path decodes in tests.
final Uint8List _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  testWidgets('with an image the tile renders the photo and a white label, no icon', (t) async {
    await t.pumpWidget(_app(EdmnCategoryItem(
      label: 'إلكترونيات',
      icon: Icons.smartphone_outlined,
      image: MemoryImage(_png),
      onTap: () {},
    )));
    await t.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('إلكترونيات'), findsOneWidget);
    expect(find.byIcon(Icons.smartphone_outlined), findsNothing);
    final label = t.widget<Text>(find.text('إلكترونيات'));
    expect(label.style?.color, EdmnColors.onPrimary);
  });

  testWidgets('a failed photo falls back to the category icon', (t) async {
    await t.pumpWidget(_app(EdmnCategoryItem(
      label: 'إلكترونيات',
      icon: Icons.smartphone_outlined,
      image: const AssetImage('assets/does-not-exist.png'),
      onTap: () {},
    )));
    await t.pump();
    expect(find.byIcon(Icons.smartphone_outlined), findsOneWidget);
    expect(find.text('إلكترونيات'), findsOneWidget);
  });

  testWidgets('without an image the tile keeps the icon layout', (t) async {
    await t.pumpWidget(_app(EdmnCategoryItem(
      label: 'إلكترونيات',
      icon: Icons.smartphone_outlined,
      onTap: () {},
    )));
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.smartphone_outlined), findsOneWidget);
    expect(find.text('إلكترونيات'), findsOneWidget);
  });

  testWidgets('tap still fires with a photo tile', (t) async {
    var taps = 0;
    await t.pumpWidget(_app(EdmnCategoryItem(
      label: 'إلكترونيات',
      icon: Icons.smartphone_outlined,
      image: MemoryImage(_png),
      onTap: () => taps++,
    )));
    await t.tap(find.byType(EdmnCategoryItem));
    expect(taps, 1);
  });
}
