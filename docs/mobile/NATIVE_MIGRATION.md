# Native migration — Phase 0

Status: **0.2 — session, generated clients, login + /me (NATIVE-01).** Phase 0.1 built the structure, generators and CI; 0.2 adds the first real screen.
Base commit: `583ce33d3cbf909c1c980ac9f3aac27a4135b194` (`claude/instinct-integration`, 2026-12-05), which carries
PKG-MOTION-03 v2 and PKG-LOCATION-03 v2.
Flutter stays exactly where it is: nothing is deleted, moved or changed by this phase.

The migration replaces `apps/customer_mobile` and `apps/admin_mobile` with native apps — SwiftUI on iOS,
Kotlin + Compose (Material 3) on Android — with the same behaviour, the same server, and no server or website change.
Every screen moves in a numbered phase; a phase ships only when its screens build, its tests pass and the parity shots
are recorded.

## 1. Owner decisions applied in this phase

These were asked as (أ)/(ب) in the Phase 0 plan and answered by the owner on 2026-12-05.

| # | Decision | Answer | Consequence here |
|---|---|---|---|
| D1 | What "same behaviour" means in the UI | (ب) native feel | Each platform uses its own system idiom; parity is judged on structure, measurements, order and text, not on a 1% pixel diff of Material widgets. The snapshot ceiling is documented per screen. |
| D2 | Minimum supported version | iOS 17.0, Android as Flutter | `IPHONEOS_DEPLOYMENT_TARGET = 17.0` drops iPhone 8 / iPhone X. Android takes Flutter 3.47.8's own numbers: `minSdk 24`, `compileSdk 36`, `targetSdk 36` — read from `FlutterExtension.kt` at tag `3.47.8`, not guessed. The `applicationId` is the Flutter app's own (`com.edmneg.edmn_customer`, `com.edmneg.admin.edmn_admin`), so a native build is an update of the installed app, not a second app. |
| D3 | Xcode / CI runner | 26.2 now | `native-ci.yml` pins `xcode-version: '26.2'` on `macos-15`. Upgrading to 27.2 is a later decision, not a now decision. |
| D4 | Build numbers | (أ) fixed offset above the last real build | Last TestFlight build 81, last Play `versionCode` 1. Offset = `100000 + run_number`, so the first native build is 100001 and the number never goes backwards. |
| D5 | Maps | (أ) MapLibre + the same OpenFreeMap tiles | One map implementation, one attribution, no Google key. Lands with the first map screen. |
| D6 | Apple sign-in on Android | (ب) same as Flutter | `social_sign_in.dart` shows the Apple button on Android only when the server reports `apple: true`, and `sign_in_with_apple` 8.2.0 uses Apple's web page there. Native keeps that: iOS uses `ASAuthorizationController`, Android opens Apple's web page in a Custom Tab. Prerequisites are configuration, not code — see §7. |
| D7 | Who runs the native jobs | (أ) + (ب) | GitHub Actions is the only source of build numbers; a local run is a diagnostic, never a gate. |
| D8 | Admin app scope | (أ) existing screens only | 27 admin screens in phase 6; admin sessions and the admin inbox stay out (a separate package later). |

## 2. Layout

Flutter lives under `apps/` and `packages/`. Native lives under `native/`, one directory per platform, both reading the
same generated sources.

| Path | Contents |
|---|---|
| `native/android/` | Gradle multi-module: `:core:design`, `:core:network`, `:app:customer`, `:app:admin` |
| `native/ios/Packages/AzmnCore` | SPM package: generated tokens, colour helper, type-token helpers |
| `native/ios/Apps/AzmnCustomer` | customer app project (XcodeGen `project.yml`) |
| `native/ios/Apps/AzmnAdmin` | admin app project (XcodeGen `project.yml`) |
| `native/api-spec.lock` | SHA-256, path count and operation count of both OpenAPI specs |
| `scripts/native/generate-native-tokens.ts` | `tokens.dart` → `Tokens.generated.swift` + `Tokens.generated.kt` |
| `scripts/native/generate-native-l10n.ts` | ARB → `strings.xml` (ar, en) + `Localizable.xcstrings` |
| `scripts/native/generate-native-api.ts` | the spec lock, and staging the specs where each build reads them |
| `.github/workflows/native-ci.yml` | the three jobs that gate this phase |

Two modules from the plan are deliberately not here yet: `:core:session` (arrives with the login screen in 0.2, where
its Keystore-backed storage has a caller and a test) and the `AzmnAPI` Swift package (arrives with the first endpoint,
because a generated client nobody calls cannot be checked).

Xcode projects are generated from `project.yml` with XcodeGen instead of committing a `.xcodeproj`: a generated project
is reviewable in a diff, and a `.pbxproj` merge is not. `xcodegen generate` runs in CI before the build.

## 3. Toolchain (pinned)

