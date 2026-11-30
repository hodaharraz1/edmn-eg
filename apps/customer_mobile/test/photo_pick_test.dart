import 'dart:typed_data';

import 'package:edmn_design/edmn_design.dart';
import 'package:edmn_customer/src/common/file_pick.dart';
import 'package:edmn_customer/src/common/photo_pick.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// PKG-APP-ESSENTIALS-01 — the client photo pipeline: resize to ≤1600, JPEG q80, ALL EXIF gone
/// (the GPS block above all), non-image refused. The server re-does all of this as a second layer.
Uint8List jpegWithGps({int width = 800, int height = 600}) {
  final image = img.Image(width: width, height: height)..clear(img.ColorRgb8(90, 60, 30));
  image.exif.imageIfd['Make'] = 'TestPhone';
  image.exif.gpsIfd['GPSLatitudeRef'] = 'N';
  image.exif.gpsIfd['GPSVersionID'] = img.IfdByteValue.list(Uint8List.fromList([2, 3, 0, 0]));
  return Uint8List.fromList(img.encodeJpg(image));
}

void main() {
  test('preparePhoto strips every EXIF byte — including GPS', () {
    final out = preparePhoto(jpegWithGps());
    final decoded = img.decodeJpg(out)!;
    expect(decoded.exif.imageIfd.keys, isEmpty);
    expect(decoded.exif.gpsIfd.keys, isEmpty);
  });

  test('preparePhoto bounds the longest side to 1600 and keeps the aspect ratio', () {
    final big = img.Image(width: 4000, height: 2000)..clear(img.ColorRgb8(1, 2, 3));
    final out = preparePhoto(Uint8List.fromList(img.encodeJpg(big)));
    final decoded = img.decodeJpg(out)!;
    expect(decoded.width, 1600);
    expect(decoded.height, 800);
  });

  test('a small photo is not enlarged', () {
    final out = preparePhoto(jpegWithGps(width: 400, height: 300));
    final decoded = img.decodeJpg(out)!;
    expect(decoded.width, 400);
  });

  test('non-image bytes are refused', () {
    expect(() => preparePhoto(Uint8List.fromList('<html>nope</html>'.codeUnits)), throwsFormatException);
  });

  testWidgets('the source sheet offers «صوّر دلوقتي» then routes to the camera service', (tester) async {
    final fake = FakePhotoPickerService(captureBytes: jpegWithGps());
    PickedFileProbe probe = PickedFileProbe();
    await tester.pumpWidget(ProviderScope(
      overrides: [photoPickerProvider.overrideWithValue(fake)],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: EdmnLocales.supported,
        localizationsDelegates: const [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Consumer(builder: (context, ref, _) {
          return Scaffold(
            body: FilledButton(
              onPressed: () async => probe.file = await pickPhoto(context, ref),
              child: const Text('go'),
            ),
          );
        }),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo-capture')), findsOneWidget);
    expect(find.byKey(const Key('photo-gallery')), findsOneWidget);
    await tester.tap(find.byKey(const Key('photo-capture')));
    await tester.pumpAndSettle();
    expect(fake.captures, 1);
    expect(probe.file, isNotNull);
    // The returned bytes went through the pipeline (no EXIF).
    expect(img.decodeJpg(probe.file!.bytes)!.exif.gpsIfd.keys, isEmpty);
  });

  testWidgets('the gallery option routes to the gallery service; cancel returns null', (tester) async {
    final fake = FakePhotoPickerService(galleryBytes: jpegWithGps());
    PickedFileProbe probe = PickedFileProbe();
    await tester.pumpWidget(ProviderScope(
      overrides: [photoPickerProvider.overrideWithValue(fake)],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: EdmnLocales.supported,
        localizationsDelegates: const [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Consumer(builder: (context, ref, _) {
          return Scaffold(
            body: FilledButton(
              onPressed: () async => probe.file = await pickPhoto(context, ref),
              child: const Text('go'),
            ),
          );
        }),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photo-gallery')));
    await tester.pumpAndSettle();
    expect(fake.galleryPicks, 1);
    expect(fake.captures, 0);
    expect(probe.file, isNotNull);

    // Sheet dismissed without a choice → null, no service call.
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(fake.galleryPicks, 1);
    expect(fake.captures, 0);
  });
}

class PickedFileProbe {
  PickedFile? file;
}
