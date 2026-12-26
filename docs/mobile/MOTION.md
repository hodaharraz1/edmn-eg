# EDMN motion widgets (PKG-MOTION-01, batch 1)

Animated controls for the EDMN apps, in `packages/edmn_design/lib/src/motion/`, exported from `package:edmn_design/edmn_design.dart`.

Behaviour (interaction, timing, easing) is re-implemented in Flutter from the MIT-licensed UI Moments gallery by Guanmo
(https://github.com/guanmo-ai/ui-moments, MIT, Copyright (c) 2026 guanmo-ai). No code, font or asset is copied; only the
numbers that describe the motion (durations, curves, spring constants). The other third-party libraries in that gallery
(Fluent UI, Astryx, Geist) are not used.

| Widget | What it is for in EDMN | Timing taken from the reference |
|---|---|---|
| `EdmnInkSwitch` | settings toggles (notifications, cash on delivery) | knob 520 ms spring, ink flood from the knob, drop collapses 220 ms, re-forms after 260 ms over 420 ms |
| `EdmnHoldToConfirm` | destructive actions (delete address, close account request) | 1.1 s fill, tremble from 55 %, springs back on early release, circle + drawn check, reset after 1.8 s |
| `EdmnOdometerStepper` | cart quantity | digits roll 420 ms with overshoot, repeat 140 ms speeding to 45 ms (x0.86), nudge at the limits |
| `EdmnLikeBurst` | favourites | heart pop 520 ms, ring, 8 sparks 560 ms, counter rolls 380 ms |
| `EdmnCopyButton` | copy coupon code, order number | icon and label swap 400 ms spring, check drawn 350 ms, back after 1.6 s |
| `EdmnTideProgress` | order or upload progress | spring stiffness 46, damping 10.5, surface slop grows with speed |

Rules: colours come from `EdmnColors`; every widget has semantics (toggled / button / value) and honours the OS
"reduce motion" setting (it jumps to the end state); layouts mirror in RTL except digits and the minus / plus order.
Nothing here touches data, network, money or any existing screen: the widgets are not used by any app screen yet.

## See them

`EdmnMotionShowcase` renders all of them on one screen.

    cd apps/customer_mobile
    flutter run -t lib/motion_showcase_main.dart            # simulator or device
    flutter run -d chrome -t lib/motion_showcase_main.dart  # needs `flutter create --platforms=web .` once, not committed

## Reverse it

Delete `packages/edmn_design/lib/src/motion/`, `packages/edmn_design/test/motion_test.dart`,
`apps/customer_mobile/lib/motion_showcase_main.dart`, this file, and the one `export 'src/motion/motion.dart';` line in
`packages/edmn_design/lib/edmn_design.dart`.

## PKG-MOTION-02 (batch 2 + bottom bar)

Behaviour re-implemented from the MIT UI Moments gallery. No code or assets copied.

| Widget | Purpose |
|---|---|
| `EdmnPebbleRating` | 1 to 5 rating with a word per value |
| `EdmnStrengthMeter` + `edmnPasswordScore` | password strength, 5 labels |
| `EdmnSwipeToConfirm` | drag to confirm, springs back if short |
| `EdmnPaperPlaneSend` | send button with plane flight and done state |
| `EdmnDownloadRing` | start / progress ring / cancel / done |
| `EdmnBellToggle` | notification bell with badge |
| `EdmnMotionNavigation` | bottom bar, drop-in for `EdmnFloatingNavigation` |

### Bottom bar (customer app only; the admin app has no bottom bar)
Same constructor, `barHeight` (64), `clearanceOf`, item keys (`nav-home`, `nav-categories`, `nav-wallet`, `nav-cart`, `nav-orders`), semantics, destinations and routing. Only the look and feel of the active tab changes: the blue circle travels and flips between tabs, the icon pops, the lime icon appears once the circle arrives. Reduced motion: instant.

**Revert:** in `apps/customer_mobile/lib/src/router.dart` rename `EdmnMotionNavigation` back to `EdmnFloatingNavigation` (one line). The old widget is untouched.

Not ported on purpose: pull to refresh (would change existing screens), stroke checklist, notch slider, chip input, plan picker, hue orbit, flip coin, lamp, jelly cube, detent dial, code shake.

## PKG-MOTION-03 (controls installed in the customer app)

Rule: swap the control only. Behaviour, validation, navigation, routes and strings are unchanged. Each swap is one line at the call site and reverts by renaming the widget back.

| Screen (file) | Was | Now |
|---|---|---|
| Wallet deposit instructions (wallet/wallet_screens.dart), key `copy-<key>` kept | `IconButton` copy | `EdmnCopyIconButton` |
| Payment screen (orders/payment_screen.dart) | `IconButton` copy | `EdmnCopyIconButton` |
| Cart (cart/cart_screen.dart) | `EdmnQuantityStepper` | `EdmnMotionQuantityStepper` (same pill, keys `qty-inc`/`qty-dec`, `busy`, `min`; no hold-to-repeat, one tap is one change) |
| Account: marketing consent, default address (account/account_screens.dart) | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Notification settings (notifications/notifications_screens.dart), keys `pref-*` kept | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Classifieds wizard, negotiable (classifieds/classifieds_wizard.dart) | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Deals, accepts returns (deals/deals_screens.dart) | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Post-purchase accept dialog, keys `accept-shipping`, `accept-restock` | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Seller promotions: first order only, stack with flash | `SwitchListTile` | `EdmnInkSwitchListTile` |
| Seller setup: return policy, store returns, shipping `rate-on-*` | `SwitchListTile` / `Switch` | `EdmnInkSwitchListTile` / `EdmnInkSwitchCompact` |

Left alone on purpose (decided by the owner): delete actions stay a normal tap, ratings stay stars. Not installed, no natural fit or would change behaviour: bell, like, strength meter, paper plane, download ring, tide progress, swipe to confirm.

The switch is drawn at about 48 x 27 (a little smaller than the old one, about 45 x 28 logical measured on the notification screen) inside a 48 x 48 touch box, so row heights do not change.

One golden screenshot differs by about 3%: `docs/parity/app-account-notifications-settings.png` (the new switch look). Regenerate it after reviewing: `flutter test test/parity_shots_test.dart --plain-name notifications-settings --update-goldens`. The PNG (about 200 KB) is not part of this patch.