| Tool | Version | Where it is pinned |
|---|---|---|
| Xcode | 26.2 (Swift 6.2.3) | `native-ci.yml` → `xcode-version: '26.2'` |
| iOS deployment target | 17.0 | `project.yml` + `Package.swift` `.iOS(.v17)` |
| Swift language mode | 6 | `SWIFT_VERSION: "6.0"`, `SWIFT_STRICT_CONCURRENCY: complete` |
| XcodeGen | 2.49.0 (latest release, 2026-12-05) | `native-ci.yml` → `brew install xcodegen` |
| Android Gradle Plugin | 9.5.3 | `native/android/gradle/libs.versions.toml` |
| Gradle | 9.6.0 | `native-ci.yml` → `gradle-version: '9.6.0'` |
| JDK | 17 | `native-ci.yml` → temurin 17; `jvmToolchain(17)` in every module |
| Kotlin | from AGP's built-in support (KGP 2.2.10 on AGP 9.5) | not declared as a plugin: AGP 9 rejects `org.jetbrains.kotlin.android` |
| Compose compiler plugin | 2.2.10 | `libs.versions.toml` — must equal the Kotlin version in use |
| Compose BOM | 2026.11.01 | `libs.versions.toml` |
| activity-compose | 1.13.0 | `libs.versions.toml` |
| compileSdk / targetSdk / minSdk | 36 / 36 / 24 | `libs.versions.toml` — Flutter 3.47.8's own values |
| Node (generator scripts) | 22 | `native-ci.yml` → `node-version: '22'` |

The first CI run of v1 (47566222189) failed in both build jobs, and v2 answers both failures:

- **Android** stopped on `org.jetbrains.kotlin.android`. AGP 9 compiles Kotlin itself and rejects that plugin, so no
  module applies it, and the Kotlin version now comes from AGP (KGP 2.2.10 on AGP 9.5) instead of a pin of our own. The
  Compose compiler plugin stays, at the same 2.2.10.
- **iOS** stopped in `swift test`, which builds for macOS: the package declared only iOS, so SwiftPM targeted macOS
  10.13 and every SwiftUI symbol was unavailable. `AzmnCore` now declares `.macOS(.v14)` as well; the apps still target
  iOS 17.

## 4. Generators

All three are plain Node scripts (no dependencies), written in the same TypeScript the repo already uses for
`scripts/openapi.ts`, and run with `node --experimental-strip-types` so CI needs no install step.

| Script | Reads | Writes | `--check` asserts |
|---|---|---|---|
| `generate-native-tokens.ts` | `packages/edmn_design/lib/src/tokens.dart` | `Tokens.generated.swift`, `Tokens.generated.kt` (committed) | every colour, spacing, radius, size, type style and motion value in Dart exists on both platforms with the same value, and nothing extra |
| `generate-native-l10n.ts` | `packages/edmn_design/lib/l10n/app_ar.arb`, `app_en.arb` | `values/strings.xml`, `values-en/strings.xml`, `Localizable.xcstrings` (build inputs, not committed) | the same key set in both ARB files, the same placeholders per key, every key convertible to a unique valid Android resource name, and ICU plural parsed rather than dropped |
| `generate-native-api.ts` | `openapi/mobile.v1.json`, `openapi/admin.v1.json` | `native/api-spec.lock` (committed), staged spec copies (not committed) | the SHA-256 of each spec matches the lock |

Measured on this base: **1626** ARB keys per language, 76 with placeholders, 1 ICU plural
(`signedOutOthers`), 12 keys whose `{count}`/`{title}` placeholders have no `placeholders` metadata in the ARB file
(inferred as string arguments, counted and printed by the script). Mobile spec: **228** operations over 197 paths;
admin spec: **47** operations over 45 paths.

The l10n and API sources are **not committed**: they are build inputs, produced from a source of truth that already
lives in the repo, and committing 1626 strings twice would make every copy change a three-way diff. The token files are
small and are committed, because a human reads them when a colour looks wrong.

## 5. CI

`.github/workflows/native-ci.yml` runs on changes to `native/**`, `scripts/native/**`, `openapi/**`, `tokens.dart`, the
ARB files or the workflow itself. It never runs on a Flutter-only change.

| Job | Runner | What it does |
|---|---|---|
| `generators` | ubuntu-latest | runs all three scripts with `--check` |
| `android` | ubuntu-latest | JDK 17, Gradle 9.6.0, SDK 36, then `:core:design:testDebugUnitTest`, `:app:customer:assembleDebug`, `:app:admin:assembleDebug`, `:app:customer:lintDebug` |
| `ios` | macos-15, Xcode 26.2 | `swift test` for AzmnCore, then one `xcodegen generate` + `xcodebuild build` step per app on the simulator (both `if: always()`, so a failure in one app never hides the other) |

Every action in the workflow is pinned to a commit SHA, like `ci.yml` and the store workflows. A pin that moves by
itself is a build that changes without a commit.

### Server targets

