// PKG-APP-ESSENTIALS-01 — share message builders follow the owner spec:
// «شوف ده على أضمن: <name> بـ <formatEGP price> <web link>».
import 'package:edmn_core/edmn_core.dart' show formatEgp;
import 'package:edmn_design/src/l10n/edmn_localizations_ar.dart';
import 'package:edmn_design/src/l10n/edmn_localizations_en.dart';
import 'package:edmn_customer/src/common/share.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ar = EdmnLocalizationsAr();
  final en = EdmnLocalizationsEn();

  test('product share text: name + EGP price + web link, spec shape', () {
    final s = productShareText(ar, name: 'موبايل سامسونج A54', pricePiastres: 1250000, slug: 'samsung-a54');
    expect(s, 'شوف ده على أضمن: موبايل سامسونج A54 بـ ${formatEgp(1250000)} https://www.edmneg.com/product/samsung-a54');
    expect(s, contains('بـ 12,500 ج.م'));
  });

  test('product share text in English uses EGP prefix and English name', () {
    final s = productShareText(en, name: 'Samsung A54', pricePiastres: 1250000, slug: 'samsung-a54');
    expect(s, contains('EGP 12,500'));
    expect(s, endsWith('/product/samsung-a54'));
  });

  test('store share text: store name + web link', () {
    final s = storeShareText(ar, name: 'موبايلات النور', slug: 'el-nour');
    expect(s, 'شوف متجر موبايلات النور على أضمن: https://www.edmneg.com/store/el-nour');
  });

  test('deal share text: deal title + invite link', () {
    final s = dealShareText(ar, title: 'صفقة لابتوب', inviteLink: 'https://www.edmneg.com/deal/invite/abc123');
    expect(s, contains('صفقة لابتوب'));
    expect(s, endsWith('/deal/invite/abc123'));
  });

  test('fake share service records the message', () async {
    final fake = FakeShareService();
    await fake.share('x');
    expect(fake.lastText, 'x');
  });
}
