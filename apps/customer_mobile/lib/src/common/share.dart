/// PKG-APP-ESSENTIALS-01 — share a product, store or protected deal.
/// Message shape per the owner spec: name (+ formatEGP price) + public web link.
library;

import 'dart:typed_data';

import 'package:edmn_core/edmn_core.dart' show formatEgp;
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Public web origin shared links point at; overridable per flavor.
String shareWebOrigin() => const String.fromEnvironment('EDMN_WEB_ORIGIN', defaultValue: 'https://www.edmneg.com');

abstract class AppShareService {
  Future<void> share(String text);
  Future<void> shareFile(Uint8List bytes, {required String fileName, required String mimeType});
}

class SharePlusService implements AppShareService {
  @override
  Future<void> share(String text) => SharePlus.instance.share(ShareParams(text: text));
  @override
  Future<void> shareFile(Uint8List bytes, {required String fileName, required String mimeType}) =>
      SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: fileName, mimeType: mimeType)], fileNameOverrides: [fileName]));
}

/// Test double: records what would have been shared.
class FakeShareService implements AppShareService {
  String? lastText;
  String? lastFileName;
  @override
  Future<void> share(String text) async => lastText = text;
  @override
  Future<void> shareFile(Uint8List bytes, {required String fileName, required String mimeType}) async => lastFileName = fileName;
}

final shareServiceProvider = Provider<AppShareService>((_) => SharePlusService());

String productShareText(EdmnLocalizations t, {required String name, required int pricePiastres, required String slug}) =>
    t.shareProductText(name, formatEgp(pricePiastres, languageCode: t.localeName), '${shareWebOrigin()}/product/$slug');

String storeShareText(EdmnLocalizations t, {required String name, required String slug}) =>
    t.shareStoreText(name, '${shareWebOrigin()}/store/$slug');

String dealShareText(EdmnLocalizations t, {required String title, required String inviteLink}) =>
    t.shareDealText(title, inviteLink);