The build talks to the same hosts the Flutter builds talk to, taken from the workflows rather than from the code
defaults: **staging is `https://edmn-staging.vercel.app`** — `ios-testflight.yml` passes it as `EDMN_API_BASE_URL`, and
`android-play.yml` passes the same origin as `EDMN_WEB_ORIGIN` (its Android build therefore still falls back to the
code default for the API host, which is the one that does not answer; that is a Flutter-pipeline issue, not this
package's) — and production is `https://edmneg.com`. `packages/edmn_core`'s default for staging, `staging.edmneg.com`, does not answer,
so it is not used here.

## 6. What this phase does not do

- No screen, no navigation graph, no view model: both apps launch into an empty brand-coloured surface.
- No network call, no session, no push, no map, no picker. Those arrive with their screens.
- No change to the server, the website, Flutter, the existing workflows or the existing gates.
- D6 needs three things before Apple sign-in can work on Android, and none of them is code in this repo: an Apple
  **Service ID** with a return URL, that Service ID added to `APPLE_SIGNIN_CLIENT_IDS` (an env value the server already
  reads), and the return URL registered as a deep link. The server code needs no change: it already verifies the token's
  audience against that list.

## 7. Phase plan

| Phase | Package | Screens | Notes |
|---|---|---|---|
| 0 | 0.1 (this) | none | structure, generators, CI |
| 1 | 0.2 | login, /me | proves the stack end to end on staging; brings `:core:session` and the generated clients |
| 2 | 0.3 | home, catalog, product, search | first real traffic |
| 3 | 0.4 | cart, checkout, orders | money paths, highest test density |
| 4 | 0.5 | wallet, deals, chat | protected deal flows |
| 5 | 0.6 | profile, addresses, settings, notifications | |
| 6 | 0.7 | admin (27 screens) | D8 (أ) |
| 7 | 0.8 | store submission | build numbers, signing, store listings |

Screen-by-screen detail, endpoints per route and the parity table live in the Phase 0 plan document: 87 customer
routes, 27 admin screens, 228 mobile operations.

## 8. 0.2 (NATIVE-01) — session, generated clients, login, /me

The first real screen, and the three modules the rest of the migration stands on.

| Path | What it is |
|---|---|
| `native/android/core/session` | `:core:session`: `AzmnSession`, `SessionStore`, `AuthGateway`, `SessionManager` (pure Kotlin, JVM-tested) and `KeystoreSessionStore` (AES/GCM, key in the Android Keystore) |
| `native/android/core/network` | `:core:network`: the Kotlin client generated from `openapi/mobile.v1.json` at build time (`openapi-generator-cli` 7.28.0, `jvm-okhttp4`, kotlinx.serialization), `AzmnApi`, `GeneratedAuthGateway`, `CertificatePinning` |
| `native/ios/Packages/AzmnAPI` | two generated Swift clients (`AzmnAPIMobile`, `AzmnAPIAdmin`) via swift-openapi-generator 1.14.x |
| `native/ios/Packages/AzmnSessionKit` | the Keychain store and the same `SessionManager` rules, `swift test`-ed on macOS |
| `native/ios/Apps/AzmnCustomer` | `LoginView`, `MeView`, `AppModel`, `GeneratedGateway` (generated client → `AuthGateway`) |
| `native/ios/Apps/AzmnAdmin` | `CertificatePinning` (production only) + the pinned `URLSession`; the admin login is NATIVE-09 |

**Rules the session module owns, and tests:** the server's refresh token is single-use, so concurrent callers share one
refresh (`SessionManagerTest`, `SessionManagerTests` — both assert one call for five callers); a refusal clears the
session, a network failure does not; sign-out clears locally first and calls the server best effort.

**Gate:** `:core:network:testDebugUnitTest` runs `StagingLoginTest`, which signs in against staging with the **generated**
client and reads `/me`. It is skipped — never passed — when `EDMN_STAGING_TEST_EMAIL` / `EDMN_STAGING_TEST_PASSWORD` are
not set in the repository; the package meta states which of the two happened.

**Deliberate differences** (rule 5) are in `NATIVE_SNAPSHOT_BUDGET.md`: the `eg.edmn.azmn` namespace, the parts of the
login screen that belong to NATIVE-02, and certificate pinning being production-only with one pin today.

**Not run in the packaging environment:** no Android SDK, no macOS, no Swift toolchain, so no build, no `gradle`, no
`swift test`, no `xcodebuild`. Every number in the meta is from CI.

## Admin app (NATIVE-09 / NATIVE-09-ios / NATIVE-10)

The admin console is one screen set per platform over the same generated admin client (`openapi/admin.v1.json`, 47
operations) and the same l10n keys.

- Android (`native/android/app/admin`): the generated client is built inside `:app:admin` from the staged spec with the
  generator settings `:core:network` uses; `AdminLiveGateway` is the only file naming generated types; one list screen
  renders all 14 monitoring queues and one detail screen renders all 9 entities.
- iOS (`native/ios/Packages/AzmnAdminKit`, `native/ios/Apps/AzmnAdmin`): the kit holds the models, the money and status
  formatting, the queue table and the sign-in gate, with no generated type in it; the screens are SwiftUI and read the
  same keys. The live gateway over `AzmnAPIAdmin` is the one declared gap (see the NATIVE-09-ios meta).
- Strings: the l10n generator emits the customer catalog only. Android copies it at build time (a Gradle `Copy` task) and
  iOS copies it in a build phase, so neither app needs a second generator and no shared script changes.
