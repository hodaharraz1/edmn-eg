import 'package:flutter/material.dart';

/// Real photo per top-level category slug (PKG-CATEGORIES-01).
///
/// Photos are bundled under `assets/categories/`. Every image is licence-verified
/// (CC0 1.0 or Public Domain Mark 1.0, no people, no Gulf imagery) — the full
/// per-image source, licence and verification trail lives in
/// `docs/CATEGORY_IMAGES.md`. Categories with no bundled photo (new slugs,
/// subcategories) keep the icon tile.
ImageProvider? categoryImage(String? slug) {
  final asset = _categoryAssets[slug];
  return asset == null ? null : AssetImage(asset);
}

const Map<String, String> _categoryAssets = {
  'electronics': 'assets/categories/electronics.jpg',
  'appliances': 'assets/categories/appliances.jpg',
  'fashion': 'assets/categories/fashion.jpg',
  'home': 'assets/categories/home.jpg',
  'beauty': 'assets/categories/beauty.jpg',
  'baby': 'assets/categories/baby.jpg',
  'toys': 'assets/categories/toys.jpg',
  'sports': 'assets/categories/sports.jpg',
  'automotive': 'assets/categories/automotive.jpg',
  'books': 'assets/categories/books.jpg',
  'pet-supplies': 'assets/categories/pet-supplies.jpg',
  'health': 'assets/categories/health.jpg',
};

/// Test hook: the slugs that have a bundled photo.
Iterable<String> get categoryImageSlugs => _categoryAssets.keys;
