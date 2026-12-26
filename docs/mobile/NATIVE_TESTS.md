# Native tests against the Flutter tests

The acceptance rule for the migration: every Flutter test that covers a screen moved to native gets a native counterpart.
This file is the ledger. A row is closed only when the native test exists and the gate that runs it is in
`.github/workflows/native-ci.yml`.

Two facts decide the shape of the ledger:

- **What runs.** The Android job runs `:core:design`, `:core:session` and `:core:network` unit tests and only *assembles*
  the two apps, so a test inside `:app:customer` or `:app:admin` never executed. The iOS job runs `swift test` for the
  packages and only *builds* the apps, so app-target Swift tests would not run either.
- **Where the rules live.** A test can only run where the rule it checks lives. Pure functions in a module or a package
  can be tested today; a rule written inside a Composable or a View cannot.

## NATIVE-T01 - the money screens, Android

| Flutter test | Native counterpart | Gate |
|---|---|---|
| `packages/edmn_core/test/money_test.dart` (amount formatting, sign, grouping) | `:core:design` `MoneyTest` - 9 tests: null is the dash, zero, whole pounds, two-digit piastres, the fixed form, the sign, grouping, the largest amount, one space before the currency word | `:core:design:testDebugUnitTest` (already in CI) |
| `customer_app_test.dart`: payouts - `TRANSFER_UNCERTAIN` reads as being verified and is never a failure | `MoneyScreensTest`: every documented payout state has its word, an unknown state draws no chip, and the tone of `TRANSFER_UNCERTAIN` is warning, `REJECTED` danger | `:app:customer:testDebugUnitTest` (added to CI by this package) |
| `customer_app_test.dart`: cart line issues (stock, price change, seller gone) | `MoneyScreensTest`: each documented issue has its own sentence and an unknown one is the generic error | same |
| `customer_app_test.dart`: the payout block reasons (identity, no account, debt, nothing available) | `MoneyScreensTest`: four sentences, and an unknown reason is generic | same |
| `customer_app_test.dart`: the protected deal's terms and its step order | `MoneyScreensTest`: `dealRank` for every documented state, the path never goes backwards, an unknown state claims no step, and the four terms states have words | same |

## What is still open

These are the Flutter tests whose screens are moved and whose native counterpart does not exist yet. They are the next
packages, money first:

- **Cart and checkout**: the server total is sent as the expected total and a retry reuses one checkout key; emptying the
  cart asks first; the TEST notice inside the payment step; the receipt upload never shows as paid; confirm-receipt only
  when the server allows it.
- **Wallet**: the balance buckets, a payout request once, a pending request cancelled, the receiving accounts.
- **Protected deal**: photos reuse one upload key; a text-only change never sends a no-return policy; the delivery code.
- **The rest of the moved screens**: orders, returns and disputes, the store's screens, the account pages, support.

The cart, checkout, wallet and deal rules are written inside Composables and Views today, which is why they cannot be
tested where they are. Each of those packages moves its rule into a pure type in a module or a package, then tests it. The
move is behaviour-neutral: the screen calls the same rule, and the test asserts it.

## Running the iOS apps locally (LOCAL-BUILD-01)

The strings, the staged OpenAPI specs, the brand images and the category photos are generated and gitignored. A Mac
checkout must generate them before Xcode builds, exactly as `native-ios-testflight.yml` does on its runner:

```
scripts/native/prepare-ios-local.sh
```

It needs Node.js 22+ and xcodegen. Then open `native/ios/Apps/AzmnCustomer/AzmnCustomer.xcodeproj` (or `AzmnAdmin`),
pick an iPhone Simulator, and Run. Skipping it gives either a failed build (no `openapi.json` for AzmnAPI) or an app that
shows raw string keys and no category photos: a local setup error, not an app defect.

A local build always reports build number 100001 (the default in `project.yml`); only CI sets 100000 + the run
number. The admin app's server comes from `AZMN_API_BASE_URL` (default staging), like the customer app's.
