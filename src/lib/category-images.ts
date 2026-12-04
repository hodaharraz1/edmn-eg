/**
 * Bundled licence-verified category photos (CC0 / Public Domain, reviewed in
 * docs/CATEGORY_IMAGES.md). Top-level categories only; returns null when a
 * category has no bundled photo so callers keep the icon tile.
 */

const CATEGORY_PHOTOS: Record<string, string> = {
  'appliances': '/images/categories/appliances.jpg',
  'automotive': '/images/categories/automotive.jpg',
  'baby': '/images/categories/baby.jpg',
  'beauty': '/images/categories/beauty.jpg',
  'books': '/images/categories/books.jpg',
  'electronics': '/images/categories/electronics.jpg',
  'fashion': '/images/categories/fashion.jpg',
  'garden': '/images/categories/garden.jpg',
  'groceries': '/images/categories/groceries.jpg',
  'health': '/images/categories/health.jpg',
  'hobbies-crafts': '/images/categories/hobbies-crafts.jpg',
  'home': '/images/categories/home.jpg',
  'office-school': '/images/categories/office-school.jpg',
  'pet-supplies': '/images/categories/pet-supplies.jpg',
  'sports': '/images/categories/sports.jpg',
  'tools-diy': '/images/categories/tools-diy.jpg',
  'toys': '/images/categories/toys.jpg',
};

export function categoryImageSrc(slug: string): string | null {
  // The «أخرى في …» bucket reuses its parent category's photo (PKG-CATEGORIES-02 addendum).
  return CATEGORY_PHOTOS[slug] ?? (slug.endsWith('-other') ? (CATEGORY_PHOTOS[slug.slice(0, -6)] ?? null) : null);
}
