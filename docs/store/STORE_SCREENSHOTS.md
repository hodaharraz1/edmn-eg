# Store screenshots — what each store needs and what is ready

Uploading waits for the owner's word. The images are **not committed** to this repository: new raster assets must
be listed in `docs/BRAND_EGYPT_MARKET_IDENTITY.md`, and store images live in the store consoles, not in the app.

## Requirements (checked Dec 2026)

| Store | Required | Rule that matters |
|---|---|---|
| Google Play | 2–8 phone screenshots per language, a 512×512 icon, a 1024×500 feature graphic | The long side may be at most **twice** the short side. Raw emulator captures (1080×2400) break this, so they are placed on a 1080×2160 canvas in the brand blue (#2B3FE5). |
| App Store | Screenshots for the **6.9-inch** iPhone (1320×2868, or 1290×2796), per language | The CI simulator is a 6.3-inch iPhone (1206×2622), which is **not** an accepted size. The final iOS set needs a capture on a Pro Max simulator. |

## Draft set prepared from the real app (Android, 29 Dec 2026)
Taken from the CI emulator tours (real screens, demo data), padded to 1080×2160:

- **Arabic (5):** home · product · services · checkout payment methods · order details after the receipt.
- **English (2):** home · services.

## Before upload (not done yet)
1. **Product images were blank** on the emulator (the tour ran without the image host). Recapture with images loaded.
2. **No keyboard on screen:** both search captures had it open and were dropped.
3. **More English screens:** the English tour stops at the signed-out tabs. Recapture product, checkout and order in English.
4. **iOS:** capture the same screens on a 6.9-inch simulator in Arabic and English.
5. **Feature graphic** (1024×500) and the 512×512 Play icon from the approved brand assets (`native/brand-assets.lock`).
6. Every image follows `docs/BRAND_EGYPT_MARKET_IDENTITY.md`: EGP prices, Egyptian places, no people, nothing Gulf.
