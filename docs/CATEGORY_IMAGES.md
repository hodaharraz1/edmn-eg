# Category photos (customer app)

PKG-CATEGORIES-01 (owner request 2026-11-30, iMessage): every category on the
customer app's «الأقسام» grid shows a real photo instead of an icon tile.

Bundled at `apps/customer_mobile/assets/categories/<slug>.jpg` (640×640
centre-crop JPEG, quality 74), mapped slug → asset in
`apps/customer_mobile/lib/src/common/category_images.dart`. Categories with no
bundled photo (subcategories, future slugs) keep the icon tile.

## Licence policy

Every photo is **CC0 1.0 or Public Domain Mark 1.0** — free for commercial use,
no attribution required, modification allowed. No photo shows people
(BRAND_EGYPT_MARKET_IDENTITY.md §1) or Gulf-specific imagery (§2). Candidates
that showed people, foreign-language text, or a misleading subject were
rejected during sourcing.

Sources were found through the Openverse API (api.openverse.org), which returns
the licence tag per image. Each licence was then confirmed against the source
site's own licence terms:

- **StockSnap** (stocksnap.io/license): every photo on the site is released
  under CC0 1.0.
- **rawpixel** public-domain collection (rawpixel.com): CC0, free for
  commercial use, no attribution.
- **Flickr**: the individual photo page shows "Public Domain Mark 1.0".

## Per-image record

| Slug | File | Subject | Source page | Licence | Creator (as listed) |
|---|---|---|---|---|---|
| electronics | electronics.jpg | Wireless headphones | https://stocksnap.io/photo/wireless-headphones-EXCBJA3FFQ | CC0 1.0 (StockSnap site-wide) | Burst |
| appliances | appliances.jpg | Oven control knobs | https://www.rawpixel.com/image/5940171/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) | — |
| fashion | fashion.jpg | Minimal clothes rack | https://www.rawpixel.com/image/3283850/free-photo-image-clothes-closet-dressing-room | CC0 1.0 (rawpixel public-domain collection) | — |
| home | home.jpg | Modern kitchen interior | https://www.flickr.com/photos/96511847@N04/9200419155 | Public Domain Mark 1.0 (shown on the photo page) | Foto Miki Digital |
| beauty | beauty.jpg | Makeup flat lay | https://stocksnap.io/photo/makeup-products-I8SLDUOMYC | CC0 1.0 (StockSnap site-wide) | Beauty and Fashion |
| baby | baby.jpg | Baby outfit (clothes only) | https://stocksnap.io/photo/baby-clothes-Q2NLOOVQBU | CC0 1.0 (StockSnap site-wide) | Matt Bango |
| toys | toys.jpg | Colourful building bricks | https://www.rawpixel.com/image/6113755/photo-image-public-domain-children-free | CC0 1.0 (rawpixel public-domain collection) | — |
| sports | sports.jpg | Barbell / weights | https://stocksnap.io/photo/weights-fitness-3H89EH3WIJ | CC0 1.0 (StockSnap site-wide) | Łukasz Popardowski |
| automotive | automotive.jpg | Vintage cyan car on street | https://www.rawpixel.com/image/3286816/free-photo-image-car-street-city | CC0 1.0 (rawpixel public-domain collection) | — |
| books | books.jpg | Stack of books | https://www.rawpixel.com/image/8734275/stack-book | CC0 1.0 (rawpixel public-domain collection) | — |
| pet-supplies | pet-supplies.jpg | Puppy | https://stocksnap.io/photo/puppy-dog-KOEZT7FTSR | CC0 1.0 (StockSnap site-wide) | Dana Tentis |
| health | health.jpg | Pill blister packs | https://www.rawpixel.com/image/5920306/photo-image-public-domain-free | CC0 1.0 (rawpixel public-domain collection) | — |

Attribution is not legally required for CC0/PDM; the creator column is kept as
provenance only.

## Replacing or adding a photo

1. Source a replacement under CC0 1.0 / PDM 1.0 only; verify the licence on the
   source site, not just the search index.
2. No people, no Gulf imagery, no foreign-language text in frame.
3. Export 640×640 centre-crop JPEG at quality ~74 and overwrite
   `assets/categories/<slug>.jpg`.
4. Update the row above.
