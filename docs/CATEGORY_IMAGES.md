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

---

PKG-CATEGORIES-02 (owner request 2026-11-30, iMessage): 40 further photos for
the expanded taxonomy (5 new top-level categories + 35 subcategories), bundled
at `apps/customer_mobile/assets/categories/<slug>.jpg` (480×360 JPEG, ≤30 KB)
and shown on subcategory image cards; the same 480×360 files power the web
category photos under `public/images/categories/` (all 17 top-level
categories). The 20 remaining new subcategories keep the icon tile until a
verified photo ships (listed in the package meta). Same licence policy and
verification method as above; licences re-verified against the source sites on
2026-11-30.

| Slug | File | Subject | Source page | Licence |
|---|---|---|---|---|
| ac-fans | ac-fans.jpg | Electric fan png sticker illustration | https://www.rawpixel.com/image/6290334/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| art-supplies | art-supplies.jpg | Paint brush, art supplies | https://www.rawpixel.com/image/6020430/photo-image-background-public-domain-arts | CC0 1.0 (rawpixel public-domain collection) |
| bags | bags.jpg | Free luxurious handbag image | https://www.rawpixel.com/image/5921479/photo-image-public-domain-shadow-black | CC0 1.0 (rawpixel public-domain collection) |
| bbq-outdoor | bbq-outdoor.jpg | Free beef meat barbecue grill | https://www.rawpixel.com/image/5925364/photo-image-public-domain-leaf-smoke | CC0 1.0 (rawpixel public-domain collection) |
| bedding-bath | bedding-bath.jpg | Bath towels | https://www.rawpixel.com/image/5921967/bath-towels-free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| carpets-rugs | carpets-rugs.jpg | Lavar Kirman Carpet (last quarter | https://www.rawpixel.com/image/9777724/lavar-kirman-carpet-last-quarter-19th-century | CC0 1.0 (rawpixel public-domain collection) |
| cleaning-tools | cleaning-tools.jpg | Broom png sticker, cleaning tool | https://www.rawpixel.com/image/6332507/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| collectibles | collectibles.jpg | Turkey, 5 Piastres, series Coins | https://www.rawpixel.com/image/7906086/image-background-person-art | CC0 1.0 (rawpixel public-domain collection) |
| craft-materials | craft-materials.jpg | wool-1016722 | https://www.flickr.com/photos/28826830@N00/31054130942 | CC0 1.0 (shown on the photo page) |
| garden | garden.jpg | Vegetable Garden | https://stocksnap.io/photo/vegetable-garden-LGNABNUOFF | CC0 1.0 (StockSnap site-wide) |
| gardening-tools | gardening-tools.jpg | Wood handle shovels, garden tool | https://www.rawpixel.com/image/9648702/wood-handle-shovels-garden-tool | CC0 1.0 (rawpixel public-domain collection) |
| groceries | groceries.jpg | — | https://www.rawpixel.com/image/5957769/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| hand-tools | hand-tools.jpg | Breeuw- of kalfaatijzer met rond handvat knop, anonymous, c. 1590 - c. 1596 | https://www.rijksmuseum.nl/en/collection/NG-NM-7772-1 | CC0 1.0 |
| hobbies-crafts | hobbies-crafts.jpg | Accessories Button | https://stocksnap.io/photo/accessories-button-QTCIRVEBNA | CC0 1.0 (StockSnap site-wide) |
| jewelry-accessories | jewelry-accessories.jpg | Crown Tiara | https://stocksnap.io/photo/crown-tiara-K1FZDLH906 | CC0 1.0 (StockSnap site-wide) |
| lighting | lighting.jpg | Light bulbs background | https://www.rawpixel.com/image/5905648/photo-image-background-light-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| luggage | luggage.jpg | Still Items | https://stocksnap.io/photo/still-items-FLI26W5VXU | CC0 1.0 (StockSnap site-wide) |
| makeup | makeup.jpg | Makeup Brush | https://stocksnap.io/photo/makeup-brush-PZ0Z7K0JRR | CC0 1.0 (StockSnap site-wide) |
| mens-grooming | mens-grooming.jpg | Scissors Comb | https://stocksnap.io/photo/scissors-comb-A5M4RVGZKE | CC0 1.0 (StockSnap site-wide) |
| musical-instruments | musical-instruments.jpg | Guitar Music | https://stocksnap.io/photo/guitar-music-8N3NW8ZGRT | CC0 1.0 (StockSnap site-wide) |
| networking | networking.jpg | Free cable modem image | https://www.rawpixel.com/image/5914194/image-public-domain-black-technology | CC0 1.0 (rawpixel public-domain collection) |
| office-furniture | office-furniture.jpg | Office Desk | https://stocksnap.io/photo/office-desk-N7FUTW0RY5 | CC0 1.0 (StockSnap site-wide) |
| office-school | office-school.jpg | Laptop on a work desk | https://www.rawpixel.com/image/432084/free-photo-image-office-home-digital | CC0 1.0 (rawpixel public-domain collection) |
| office-supplies | office-supplies.jpg | Stapler image | https://www.rawpixel.com/image/6031877/stapler-image-free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| oils-fluids | oils-fluids.jpg | Olive oil bottles | https://www.rawpixel.com/image/6037430/photo-image-public-domain-free-olive | CC0 1.0 (rawpixel public-domain collection) |
| outdoor-furniture | outdoor-furniture.jpg | Vajrasattva (holding a vajra and bell) statue, glass lantern, under the sea foam green umbrella, mosquito net, patio furniture, staying cool on a hot summer day, A Garden for the Buddha, Seattle, Washington, USA | https://www.flickr.com/photos/71401718@N00/9463106570 | CC0 1.0 (shown on the photo page) |
| paints | paints.jpg | Paint Brushes | https://stocksnap.io/photo/paint-brushes-AQ051P63XP | CC0 1.0 (StockSnap site-wide) |
| pc-components | pc-components.jpg | Sempron 64 2600+ | https://www.flickr.com/photos/51314820@N00/132223879 | CC0 1.0 (shown on the photo page) |
| personal-care | personal-care.jpg | Bath Soap | https://stocksnap.io/photo/bath-soap-BAP2TUBT3D | CC0 1.0 (StockSnap site-wide) |
| personal-care-appliances | personal-care-appliances.jpg | Free electric shaver image | https://www.rawpixel.com/image/5902320/photo-image-background-public-domain-free | CC0 1.0 (rawpixel public-domain collection) |
| plumbing | plumbing.jpg | Pipes Industrial | https://www.rawpixel.com/image/5967119/pipes-industrial | CC0 1.0 (rawpixel public-domain collection) |
| pots-artificial-plants | pots-artificial-plants.jpg | Rosie enjoying A Garden for the Buddha in her own way, munching spring grass, potted plants, lotus fountain, shells, Statue of Lord Buddha, bamboo fence, tulips, lights, Seattle, Washington, USA | https://www.flickr.com/photos/71401718@N00/8673438907 | CC0 1.0 (shown on the photo page) |
| power-tools | power-tools.jpg | Electric drill clipart, object drawing | https://www.rawpixel.com/image/6286312/image-public-domain-black-illustrations | CC0 1.0 (rawpixel public-domain collection) |
| printers-ink | printers-ink.jpg | Free compatible printer ink cartridges | https://www.rawpixel.com/image/5920531/photo-image-public-domain-free-ink | CC0 1.0 (rawpixel public-domain collection) |
| school-bags | school-bags.jpg | Backpack Bag | https://stocksnap.io/photo/backpack-bag-7VXPY1OCJK | CC0 1.0 (StockSnap site-wide) |
| school-supplies | school-supplies.jpg | Math Equation | https://stocksnap.io/photo/math-equation-GQ1ZPF01BL | CC0 1.0 (StockSnap site-wide) |
| snacks-sweets | snacks-sweets.jpg | Baklava | https://www.flickr.com/photos/40369546@N00/35861810165 | Public Domain Mark 1.0 (shown on the photo page) |
| storage-devices | storage-devices.jpg | USB stick png sticker, transparent | https://www.rawpixel.com/image/7267945/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| swimming | swimming.jpg | Swimming Pool | https://stocksnap.io/photo/swimming-pool-HQ87QXHCZ6 | CC0 1.0 (StockSnap site-wide) |
| tools-diy | tools-diy.jpg | Screwdriver tool png sticker illustration | https://www.rawpixel.com/image/6290270/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
