import 'dart:io';

import 'package:edmn_customer/src/common/category_images.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-CATEGORIES-01: every top-level category from the seed
/// (src/server/db/seed/reference.ts) has a bundled, licence-verified photo
/// (docs/CATEGORY_IMAGES.md); anything else falls back to the icon tile.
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
  ];

  test('every seed top-level category has a photo asset that exists on disk', () {
    for (final slug in seedTopLevel) {
      final image = categoryImage(slug);
      expect(image, isA<AssetImage>(), reason: '$slug should have a bundled photo');
      final path = (image! as AssetImage).assetName;
      expect(path, 'assets/categories/$slug.jpg');
      expect(File(path).existsSync(), isTrue, reason: '$path must be bundled');
    }
    expect(categoryImageSlugs.length, seedTopLevel.length,
        reason: 'no extra photos beyond the seed top-level categories');
  });

  test('unknown slugs and null keep the icon tile', () {
    expect(categoryImage('gaming'), isNull);
    expect(categoryImage('kitchen-appliances'), isNull); // subcategory: icon tile
    expect(categoryImage(null), isNull);
  });
}
