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


PKG-CATEGORIES-03 (owner request 2026-11-30, iMessage): 72 further photos —
the 20 subcategories that still had the icon tile after PKG-CATEGORIES-02
plus the remaining subcategories that never had photos. Two categories have
no verified photo and keep the icon tile (named in the package meta):
skincare, kids-fashion. Bundled at
`apps/customer_mobile/assets/categories/<slug>.jpg` (480×360 JPEG, ≤30 KB).
The web category UI renders photos for top-level categories only, so no new
files under `public/` were needed. Same licence policy and verification
method as above; licences re-verified against the source sites on
2026-11-30.

| Slug | File | Subject | Source page | Licence |
|---|---|---|---|---|
| arabic-books | arabic-books.jpg | Illuminated Manuscript Koran, The right side of a double-page illumination, W... | https://www.flickr.com/photos/39699193@N03/5257991902 | CC0 1.0 (shown on the photo page) |
| baby-bath-care | baby-bath-care.jpg | Bathtub png sticker, transparent background | https://www.rawpixel.com/image/6772818/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| baby-feeding | baby-feeding.jpg | Pumped breastmilk and baby bottle | https://www.flickr.com/photos/184594136@N08/51330190831 | CC0 1.0 (shown on the photo page) |
| baby-nursery | baby-nursery.jpg | Room Curtain | https://stocksnap.io/photo/room-curtain-AME7OP0H65 | CC0 1.0 (StockSnap site-wide) |
| beverages | beverages.jpg | Moroccan mint tea | https://wordpress.org/photos/photo/7316225090/ | CC0 1.0 (WordPress Photo Directory photo page) |
| birds-fish | birds-fish.jpg | Clown fish | https://www.flickr.com/photos/36943025@N07/6318096318 | CC0 1.0 (shown on the photo page) |
| board-games-puzzles | board-games-puzzles.jpg | Free chess board pieces photo | https://www.rawpixel.com/image/5907429/photo-image-public-domain-free-game | CC0 1.0 (rawpixel public-domain collection) |
| breakfast-dairy | breakfast-dairy.jpg | Feta cheese | https://www.rawpixel.com/image/6037696/feta-cheese-free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| cameras | cameras.jpg | This is how it started. | https://www.flickr.com/photos/66023318@N06/23706398035 | Public Domain Mark 1.0 (shown on the photo page) |
| camping | camping.jpg | Night Tent | https://stocksnap.io/photo/night-tent-LW0NKVDQYB | CC0 1.0 (StockSnap site-wide) |
| canned-sauces | canned-sauces.jpg | Dehydrated fruits and vegetables in labeled mason jars | https://www.flickr.com/photos/93936679@N05/36894110692 | CC0 1.0 (shown on the photo page) |
| car-accessories | car-accessories.jpg | Car Seat Covers Full Set Protection | https://www.flickr.com/photos/46816514@N06/40258591321 | Public Domain Mark 1.0 (shown on the photo page) |
| car-care | car-care.jpg | Washed Ashore - Art to Save the Sea Norfolk Botanical Garden | https://www.flickr.com/photos/83985532@N06/51875530733 | Public Domain Mark 1.0 (shown on the photo page) |
| car-electronics | car-electronics.jpg | Car Dashboard | https://stocksnap.io/photo/car-dashboard-8D1LTELH6N | CC0 1.0 (StockSnap site-wide) |
| cat-supplies | cat-supplies.jpg | Black cat licking lips, toy mouse, and vaccuum cleaner | https://www.flickr.com/photos/29507259@N02/5523676575 | CC0 1.0 (shown on the photo page) |
| computers | computers.jpg | Free AirPods laptop wooden desk | https://www.rawpixel.com/image/5915990/photo-image-background-public-domain-wooden | CC0 1.0 (rawpixel public-domain collection) |
| cycling | cycling.jpg | Rear Wheel of a Red Racing Bike | https://www.flickr.com/photos/136375272@N05/21574211430 | CC0 1.0 (shown on the photo page) |
| detergents-paper | detergents-paper.jpg | A small yellow flower with green leaves in a glass container is placed next t... | https://wordpress.org/photos/photo/46767c577b/ | CC0 1.0 (WordPress Photo Directory photo page) |
| diapers | diapers.jpg |  | https://www.rawpixel.com/image/5958360/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| dog-supplies | dog-supplies.jpg | CAM05803 | https://www.flickr.com/photos/124957377@N03/15788880628 | CC0 1.0 (shown on the photo page) |
| dolls | dolls.jpg | Cute teddy bear toy background | https://www.rawpixel.com/image/6017419/photo-image-background-cute-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| educational-books | educational-books.jpg | Apple Textbooks | https://stocksnap.io/photo/apple-textbooks-NAOWFGI5EF | CC0 1.0 (StockSnap site-wide) |
| educational-toys | educational-toys.jpg | 1981-066 | https://www.flickr.com/photos/94006243@N08/15406570380 | CC0 1.0 (shown on the photo page) |
| egyptian-handmade | egyptian-handmade.jpg | Copperware | https://www.flickr.com/photos/8212496@N06/35093429971 | CC0 1.0 (shown on the photo page) |
| electrical-supplies | electrical-supplies.jpg |  | https://www.rawpixel.com/image/6066840/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| electronics-accessories | electronics-accessories.jpg | 2009/365/246 The $29 Apple Plug | https://www.flickr.com/photos/37996646802@N01/3885641487 | CC0 1.0 (shown on the photo page) |
| english-books | english-books.jpg | Stack of book | https://www.rawpixel.com/image/8734275/stack-book | CC0 1.0 (rawpixel public-domain collection) |
| eyewear | eyewear.jpg | Eyeglasses Book | https://stocksnap.io/photo/eyeglasses-book-OU5DSWRBTQ | CC0 1.0 (StockSnap site-wide) |
| first-aid | first-aid.jpg | Every Dumpster Fire Needs a First Aid Kit | https://www.flickr.com/photos/37996646802@N01/44677686585 | CC0 1.0 (shown on the photo page) |
| fitness-equipment | fitness-equipment.jpg | Yet another kettlebell - welcome babe #kettlebell #workout #homegym #weights ... | https://www.flickr.com/photos/92854661@N07/24263074682 | Public Domain Mark 1.0 (shown on the photo page) |
| furniture | furniture.jpg | Free wooden chairs table image | https://www.rawpixel.com/image/5911562/image-public-domain-wooden-room | CC0 1.0 (rawpixel public-domain collection) |
| game-consoles | game-consoles.jpg | Game Controllers | https://www.flickr.com/photos/49243838@N00/11241518385 | CC0 1.0 (shown on the photo page) |
| haircare | haircare.jpg | Hairbrush (HDR) | https://www.flickr.com/photos/46244586@N02/4249363707 | CC0 1.0 (shown on the photo page) |
| home-decor | home-decor.jpg | Flower Arrangement | https://stocksnap.io/photo/flower-arrangement-XA8WQKJEV9 | CC0 1.0 (StockSnap site-wide) |
| home-entertainment | home-entertainment.jpg | empty home cinema room | https://www.flickr.com/photos/96511847@N04/9203947724 | Public Domain Mark 1.0 (shown on the photo page) |
| innerwear-sleepwear | innerwear-sleepwear.jpg | Nightgown | https://www.metmuseum.org/art/collection/search/109273 | CC0 1.0 (Met Open Access) |
| kids-books | kids-books.jpg | Feeling Shelfish | https://www.flickr.com/photos/23408922@N07/45515063892 | Public Domain Mark 1.0 (shown on the photo page) |
| kitchen | kitchen.jpg | Saucepan (c. 1740) Joseph Richardson | https://www.rawpixel.com/image/9795010/saucepan-c-1740-joseph-richardson | CC0 1.0 (rawpixel public-domain collection) |
| large-appliances | large-appliances.jpg | Old American washing machine at Crystal Brook Heritage Centre | https://www.flickr.com/photos/59809888@N06/6264989759 | CC0 1.0 (shown on the photo page) |
| maternity | maternity.jpg | Brown knit dress with blue collar | https://nmaahc.si.edu/object/nmaahc_2007.3.697 | Public domain, no known copyright restrictions (Smithsonian object page) |
| medical-devices | medical-devices.jpg | Blood Pressure Monitors | https://www.flickr.com/photos/184594136@N08/50666371546 | CC0 1.0 (shown on the photo page) |
| men | men.jpg | Shirt for a man | https://hdl.handle.net/20.500.11840/804031 | CC0 1.0 (shown on the source page) |
| mobile-accessories | mobile-accessories.jpg | A collection of coiled green Jetpack USB-C cables, intended as giveaways for ... | https://wordpress.org/photos/photo/479687d08d/ | CC0 1.0 (WordPress Photo Directory photo page) |
| mobile-phones | mobile-phones.jpg | Workspace Office | https://stocksnap.io/photo/workspace-office-PJN9GAS0FE | CC0 1.0 (StockSnap site-wide) |
| mobility-aids | mobility-aids.jpg | Cane for Kappa Alpha Psi Fraternity | https://nmaahc.si.edu/object/nmaahc_2014.127.3 | Public domain, no known copyright restrictions (Smithsonian object page) |
| motorcycles | motorcycles.jpg | A full-face motorcycle helmet with an aerodynamic shell, displayed on a glass... | https://wordpress.org/photos/photo/1706abfb2f/ | CC0 1.0 (WordPress Photo Directory photo page) |
| outdoor-toys | outdoor-toys.jpg | The Red Bicycle. | https://www.flickr.com/photos/88123769@N02/15655615295 | CC0 1.0 (shown on the photo page) |
| party-occasions | party-occasions.jpg | Wall Inside | https://stocksnap.io/photo/wall-inside-D7XN8BXAH7 | CC0 1.0 (StockSnap site-wide) |
| perfumes | perfumes.jpg |  | https://www.rawpixel.com/image/5964836/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| pet-food | pet-food.jpg | We Both Like Kibbles | https://www.flickr.com/photos/37996646802@N01/52831289399 | CC0 1.0 (shown on the photo page) |
| rc-toys | rc-toys.jpg | Golden trophy toy racing cars | https://www.rawpixel.com/image/11176036/image-background-golden-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| rice-pasta-legumes | rice-pasta-legumes.jpg | Free chickpea bowl table image | https://www.rawpixel.com/image/5928374/photo-image-public-domain-food-free | CC0 1.0 (rawpixel public-domain collection) |
| safety-security | safety-security.jpg | A hallway with glossy gray tiled walls, a white ceiling with a smoke detector... | https://wordpress.org/photos/photo/7676960c53/ | CC0 1.0 (WordPress Photo Directory photo page) |
| shoes | shoes.jpg | Sneakers Shoes | https://stocksnap.io/photo/sneakers-shoes-U20YIXFQBC | CC0 1.0 (StockSnap site-wide) |
| small-appliances | small-appliances.jpg | Kitchen hand mixer png sticker | https://www.rawpixel.com/image/6324810/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| smart-home | smart-home.jpg | iBrightstar Newest 9-30V Super Bright Low Power 3156 3157 3057 4157 LED Bulbs... | https://www.flickr.com/photos/185514373@N06/49060734997 | CC0 1.0 (shown on the photo page) |
| smart-wearables | smart-wearables.jpg | Montblanc Summit Smartwatch Bi-color Steel | https://www.flickr.com/photos/150219019@N03/33871876285 | Public Domain Mark 1.0 (shown on the photo page) |
| software | software.jpg | Free Wired! | https://www.flickr.com/photos/37996646802@N01/2913651045 | CC0 1.0 (shown on the photo page) |
| spare-parts | spare-parts.jpg | Photograph - Crankless Engines (Australia) Pty Ltd, Pair of 8-Cylinder Petrol... | https://collections.museumsvictoria.com.au/items/1770230 | Public Domain Mark (Museums Victoria item page) |
| sportswear | sportswear.jpg | DRIEQUIP Men's Big & Tall Short Sleeve Moisture Wicking Athletic T-Shirts | https://www.flickr.com/photos/185449710@N03/49091894251 | CC0 1.0 (shown on the photo page) |
| stationery | stationery.jpg | Pencil writing png sticker stationery | https://www.rawpixel.com/image/6755429/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| storage-organization | storage-organization.jpg | St John Ambulance Museum, Unley | https://www.flickr.com/photos/59809888@N06/8715829249 | CC0 1.0 (shown on the photo page) |
| strollers-car-seats | strollers-car-seats.jpg | Vintage baby carriage | https://www.flickr.com/photos/204012681@N06/55018799147 | Public Domain Mark 1.0 (shown on the photo page) |
| tablets | tablets.jpg | Tablet Computer | https://stocksnap.io/photo/tablet-computer-KCEVT4PCQ1 | CC0 1.0 (StockSnap site-wide) |
| team-sports | team-sports.jpg | Soccer Ball Blue | https://www.flickr.com/photos/75927009@N05/20952200446 | Public Domain Mark 1.0 (shown on the photo page) |
| tires-wheels | tires-wheels.jpg | Pile car tyre photo | https://www.rawpixel.com/image/5901638/photo-image-texture-public-domain-free | CC0 1.0 (rawpixel public-domain collection) |
| tvs | tvs.jpg | Beautiful Living Room in Luxury Home | https://www.flickr.com/photos/96511847@N04/10560383496 | Public Domain Mark 1.0 (shown on the photo page) |
| video-games | video-games.jpg | Video Game | https://stocksnap.io/photo/video-game-6MQCVSOWVZ | CC0 1.0 (StockSnap site-wide) |
| watches | watches.jpg | Wristwatch | https://www.flickr.com/photos/148639284@N07/32887704057 | CC0 1.0 (shown on the photo page) |
| water-filters | water-filters.jpg | GoldTone (TM) Brand Replacement Charcoal Water Filter Cartridges for Keurig C... | https://www.flickr.com/photos/185514373@N06/49062367147 | CC0 1.0 (shown on the photo page) |
| water-heaters | water-heaters.jpg | 20110419-RD-LSC-0197 | https://www.flickr.com/photos/41284017@N08/5681153620 | Public Domain Mark 1.0 (shown on the photo page) |
| women | women.jpg | Women clothes in the store | https://www.flickr.com/photos/157635012@N07/48124880907 | CC0 1.0 (shown on the photo page) |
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


