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

## Before upload
Done (30 Dec 2026):
- **Product images load in the tours.** They were blank because the tour server is a hosted environment (https image
  links) running on plain HTTP; `scripts/native/tour-front.mjs` answers https with a certificate made for each run.
- **No keyboard** in the search captures: the Android tour puts it away once the search is sent.
- **Feature graphic** (1024×500: the brand logo on the app's blue) and the **512×512 Play icon** (from the app's
  1024 icon) are made, outside the repository like the screenshots.
- The Android **order details** screen no longer shows «حصلت مشكلة» while the order is loading (seen in the tour).

Still open:
1. **Android product page photo:** the gallery stayed empty in the Android tour while iOS shows it from the same server.
   A debug build now logs why a photo fails (logcat tag `AzmnImage`); the next tour says which.
2. **iOS 6.9-inch:** a Pro Max simulator failed the purchase tour where the 6.3-inch one passes (run 52732592874), so
   the main CI stays on the 6.3-inch. The App Store set needs its own capture step on a Pro Max simulator, signed-out
   screens only (home, product, search, services, in Arabic and English).
3. **English beyond sign-in** (checkout, order) is not captured; the English set uses home, product, search, services.
4. Every image follows `docs/BRAND_EGYPT_MARKET_IDENTITY.md`: EGP prices, Egyptian places, no people, nothing Gulf.
