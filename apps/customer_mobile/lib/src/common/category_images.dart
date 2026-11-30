import 'package:flutter/material.dart';

/// Real photo per category slug (PKG-CATEGORIES-01 top level, PKG-CATEGORIES-02
/// expanded taxonomy). Photos are bundled under `assets/categories/`. Every image
/// is licence-verified (CC0 1.0 or Public Domain Mark 1.0, no people, no Gulf
/// imagery) - the full per-image source, licence and verification trail lives in
/// `docs/CATEGORY_IMAGES.md`. Categories with no bundled photo keep the icon tile.
ImageProvider? categoryImage(String? slug) {
  // The «أخرى في …» bucket reuses its parent category's photo (PKG-CATEGORIES-02 addendum).
  final asset = _categoryAssets[slug] ?? (slug != null && slug.endsWith('-other') ? _categoryAssets[slug.substring(0, slug.length - 6)] : null);
  return asset == null ? null : AssetImage(asset);
}

const Map<String, String> _categoryAssets = {
  'ac-fans': 'assets/categories/ac-fans.jpg',
  'appliances': 'assets/categories/appliances.jpg',
  'art-supplies': 'assets/categories/art-supplies.jpg',
  'automotive': 'assets/categories/automotive.jpg',
  'baby': 'assets/categories/baby.jpg',
  'bags': 'assets/categories/bags.jpg',
  'bbq-outdoor': 'assets/categories/bbq-outdoor.jpg',
  'beauty': 'assets/categories/beauty.jpg',
  'bedding-bath': 'assets/categories/bedding-bath.jpg',
  'books': 'assets/categories/books.jpg',
  'carpets-rugs': 'assets/categories/carpets-rugs.jpg',
  'cleaning-tools': 'assets/categories/cleaning-tools.jpg',
  'collectibles': 'assets/categories/collectibles.jpg',
  'craft-materials': 'assets/categories/craft-materials.jpg',
  'electronics': 'assets/categories/electronics.jpg',
  'fashion': 'assets/categories/fashion.jpg',
  'garden': 'assets/categories/garden.jpg',
  'gardening-tools': 'assets/categories/gardening-tools.jpg',
  'groceries': 'assets/categories/groceries.jpg',
  'hand-tools': 'assets/categories/hand-tools.jpg',
  'health': 'assets/categories/health.jpg',
  'hobbies-crafts': 'assets/categories/hobbies-crafts.jpg',
  'home': 'assets/categories/home.jpg',
  'jewelry-accessories': 'assets/categories/jewelry-accessories.jpg',
  'lighting': 'assets/categories/lighting.jpg',
  'luggage': 'assets/categories/luggage.jpg',
  'makeup': 'assets/categories/makeup.jpg',
  'mens-grooming': 'assets/categories/mens-grooming.jpg',
  'musical-instruments': 'assets/categories/musical-instruments.jpg',
  'networking': 'assets/categories/networking.jpg',
  'office-furniture': 'assets/categories/office-furniture.jpg',
  'office-school': 'assets/categories/office-school.jpg',
  'office-supplies': 'assets/categories/office-supplies.jpg',
  'oils-fluids': 'assets/categories/oils-fluids.jpg',
  'outdoor-furniture': 'assets/categories/outdoor-furniture.jpg',
  'paints': 'assets/categories/paints.jpg',
  'pc-components': 'assets/categories/pc-components.jpg',
  'personal-care': 'assets/categories/personal-care.jpg',
  'personal-care-appliances': 'assets/categories/personal-care-appliances.jpg',
  'pet-supplies': 'assets/categories/pet-supplies.jpg',
  'plumbing': 'assets/categories/plumbing.jpg',
  'pots-artificial-plants': 'assets/categories/pots-artificial-plants.jpg',
  'power-tools': 'assets/categories/power-tools.jpg',
  'printers-ink': 'assets/categories/printers-ink.jpg',
  'school-bags': 'assets/categories/school-bags.jpg',
  'school-supplies': 'assets/categories/school-supplies.jpg',
  'snacks-sweets': 'assets/categories/snacks-sweets.jpg',
  'sports': 'assets/categories/sports.jpg',
  'storage-devices': 'assets/categories/storage-devices.jpg',
  'swimming': 'assets/categories/swimming.jpg',
  'tools-diy': 'assets/categories/tools-diy.jpg',
  'toys': 'assets/categories/toys.jpg',
};

/// Test hook: the slugs that have a bundled photo.
Iterable<String> get categoryImageSlugs => _categoryAssets.keys;
