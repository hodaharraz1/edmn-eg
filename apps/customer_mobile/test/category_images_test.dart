import 'dart:io';

import 'package:edmn_customer/src/common/category_images.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-CATEGORIES-01: every top-level category from the seed
/// (src/server/db/seed/reference.ts) has a bundled, licence-verified photo
/// (docs/CATEGORY_IMAGES.md); anything else falls back to the icon tile.
/// PKG-CATEGORIES-02: the 5 new top-level categories and the sourced
/// subcategories have photos too.
/// PKG-CATEGORIES-03: the remaining subcategories have photos; only the
/// categories named as unsourced in the package meta (skincare, kids-fashion)
/// keep the icon tile.
void main() {
  const seedTopLevel = [
    'electronics',
    'appliances',
    'fashion',
    'home',
    'beauty',
    'baby',
    'toys',
    'sports',
    'automotive',
    'books',
    'pet-supplies',
    'health',
    // PKG-CATEGORIES-02
    'groceries',
    'tools-diy',
    'office-school',
    'hobbies-crafts',
    'garden',
  ];

  test('every seed top-level category has a photo asset that exists on disk', () {
    for (final slug in seedTopLevel) {
      final image = categoryImage(slug);
      expect(image, isA<AssetImage>(), reason: '$slug should have a bundled photo');
      final path = (image! as AssetImage).assetName;
      expect(path, 'assets/categories/$slug.jpg');
      expect(File(path).existsSync(), isTrue, reason: '$path must be bundled');
    }
  });

  test('every mapped photo asset exists and every bundled asset is mapped', () {
    for (final slug in categoryImageSlugs) {
      expect(File('assets/categories/$slug.jpg').existsSync(), isTrue,
          reason: '$slug mapped but not bundled');
    }
    final dir = Directory('assets/categories');
    final files = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last.replaceAll('.jpg', ''))
        .toSet();
    expect(files, categoryImageSlugs.toSet(),
        reason: 'bundled assets and the slug map must match exactly');
    for (final slug in categoryImageSlugs) {
      final size = File('assets/categories/$slug.jpg').lengthSync();
      final isTopLevel = seedTopLevel.contains(slug);
      if (!isTopLevel) {
        expect(size, lessThanOrEqualTo(30 * 1024),
            reason: '$slug exceeds the 30KB budget for subcategory photos');
      }
    }
  });

  test('unknown slugs and null keep the icon tile', () {
    expect(categoryImage('gaming'), isNull);
    expect(categoryImage(null), isNull);
  });

  test('PKG-CATEGORIES-03 unsourced categories keep the icon tile', () {
    // No CC0/PD-verified photo found after up to 10 query rounds each
    // (package meta names them): the icon tile renders for these two.
    for (final slug in ['skincare', 'kids-fashion']) {
      expect(categoryImage(slug), isNull, reason: '$slug should keep the icon tile');
    }
    // Categories that kept the icon tile in PKG-CATEGORIES-02 have photos now.
    for (final slug in ['beverages', 'maternity', 'smart-home', 'eyewear', 'spare-parts']) {
      expect(categoryImage(slug), isA<AssetImage>(), reason: '$slug should have a bundled photo');
    }
  });
}