PKG-CATEGORIES-03 (owner request 2026-11-30, iMessage): 72 further photos —
the 20 subcategories that still had the icon tile after PKG-CATEGORIES-02
plus the remaining subcategories that never had photos. Two categories have
no verified photo and keep the icon tile (named in the package meta):
skincare, kids-fashion. Bundled at
`apps/customer_mobile/assets/categories/<slug>.jpg` (480×360 JPEG, ≤30 KB).
The web category UI renders photos for top-level categories only, so no new
files under `public/` were needed. Same licence policy and verification
method as above; licences re-verified against the source sites on
2026-11-30.

| Slug | File | Subject | Source page | Licence |
|---|---|---|---|---|
| arabic-books | arabic-books.jpg | Illuminated Manuscript Koran, The right side of a double-page illumination, W... | https://www.flickr.com/photos/39699193@N03/5257991902 | CC0 1.0 (shown on the photo page) |
| baby-bath-care | baby-bath-care.jpg | Bathtub png sticker, transparent background | https://www.rawpixel.com/image/6772818/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| baby-feeding | baby-feeding.jpg | Pumped breastmilk and baby bottle | https://www.flickr.com/photos/184594136@N08/51330190831 | CC0 1.0 (shown on the photo page) |
| baby-nursery | baby-nursery.jpg | Room Curtain | https://stocksnap.io/photo/room-curtain-AME7OP0H65 | CC0 1.0 (StockSnap site-wide) |
| beverages | beverages.jpg | Moroccan mint tea | https://wordpress.org/photos/photo/7316225090/ | CC0 1.0 (WordPress Photo Directory photo page) |
| birds-fish | birds-fish.jpg | Clown fish | https://www.flickr.com/photos/36943025@N07/6318096318 | CC0 1.0 (shown on the photo page) |
| board-games-puzzles | board-games-puzzles.jpg | Free chess board pieces photo | https://www.rawpixel.com/image/5907429/photo-image-public-domain-free-game | CC0 1.0 (rawpixel public-domain collection) |
| breakfast-dairy | breakfast-dairy.jpg | Feta cheese | https://www.rawpixel.com/image/6037696/feta-cheese-free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| cameras | cameras.jpg | This is how it started. | https://www.flickr.com/photos/66023318@N06/23706398035 | Public Domain Mark 1.0 (shown on the photo page) |
| camping | camping.jpg | Night Tent | https://stocksnap.io/photo/night-tent-LW0NKVDQYB | CC0 1.0 (StockSnap site-wide) |
| canned-sauces | canned-sauces.jpg | Dehydrated fruits and vegetables in labeled mason jars | https://www.flickr.com/photos/93936679@N05/36894110692 | CC0 1.0 (shown on the photo page) |
| car-accessories | car-accessories.jpg | Car Seat Covers Full Set Protection | https://www.flickr.com/photos/46816514@N06/40258591321 | Public Domain Mark 1.0 (shown on the photo page) |
| car-care | car-care.jpg | Washed Ashore - Art to Save the Sea Norfolk Botanical Garden | https://www.flickr.com/photos/83985532@N06/51875530733 | Public Domain Mark 1.0 (shown on the photo page) |
| car-electronics | car-electronics.jpg | Car Dashboard | https://stocksnap.io/photo/car-dashboard-8D1LTELH6N | CC0 1.0 (StockSnap site-wide) |
| cat-supplies | cat-supplies.jpg | Black cat licking lips, toy mouse, and vaccuum cleaner | https://www.flickr.com/photos/29507259@N02/5523676575 | CC0 1.0 (shown on the photo page) |
| computers | computers.jpg | Free AirPods laptop wooden desk | https://www.rawpixel.com/image/5915990/photo-image-background-public-domain-wooden | CC0 1.0 (rawpixel public-domain collection) |
| cycling | cycling.jpg | Rear Wheel of a Red Racing Bike | https://www.flickr.com/photos/136375272@N05/21574211430 | CC0 1.0 (shown on the photo page) |
| detergents-paper | detergents-paper.jpg | A small yellow flower with green leaves in a glass container is placed next t... | https://wordpress.org/photos/photo/46767c577b/ | CC0 1.0 (WordPress Photo Directory photo page) |
| diapers | diapers.jpg |  | https://www.rawpixel.com/image/5958360/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| dog-supplies | dog-supplies.jpg | CAM05803 | https://www.flickr.com/photos/124957377@N03/15788880628 | CC0 1.0 (shown on the photo page) |
| dolls | dolls.jpg | Cute teddy bear toy background | https://www.rawpixel.com/image/6017419/photo-image-background-cute-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| educational-books | educational-books.jpg | Apple Textbooks | https://stocksnap.io/photo/apple-textbooks-NAOWFGI5EF | CC0 1.0 (StockSnap site-wide) |
| educational-toys | educational-toys.jpg | 1981-066 | https://www.flickr.com/photos/94006243@N08/15406570380 | CC0 1.0 (shown on the photo page) |
| egyptian-handmade | egyptian-handmade.jpg | Copperware | https://www.flickr.com/photos/8212496@N06/35093429971 | CC0 1.0 (shown on the photo page) |
| electrical-supplies | electrical-supplies.jpg |  | https://www.rawpixel.com/image/6066840/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| electronics-accessories | electronics-accessories.jpg | 2009/365/246 The $29 Apple Plug | https://www.flickr.com/photos/37996646802@N01/3885641487 | CC0 1.0 (shown on the photo page) |
| english-books | english-books.jpg | Stack of book | https://www.rawpixel.com/image/8734275/stack-book | CC0 1.0 (rawpixel public-domain collection) |
| eyewear | eyewear.jpg | Eyeglasses Book | https://stocksnap.io/photo/eyeglasses-book-OU5DSWRBTQ | CC0 1.0 (StockSnap site-wide) |
| first-aid | first-aid.jpg | Every Dumpster Fire Needs a First Aid Kit | https://www.flickr.com/photos/37996646802@N01/44677686585 | CC0 1.0 (shown on the photo page) |
| fitness-equipment | fitness-equipment.jpg | Yet another kettlebell - welcome babe #kettlebell #workout #homegym #weights ... | https://www.flickr.com/photos/92854661@N07/24263074682 | Public Domain Mark 1.0 (shown on the photo page) |
| furniture | furniture.jpg | Free wooden chairs table image | https://www.rawpixel.com/image/5911562/image-public-domain-wooden-room | CC0 1.0 (rawpixel public-domain collection) |
| game-consoles | game-consoles.jpg | Game Controllers | https://www.flickr.com/photos/49243838@N00/11241518385 | CC0 1.0 (shown on the photo page) |
| haircare | haircare.jpg | Hairbrush (HDR) | https://www.flickr.com/photos/46244586@N02/4249363707 | CC0 1.0 (shown on the photo page) |
| home-decor | home-decor.jpg | Flower Arrangement | https://stocksnap.io/photo/flower-arrangement-XA8WQKJEV9 | CC0 1.0 (StockSnap site-wide) |
| home-entertainment | home-entertainment.jpg | empty home cinema room | https://www.flickr.com/photos/96511847@N04/9203947724 | Public Domain Mark 1.0 (shown on the photo page) |
| innerwear-sleepwear | innerwear-sleepwear.jpg | Nightgown | https://www.metmuseum.org/art/collection/search/109273 | CC0 1.0 (Met Open Access) |
| kids-books | kids-books.jpg | Feeling Shelfish | https://www.flickr.com/photos/23408922@N07/45515063892 | Public Domain Mark 1.0 (shown on the photo page) |
| kitchen | kitchen.jpg | Saucepan (c. 1740) Joseph Richardson | https://www.rawpixel.com/image/9795010/saucepan-c-1740-joseph-richardson | CC0 1.0 (rawpixel public-domain collection) |
| large-appliances | large-appliances.jpg | Old American washing machine at Crystal Brook Heritage Centre | https://www.flickr.com/photos/59809888@N06/6264989759 | CC0 1.0 (shown on the photo page) |
| maternity | maternity.jpg | Brown knit dress with blue collar | https://nmaahc.si.edu/object/nmaahc_2007.3.697 | Public domain, no known copyright restrictions (Smithsonian object page) |
| medical-devices | medical-devices.jpg | Blood Pressure Monitors | https://www.flickr.com/photos/184594136@N08/50666371546 | CC0 1.0 (shown on the photo page) |
| men | men.jpg | Shirt for a man | https://hdl.handle.net/20.500.11840/804031 | CC0 1.0 (shown on the source page) |
| mobile-accessories | mobile-accessories.jpg | A collection of coiled green Jetpack USB-C cables, intended as giveaways for ... | https://wordpress.org/photos/photo/479687d08d/ | CC0 1.0 (WordPress Photo Directory photo page) |
| mobile-phones | mobile-phones.jpg | Workspace Office | https://stocksnap.io/photo/workspace-office-PJN9GAS0FE | CC0 1.0 (StockSnap site-wide) |
| mobility-aids | mobility-aids.jpg | Cane for Kappa Alpha Psi Fraternity | https://nmaahc.si.edu/object/nmaahc_2014.127.3 | Public domain, no known copyright restrictions (Smithsonian object page) |
| motorcycles | motorcycles.jpg | A full-face motorcycle helmet with an aerodynamic shell, displayed on a glass... | https://wordpress.org/photos/photo/1706abfb2f/ | CC0 1.0 (WordPress Photo Directory photo page) |
| outdoor-toys | outdoor-toys.jpg | The Red Bicycle. | https://www.flickr.com/photos/88123769@N02/15655615295 | CC0 1.0 (shown on the photo page) |
| party-occasions | party-occasions.jpg | Wall Inside | https://stocksnap.io/photo/wall-inside-D7XN8BXAH7 | CC0 1.0 (StockSnap site-wide) |
| perfumes | perfumes.jpg |  | https://www.rawpixel.com/image/5964836/free-public-domain-cc0-photo | CC0 1.0 (rawpixel public-domain collection) |
| pet-food | pet-food.jpg | We Both Like Kibbles | https://www.flickr.com/photos/37996646802@N01/52831289399 | CC0 1.0 (shown on the photo page) |
| rc-toys | rc-toys.jpg | Golden trophy toy racing cars | https://www.rawpixel.com/image/11176036/image-background-golden-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| rice-pasta-legumes | rice-pasta-legumes.jpg | Free chickpea bowl table image | https://www.rawpixel.com/image/5928374/photo-image-public-domain-food-free | CC0 1.0 (rawpixel public-domain collection) |
| safety-security | safety-security.jpg | A hallway with glossy gray tiled walls, a white ceiling with a smoke detector... | https://wordpress.org/photos/photo/7676960c53/ | CC0 1.0 (WordPress Photo Directory photo page) |
| shoes | shoes.jpg | Sneakers Shoes | https://stocksnap.io/photo/sneakers-shoes-U20YIXFQBC | CC0 1.0 (StockSnap site-wide) |
| small-appliances | small-appliances.jpg | Kitchen hand mixer png sticker | https://www.rawpixel.com/image/6324810/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| smart-home | smart-home.jpg | iBrightstar Newest 9-30V Super Bright Low Power 3156 3157 3057 4157 LED Bulbs... | https://www.flickr.com/photos/185514373@N06/49060734997 | CC0 1.0 (shown on the photo page) |
| smart-wearables | smart-wearables.jpg | Montblanc Summit Smartwatch Bi-color Steel | https://www.flickr.com/photos/150219019@N03/33871876285 | Public Domain Mark 1.0 (shown on the photo page) |
| software | software.jpg | Free Wired! | https://www.flickr.com/photos/37996646802@N01/2913651045 | CC0 1.0 (shown on the photo page) |
| spare-parts | spare-parts.jpg | Photograph - Crankless Engines (Australia) Pty Ltd, Pair of 8-Cylinder Petrol... | https://collections.museumsvictoria.com.au/items/1770230 | Public Domain Mark (Museums Victoria item page) |
| sportswear | sportswear.jpg | DRIEQUIP Men's Big & Tall Short Sleeve Moisture Wicking Athletic T-Shirts | https://www.flickr.com/photos/185449710@N03/49091894251 | CC0 1.0 (shown on the photo page) |
| stationery | stationery.jpg | Pencil writing png sticker stationery | https://www.rawpixel.com/image/6755429/png-sticker-public-domain | CC0 1.0 (rawpixel public-domain collection) |
| storage-organization | storage-organization.jpg | St John Ambulance Museum, Unley | https://www.flickr.com/photos/59809888@N06/8715829249 | CC0 1.0 (shown on the photo page) |
| strollers-car-seats | strollers-car-seats.jpg | Vintage baby carriage | https://www.flickr.com/photos/204012681@N06/55018799147 | Public Domain Mark 1.0 (shown on the photo page) |
| tablets | tablets.jpg | Tablet Computer | https://stocksnap.io/photo/tablet-computer-KCEVT4PCQ1 | CC0 1.0 (StockSnap site-wide) |
| team-sports | team-sports.jpg | Soccer Ball Blue | https://www.flickr.com/photos/75927009@N05/20952200446 | Public Domain Mark 1.0 (shown on the photo page) |
| tires-wheels | tires-wheels.jpg | Pile car tyre photo | https://www.rawpixel.com/image/5901638/photo-image-texture-public-domain-free | CC0 1.0 (rawpixel public-domain collection) |
| tvs | tvs.jpg | Beautiful Living Room in Luxury Home | https://www.flickr.com/photos/96511847@N04/10560383496 | Public Domain Mark 1.0 (shown on the photo page) |
| video-games | video-games.jpg | Video Game | https://stocksnap.io/photo/video-game-6MQCVSOWVZ | CC0 1.0 (StockSnap site-wide) |
| watches | watches.jpg | Wristwatch | https://www.flickr.com/photos/148639284@N07/32887704057 | CC0 1.0 (shown on the photo page) |
| water-filters | water-filters.jpg | GoldTone (TM) Brand Replacement Charcoal Water Filter Cartridges for Keurig C... | https://www.flickr.com/photos/185514373@N06/49062367147 | CC0 1.0 (shown on the photo page) |
| water-heaters | water-heaters.jpg | 20110419-RD-LSC-0197 | https://www.flickr.com/photos/41284017@N08/5681153620 | Public Domain Mark 1.0 (shown on the photo page) |
| women | women.jpg | Women clothes in the store | https://www.flickr.com/photos/157635012@N07/48124880907 | CC0 1.0 (shown on the photo page) |

---

PKG-CLASSIFIEDS-01 / PKG-QA-FIXES-03 (owner request 2026-12-02, iMessage; photos replaced in QA-FIXES-03):
photos for the two classifieds sections, bundled at
`apps/customer_mobile/assets/categories/<slug>.jpg` and mapped in
`lib/src/common/category_images.dart`. Same licence policy as above: CC0 1.0 /
Public Domain only, no people, no readable number plates, no visible brand badge.
Both photos were inspected before bundling. They were replaced in QA-FIXES-03
because the first pair read as American (a US muscle car, US townhouses) and
broke the 30 KB per-image budget that `test/category_images_test.dart` enforces.

| Slug | File | Subject | Source page | Licence |
| --- | --- | --- | --- | --- |
| vehicles | vehicles.jpg | Grey Toyota Corolla on a Cairo street, rear three-quarter body and wheel only: no people, no plate, no shop sign or logo in frame (tight crop of the source) | https://www.flickr.com/photos/59081381@N03/40942281663 | CC0 1.0 (w_lemay, "Corniche El Nile Street, al-Qāhirah, CG, EGY", found via the Openverse API with `license=cc0,pdm`) |
| real-estate | real-estate.jpg | Ordinary Cairo apartment block: curved balconies, AC units, satellite dishes, no people, no signage (crop of the upper part of the same source) | https://www.flickr.com/photos/59081381@N03/40942281663 | CC0 1.0 (w_lemay, same source photo) |

Both are 480×360 JPEG, progressive, optimized: 23,501 B (vehicles, quality 66) and
27,687 B (real-estate, quality 60), inside the 30 KB budget. The two crops come from one
CC0 photo of a Cairo street, which keeps the pair visually consistent.

The twelve classifieds sub-categories (cars-for-sale, cars-for-rent,
motorcycles-vehicles, commercial-vehicles, vehicles-other, apartments-sale,
apartments-rent, villas, commercial-property, land, vacation-homes,
real-estate-other) keep the icon tile for now: the bundled photos above are the
section photos, and a dedicated CC0 photo per sub-category is an open item
recorded in the PKG-CLASSIFIEDS-01 meta rather than filled with a misleading
picture.
