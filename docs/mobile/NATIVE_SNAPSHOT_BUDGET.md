# Native snapshot budget — every deliberate difference from Flutter

Rule 5 of the migration protocol: a difference in look or behaviour is recorded here, with its reason, and the package
meta carries a before/after note. This file is the ledger. "No entry" means no difference is claimed.

D1 (native feel) means parity is judged on structure, order, measurements and text — not on a 1% pixel diff against
Material widgets. A screenshot pair is still attached for each screen as it lands.

## NATIVE-01 (0.2) — login and `/me`

| Area | Difference | Why |
|---|---|---|
| Android package | `eg.edmn.azmn.*`, not `eg.edmn.native.*` | `native` is a Java keyword; Gradle refuses it as a namespace (PKG-NATIVE-00 v4). `applicationId` is unchanged. |
| Login screen, Android | Material 3 `OutlinedTextField` with a 24 dp corner radius from `AzmnRadii.field` | D1: the platform's own field idiom, with the design system's measurements. The Flutter field is a `TextFormField` with the same hint, icon and validator. |
| Login screen, both | Social buttons (Google/Apple), guest entry, register link and forgot-password navigation are **not drawn** | They belong to NATIVE-02 (full auth: OTP, Apple, Google, CAPTCHA) and to NATIVE-02's routes. Drawing them now would be dead controls. The forgot-password **label** is drawn, without a destination. |
| Header | No curved blue header with the logo lockup yet | The lockup is a raster/vector asset step that lands with the first catalogue screen (NATIVE-02). The screen uses the brand background and type scale. |
| Network, Android | OkHttp 5.5.1 + the `jvm-okhttp4` generated client | Kotlin + kotlinx.serialization as planned; the `jvm-ktor` variant cannot take a JSON converter (its generated `ApiClient` installs `ContentNegotiation` with no converters and refuses a second install), which would have meant a client that cannot parse a response. |
| Network, iOS | URLSession + `swift-openapi-urlsession` | Same generated-from-spec rule; no extra HTTP library. |
| Token storage | Android Keystore (AES/GCM, key non-exportable) / iOS Keychain (`AfterFirstUnlockThisDeviceOnly`) | Flutter used `flutter_secure_storage`, which maps to the same two stores. |
| Locale | RTL forced in both apps | The Flutter app is Arabic-first; the generated catalog's source language is Arabic. A phone set to English still lays out RTL, as Flutter does. |
| Certificate pinning (admin) | **Production only**; staging and debug are unpinned | Staging's host rotates its certificate on the platform's schedule. A pin there breaks installs and builds for no security gain (no real money, no real customer data on staging). Production pins are compile-time constants, so a rotation breaks *running* apps, not builds — hence the second pin rule below. |
| Certificate pinning (admin) | **One pin today, not two** | `CERT_PINNING.md` asks for the current certificate plus the next one. No backup certificate has been issued yet, so there is nothing truthful to put in the second slot. **Owner action:** issue the next certificate and append its `sha256/…` to `CertificatePinning.defaultProductionPins` (iOS) and `azmnAdminCertPins` (Android) before the admin app ships. |


## NATIVE-02 - catalogue, categories, product, store, search, Q&A, full auth

| Area | Difference | Why |
|---|---|---|
| Category tiles (both) | Text on the brand tile colour, no photo | The Flutter app ships about 120 bundled CC0 photos under `assets/categories/`. A binary asset cannot travel through the patch channel (ASCII, line-based), so the photos need their own asset package. Every other part of the tile matches: three to a row, the same 0.82 aspect, the same corner radius. |
| Icons (both) | Material icons: house, grid, card, cart, list, arrow-back, chevron | The Flutter app draws its own icon set. Redrawing it as vector assets is an asset step, not a layout one; the sizes come from `AzmnSizes`. |
| Home header (both) | No sunburst header, hero carousel, Protected Deal banner, flash-deal countdown or coupons row | The Flutter home's own source records that the reference elements with no real data source (flash-sale countdown, coupons row, sponsored card, installments banner, recently-viewed rail) were removed by the owner's decision; the rest are that same class. What is drawn is what has a real source: search, category chips, featured rail, latest rail, recently viewed. |
| Product page (both) | No buy-now button | The add-to-cart button landed with NATIVE-03 (the cart it writes to exists now). Buy-now is not in any package yet, and a dead button is what NATIVE-01 ruled out. |
| Search (both) | No recent-searches list under the empty search screen | It is device-local state in Flutter with no API behind it; it lands with the search polish inside NATIVE-03. |
| Product page photos (both) | A horizontal strip of full-width images, not a paged carousel with dots | Same photos, same order; the page indicator belongs with the gallery polish, and the strip never hides an image. |
| Wishlist and publish affordances (both) | Not drawn | Neither is in this package. |

## NATIVE-03 - cart, checkout, orders, wallet

| Area | Difference | Why |
|---|---|---|
| Checkout pricing (both) | Priced on a saved delivery address only; no map picker and no governorate-only quote | The Flutter checkout also prices by a location picked on the device (`features/location/quick_location.dart`, `map_picker_screen.dart`) and by a governorate alone when the buyer has not saved an address. That path needs the location package's map and geocoding work, which is not in this package. What is here covers the saved-address case, and an address form keeps a buyer with no address from a dead end. |
| Address form (both) | Create only; the address book (list, edit, delete, set default) is not here | The Flutter address book lives at `/account/addresses`, which the account package owns. The form here exists so checkout is usable; it calls the same create-address endpoint the account screens will. |
| Checkout note and coupon | No note field, and the coupon is the one already on the cart | The note and the coupon override are optional fields of the same request; the cart owns the coupon, and the Flutter screen shows the same value. Adding a note field is one line once a screen owns it. |
| Order detail (both) | Totals and the cancel-unpaid action only; no seller sub-orders, receipt upload, problem report or returns | Those are separate endpoints and separate screens in Flutter; the package draws the state and the action the server says is allowed, and each of the others is its own package. |
| Wallet (both) | Read-only: available, pending and the recent activity from `/wallet` | Top-up, payout and payout accounts are separate endpoints with their own screens in Flutter, and they spend money; they are not in this package. |
| Quantity stepper (both) | A minus, the number and a plus; the minus at 1 removes the line | The API has no delete-line call, and the Flutter client sends quantity 0 for the same reason. |
| Cart badge | The tab shows the item count from `/cart` | The Flutter shell draws the same count. It is fetched once at sign-in and after every cart write, so it is never a local guess. |
| The cash-on-delivery fee (both) | Its own line above the total, and the total already includes it | Flutter writes the sentence in Dart inside the checkout widget instead of the ARB, so the key codFee was added to both ARB files for the native catalogues. The number the buyer approves is the same one either way, and the order carries it as the expected total. |

## NATIVE-04 - wallet actions and protected deals

| Area | Difference | Why |
|---|---|---|
| Wallet (both) | Now the whole `/wallet`: all eight buckets, the per-source split, the payout gate and the top-up summary | Supersedes the NATIVE-03 line that called the wallet read-only. It was read-only there because these screens did not exist yet. |
| Deposit form (both) | Not drawn. The wallet shows the top-up summary only when the server opens `wallet.topUpEnabled`; the deposit route shows the stub | Top-up is off (Real Money stays OFF) and the endpoint takes a multipart proof file. The route exists so a deep link is not dead. |
| Adding a receiving account (both) | The list and the archive action are drawn; adding a new account is not | The request body is a union in which every field is required, and Flutter's form is type-specific (bank / InstaPay / wallet) with its own validation. Archiving is what a payout needs today. |
| Payout request (both) | Amount, destination, the server's own preview, then the request, then the list with cancel | Parity with Flutter except two text-only lines: the "payout on the web" note and the test-payout notice. They land with the seller statement in NATIVE-07/08. |
| New deal (both) | One create form (title, description, condition, quantity) that opens the deal page | Flutter's wizard saves the later steps one map-shaped body at a time (`saveDealStep`): photos, terms, delivery method, review. Those land with the terms form. |
| Deal page (both) | The actions come from `allowedActions`. Offer accept and reject ship; a change request does not | A change request carries its own message and belongs with the terms form, which is not in this package. |
| Deal photos (both) | No photo upload | `addDealPhotos` is multipart and needs the picker. The deal page shows `evidenceCount` so the count is never hidden. |
| Deal conversation (both) | The button opens the thread through `openDealConversation` and nothing more | Messaging is NATIVE-06's package. Opening the thread is the boundary; the screen is not drawn here. |
| Seller statement (both) | Not drawn | It belongs to the seller surface in NATIVE-07/08. |

## NATIVE-05 - returns, disputes, order actions and reviews

| Area | Difference | Why |
|---|---|---|
| Photo evidence (both) | No photo picker on a return, a dispute reply, a dispute or a product review | Those four writes are multipart with a file list; the text-only body is a complete request and the server accepts it. The picker is one asset step and lands with the account package, which needs it for the avatar. |
| Product reviews, iOS | The store review is written on iOS; the per-item product review is not | `reviewProduct` is one of the multipart writes above. The list still shows which items already have a review. |
| Opening a return, iOS | The list, one return, shipping it back and escalating are drawn; opening a new return is not | `createReturn` is multipart (`items` is a JSON field and `evidence` a file list). Android sends it with the text fields only. |
| Opening a dispute or replying, iOS | The list and one case are drawn; opening and replying are not | `openDispute` and `replyDispute` are the same multipart shape. Android sends both with text only. |
| Order receipt (both) | The receipt file id is fetched but the file is not opened | Opening it needs the shared file downloader, which the account package brings with the documents it also has to open. |
| Return timeline (both) | Six steps with the reached ones highlighted, not the Flutter tracking timeline widget | The Flutter widget draws times per step; the API sends one `createdAt` and no per-step times, so a time per step would be invented. |
| Order actions (both) | Problem, cancellation request, confirm receipt and review are their own screens, reached from the seller order block on the order | Flutter puts them behind the same routes; the order screen here now lists the seller orders with the actions the server allows on each. |

## NATIVE-07A - the store: application, orders, catalogue, dashboard

| Area | Difference | Why |
|---|---|---|
| Store messages (both) | The seller centre does not draw a messages row | The store conversation surface belongs to the messaging package (NATIVE-06). Opening a buyer thread from an order is a hook there; the centre stays out of it. |
| Identity and application uploads (both) | The identity card's photos, the commercial registration document, the store logo and the payout account form are not drawn | All four are multipart writes and need the document picker, which is not in this package. The application screen draws the server's checklist, so what is still missing is visible instead of hidden. |
| Product images (both) | Adding and deleting images is not drawn | `addSellerProductImages` is multipart. The editor shows the images the server already has and how many, and the rest of the editor works without them. |
| Product logistics (both) | The weight, the dimensions and the return-policy override are not editable | The editor response carries the processing days and the return policy but not the weight or the dimensions, so a save built from this screen would send empty values over numbers the store had already set. The form waits for a response that returns them. |
| New product (both) | The catalogue can be filtered, opened and edited; a new product is not created from the app | Creating one starts from a category, and the category picker is the catalogue's tree, which this package does not draw. The editor's save is disabled when the server sends no category, so it never writes half a product. |
| Variant prices (both) | The editor changes the stock of each variant, not its price | The variant list endpoint replaces the whole list and takes the price in piastres; the Flutter editor sends the same shape. Prices move with the catalogue package so a price edit is never sent from a screen that cannot show the commission. |
| CSV export, funds, statement, payouts, coupons, flash deals, questions, store returns, store disputes (both) | Not drawn in 07A | They are the store's money and inbox surfaces and they are NATIVE-07B. |
| Order steps (both) | The buttons are exactly the server's `allowedActions`, in the Flutter order | A step that is not offered is not drawn, and the note under the action is the server's answer, not a local guess. |

## NATIVE-07B - the store's money, its questions and its cases

| Area | Difference | Why |
|---|---|---|
| Adding a payout account (both) | The account the server has is shown; a new one is not added | The body is a union in which every field is required (bank, InstaPay and wallet in one shape), the same reason NATIVE-04 leaves the buyer's receiving account out. The funds screen links to the identity card, which is the other gate a payout needs. |
| Payout request (both) | Amount in pounds, the server's preview, then the request, then the list with cancel | The preview is the server's own arithmetic; the app shows `netPiastres`, the warnings and the violations and never divides anything. `clientKey` is reused until a request lands, so a retry is the same request. |
| Statement (both) | The totals and the ledger rows the server returns, newest first, with no date filter | Flutter's statement screen has the same rows; the period filter it draws is not in the response, so it is not offered here. |
| Coupons and flash deals (both) | Not drawn in 07B | They are the promotions surface and they land in 07C, together with the CSV export. The store centre does not show their row yet. |
| CSV export (both) | Not drawn | The endpoint returns the CSV text itself (`SellerOrdersCsv.csv`), and writing or sharing a file needs the document layer the uploads also wait for. |
| Answering a question (both) | One answer per question, in the store's own words, with the server's review status after it is sent | The Flutter screen allows the same single answer; a second answer is a second call and the server decides. |
| Store returns (both) | The steps are exactly `allowedActions`; the note, the refund and the inspection fields are not sent | `runStoreReturnStep` takes an optional note, reason, `restock` and `includeShipping`. The four optional fields change money or stock and need their own form, so this package sends the step alone and the server's default applies. |
| Store disputes (both) | Text replies only | `replyStoreDispute` is multipart with an attachment; the text body is a complete reply, the same as NATIVE-05 for the buyer's side. |
| Answer moderation (both) | The answer's status is shown after it is sent | The endpoint answers with `status` and `heldMessage`; a held answer says so instead of pretending it is published. |

## NATIVE-07C - promotions and the orders file

| Area | Difference | Why |
|---|---|---|
| Creating a coupon (both) | The list, the code, the type, the value, the window and the pause/resume action are drawn; a new coupon is not created from the app | `createSellerCoupon` needs a start and an end (`startsAt`, `endsAt`). A coupon sent with no window is either rejected or live for the wrong period, and a discount is money, so the form waits for the date picker instead of sending nulls. |
| Submitting a flash deal (both) | The submitted deals and the server's decision are drawn; submitting one is not | Same two dates, plus the product and the variant to discount. Flutter's sheet picks both; the picker is not in this package. |
| Coupon pause (both) | Pause and resume only, and only on a coupon that is active or paused | The endpoint flips one boolean; the server still decides whether that coupon may change state, and the answer replaces the row. |
| Orders CSV (both) | The CSV is fetched and shown as selectable text, not saved or shared | The endpoint returns the document's text (`SellerOrdersCsv.csv`). Writing or sharing a file is the document layer, which this package does not have; the text is complete and can be selected. |

## NATIVE-08A - the account book

| Area | Difference | Why |
|---|---|---|
| Profile edit (both) | The profile is shown by the me screen; the name and the marketing opt-in are not editable | `updateMe` takes the whole name and the opt-in flag, and the me screen is not a form. The endpoint is wrapped, so the form is one screen away. |
| Address editing (both) | The list and the delete are drawn; a new address comes from the checkout form (NATIVE-04) and editing one is not drawn | `updateAddress` takes the same full body as create. Reusing the create form means moving it out of checkout first; the delete is what the account book needs today. |
| Price alerts (both) | Not drawn | There is no list screen in Flutter either: an alert is set from the product page with the bell. The endpoints are wrapped, and the product page that shows the bell belongs to the catalogue package. |
| Wishlist (both) | The saved products with the remove action; a tap opens the product | Flutter draws the same list. `productIds` in the response is ignored because `items` already carries the cards. |
| Blocked stores and people (both) | The list with an unblock per row | Adding a block is on the store page and the conversation, which are other packages; the account book is where they are undone. |
| Devices (both) | Every session with its device, its last seen time and a sign-out, plus one sign-out for the others | The current session is marked and never offers a sign-out of itself. |
| Deletion request (both) | The request, its state, the server's blockers, and the two actions | Nothing is deleted from the app: the request is recorded and a person finishes it, so the screen shows the state the server returns after each call. |

## NATIVE-08B - support and reports

| Area | Difference | Why |
|---|---|---|
| Opening a ticket (both) | The type, the subject and the body; the attachment is not drawn | `openSupportTicket` takes one file. The picker is not in this package and a text ticket is complete; the type list is the server's own enum. |
| Replying to a ticket (both) | Text replies, shown only when the server lists `REPLY` in `allowedActions` | Same multipart attachment. The screen also prints the server's own note that a reply reopens the ticket. |
| Rating a ticket (both) | Not drawn | `RATE` appears in `allowedActions` only after the ticket is resolved; the star row is one screen and it is not in this package, so the action is left to the server's list rather than drawn as a dead button. |
| Reopening a ticket (both) | Not drawn | `reopenSupportTicket` takes a deal-cancellation body type whose fields belong to the deals package; a reopen reason typed here would be a second shape of the same request. |
| Reporting a product, a store or a person (both) | The reasons endpoint is wrapped; the form is not drawn | A report always names its target, and the target comes from the product page, the store page or the conversation, which are other packages. Drawing a form here would ask the buyer to paste an id. |
| My questions (both) | Not drawn | The questions this account asked are listed by `listMyQuestions`; Flutter reaches them from the product page, and the seller's inbox (NATIVE-07B) is where they are answered. |

## NATIVE-07D - the store on iOS: the centre and the orders

| Area | Difference | Why |
|---|---|---|
| The centre's menu (iOS) | The rows the membership's permissions allow are all drawn; the screens behind the ones that land in 07E-07G answer the registry's "unavailable" message until their package replaces it | The Android centre drew the same rows from 07A. Hiding a row here would make the two builds disagree about what the store can do, and the permission gate is the server's own list. |
| The store application (iOS) | The centre's action for "no store" and for "cannot operate" pushes `seller/apply`, which answers "unavailable" until 07E | Same reason: the route exists in the registry from this package so the button is never a dead end, and the form itself is the next package's. |
| The orders list (iOS) | The server's pages, newest first, with the paid amount per order and a load-more button; no status filter chips | The endpoint takes a status, and the Flutter list has no chips either: a store reads its orders in the order they came in. |
| The order's step buttons (iOS) | Only the steps the server put in `allowedActions`, in the same drawing order as Android, each with the server's own confirmation notice | The steps are the server's; the list here is only the order they are drawn in, and an unknown step keeps its code on the button rather than a label nobody wrote. |
| The shipment (iOS) | The carrier and the tracking number; the waybill file is not drawn | `saveSellerShipment` takes the file as one multipart part. The picker is not in this package and a shipment without a waybill is a complete shipment. |
| The rating (iOS) | Shown to one decimal, and a store nobody rated shows the same dash as a missing amount | The server sends a number and a count; the count is what decides whether there is a rating to show. |
| The buyer's address (iOS) | The governorate, city, district, street and building joined in that order; the rest of the address is not printed | Same five fields the Android order page joins; floor, apartment and landmark are in the response and are read by nobody in either build. |

## NATIVE-07E - the catalogue on iOS: the list and one product

| Area | Difference | Why |
|---|---|---|
| The product's long fields (iOS) | The description, the key features, the condition notes, the defects, the accessories and the warranty are single-line fields | The shared field is one line in both builds (`AzmnField`); the features are still split on newlines on the way back, so a pasted list keeps its items. A multi-line field is a design-system change, not a screen change. |
| Adding a product (iOS) | The list and the editor are drawn; creating a new product is not | `createSellerProduct` takes the category and the first variant, which is the wizard Flutter draws before this editor. The endpoint is wrapped, so the create screen is one screen away and the editor it lands on is this one. |
| The product's images (iOS) | Not drawn | Uploading needs the file picker and the file endpoints, which are the catalogue package's (NATIVE-03); this editor is the words, the price and the stock. |
| The used grade (iOS) | The four server grades as tappable words, shown only when the condition is used | The server's enum is the list; a grade is never sent for a new product, so a new product cannot carry a leftover grade. |
| The variants (iOS) | The sku and the price as the server gave them, and the stock as a number field; the whole list is sent back | The endpoint replaces the list, so every row carries the values the server gave and only the stock is new. Prices are never edited here, which is why no price can drift. |
| The lifecycle actions (iOS) | Submit, list or unlist, out of stock, archive - each drawn as its own button, and submit is enabled only while the product is a draft | The server's status decides; the buttons do not invent a fifth state. The submission problems the server lists are printed above them. |

## NATIVE-07F - opening a store on iOS: the application and the identity card

| Area | Difference | Why |
|---|---|---|
| The application's uploads (iOS) | The national id photos, the commercial registration document and the payout account are not drawn; the server's checklist says which step is still missing | Each of them is a file upload with its own endpoint, and the picker is not in this package. The checklist is the server's own answer, so a missing step is visible instead of hidden behind a form that would fail. |
| The store's logo (iOS) | Not drawn | `saveSellerApplicationStore` takes it as one multipart part and it is optional; a store step without a logo is a complete step. |
| The governorates (iOS) | A horizontal row of names, the picked one in the brand colour, from the same endpoint the checkout address uses | Same list and same endpoint as Android; the id is what the server prices shipping by, so the name is never sent as text. |
| The terms tick (iOS) | The agreement row is drawn by this screen and its value is what enables submit | The shared checkbox is not in the iOS design layer, so the row lives with the screen that needs it; the submit button reads the same binding, so a tick cannot be cosmetic. |
| The national id (iOS) | Typed once in the identity form and never shown back; only the last four digits come back from the server | The server stores it encrypted and returns the tail, which is the same thing the Flutter screen shows. |
| The identity card screen (iOS) | Read only: the state, the name, the last four digits and the reason when the server asked for more | The photos are uploads. The screen is where a store reads what the server decided, and the notice says why the document is needed. |

## NATIVE-07G - the store settings and the shipping table on iOS

| Area | Difference | Why |
|---|---|---|
| The returns header (iOS) | The card is headed by the return policy's own title and the voluntary days are the field under it, instead of the sentence with the number inside it | That sentence carries a placeholder, and the iOS catalogue formats placeholders positionally; the two builds show the same numbers, one as a sentence and one as a field. |
| Who pays the return's shipping (iOS) | Three tappable words, the picked one in the brand colour | The three are the server's enum (`SELLER`, `BUYER`, `BY_REASON`), the same words the buyer reads on the return screen. |
| The settings save (iOS) | The whole settings object is written back, including the return conditions and the shipping policy the form does not edit | The endpoint replaces the settings; sending the values the server gave keeps what this screen cannot see from being cleared. The structured condition keys are left out of the request rather than sent as null, so the server keeps its own list. |
| The shipping table (iOS) | Every governorate the server returned, a switch, the fee in whole pounds and the two delivery days; the whole table is saved at once | Same as Android: the endpoint replaces the table, and the fee is typed in pounds and sent in piastres. |
| The store's logo and banner (iOS) | Not drawn | Both are uploads with their own endpoints, and the picker is not in this package. The response carries their urls, so the screen knows they exist. |

## NATIVE-07H - the store money on iOS: the balance, the payouts and the statement

| Area | Difference | Why |
|---|---|---|
| The open payout count (iOS) | The count is drawn as a labelled figure instead of the sentence with the number inside it | That sentence carries a placeholder and the iOS catalogue formats placeholders positionally; the number is the server's either way. |
| The payout account form (iOS) | The account the server already has is shown; adding one is not drawn | `addSellerPayoutAccount` takes a union of a bank account and a wallet, and the app's own receiving-account form was deferred for the same reason (NATIVE-04). The screen says which account the money would go to, and the identity row is one tap away. |
| A new payout request (iOS) | The amount is typed in pounds, the server previews what would arrive, and the request is sent only when the preview came back with no violations | Same rule as Android and as the wallet: the app never divides a payout, and a preview that lists a violation is not a preview that fits. |
| The repeated request (iOS) | A client key is held for as long as the form is open and replaced after a request is accepted | The server answers `created: false` for the same key, so a retry after a lost response is the same request instead of a second one; the screen prints that answer instead of pretending it sent. |
| The payout list (iOS) | The amount, the state, the created date, the reference and the server's reason, with a cancel only on the rows the server marked cancellable | A transfer the server could not confirm is never retried or resolved by the app, which is why the state word is the server's own. |
| The statement (iOS) | The server's totals, then every ledger row with its own net effect | Nothing is added up on the phone: the totals are the ledger's, and a row the server did not send is a row the screen does not show. |

## NATIVE-07I - the store's inbox on iOS: the questions, the returns and the disputes

| Area | Difference | Why |
|---|---|---|
| The waiting-questions count and the average first response (iOS) | Drawn as two labelled figures instead of the sentences with the numbers inside them | Both sentences carry placeholders and the iOS catalogue formats placeholders positionally; the figures are the server's own either way. |
| Answering a question (iOS) | The field is drawn only on a question the server marked unanswered, and the answer's own state is printed after it | The server decides whether an answer is published or held, so the screen repeats that answer instead of assuming publication. |
| The store's returns (iOS) | The list is the server's summaries; one return is read whole, and only the steps in `allowedActions` are drawn | The step words are the buyer's own words for the same case, so a store and a buyer read the same five steps. |
| The return's fields (iOS) | The order label, the reason, the refund and the description, then the returned lines with their quantities | The endpoint returns the whole case; the screen draws the part a store decides on, and the note above the buttons says what approving means. |
| The store's disputes (iOS) | The list, then one case with its messages and a reply field | A reply is a multipart body on the server; the attachment is not drawn because the picker is not in this package, and a text reply is a complete reply. |
| The case mapping (iOS) | The buyer's and the store's screens share one mapper per case type | Both sides of a return and a dispute read the same server schema, so a second mapper would be a second place for the two to disagree. |

## NATIVE-07J - the store's promotions and the orders CSV on iOS

| Area | Difference | Why |
|---|---|---|
| Creating a coupon (iOS) | Not drawn; the list shows the coupons the store has, each one pausable and resumable | A coupon needs a start and an end date and the date picker is not in this package, so the form is left out rather than sending a discount with no window. |
| Creating a flash deal (iOS) | Not drawn; the list shows the deals the store submitted with the server's status and its decision note | Same reason as the coupon: the deal's window is two dates. The note above the list says the deal runs after approval and must undercut the lowest price of the last thirty days. |
| A coupon's value (iOS) | A percentage is drawn as whole percent from `percentBps`, a fixed coupon as pounds from `fixedPiastres` | The server sends basis points; the buyer reads a percentage. |
| The coupon's window (iOS) | The start and the end are drawn as two dates under the coupon, not as the countdown the buyer's catalogue uses | The store reads when the coupon runs, not how long is left. |
| The minimum order (iOS) | Drawn as one labelled figure from `minOrderPiastres` | The label carries a placeholder in the sentence form and the iOS catalogue formats placeholders positionally. |
| The sold quantity (iOS) | Drawn as `sold / total` beside the deal's price | The sentence form carries two placeholders; the ratio is the same two numbers. |
| The orders CSV (iOS) | The document's text is shown selectable as it arrived; it is not saved to a file and not shared | The endpoint answers with the text, and writing a file belongs to the document layer, which this package does not have. |
| Pausing and resuming (iOS) | The switch is drawn only on an active or a paused coupon, and the list is read again after the server answers | A draft, a pending or an expired coupon has no pause to flip, and the row shows the state the server settled on. |

## NATIVE-08C - the account's own pages on iOS

| Area | Difference | Why |
|---|---|---|
| The account list (iOS) | One entry on the profile card opens a list, and each page is a screen of its own | The card has room for the seller entry and the sign-out; the list keeps the six pages reachable without scrolling the card. |
| Editing an address (iOS) | Not drawn; the book reads the server's addresses and deletes one | Editing reuses the create form's body, and that form belongs to the checkout package, so a second copy here would be a second place for the two to disagree. |
| An address's line (iOS) | Street, building, district and city joined with a comma, with the empty parts left out | The server sends each part separately and the four are what a courier needs. |
| Adding a block (iOS) | Not drawn here; the page reads the blocked stores and people and unblocks one | Blocking is offered on the store page and on a conversation, which another package owns. |
| A session's name (iOS) | The device's name, else its platform, else its user agent, else the session id | A session created by an older build carries none of the first three. |
| Signing out the other devices (iOS) | One button below the list, drawn whatever the list holds | The server decides which sessions go; the screen only asks it. |
| The deletion request (iOS) | The reason is optional, the status is the server's own word, and each blocker is drawn with its count | The server refuses a request with open operations, so the blockers are shown before the button and the button stays for a request already recorded. |
| The deletion's words (iOS) | The pending line is drawn as a labelled figure | The sentence form carries a placeholder and the iOS catalogue formats placeholders positionally. |

## NATIVE-08D - the support tickets on iOS

| Area | Difference | Why |
|---|---|---|
| The types the form offers (iOS) | Nine types, the ones the catalogue has a word for; the rest keep their server codes out of the list | The server accepts more types than the app has words for, and a form of raw codes is worse than a shorter list. |
| The ticket's kind (iOS) | `SELLER` and `SELLER_FINANCE` read as the same word | Both name the store's money in the catalogue. |
| Opening a ticket (iOS) | A multipart body with the type, the subject and the text; the attachment field stays empty | The picker is not in this package, and a ticket without a screenshot is still a complete ticket. |
| The reply (iOS) | Drawn only when the server lists `REPLY` in the ticket's allowed actions, with the note that a reply reopens it | The server decides whether the ticket takes a reply; the screen repeats that instead of assuming it. |
| The ticket's head (iOS) | The type and the ticket number are drawn as labelled figures | Both sentence forms carry placeholders and the iOS catalogue formats placeholders positionally. |
| A message's side (iOS) | Staff and the account's own messages are drawn the same way, each with its time | The server sends the side, and the conversation reads in order either way. |

## Snapshot ceiling

For these screens the ceiling is the design system's own numbers: `AzmnSizes.fieldHeight` (52), `AzmnSizes.buttonHeight`
(52), `AzmnSpacing` values, and the type scale from `tokens.dart`. A screenshot pair is compared on those, not on font
rasterisation.

## NATIVE-06 - classifieds, messaging, notifications, push, deep links

| Area | Difference | Why |
|---|---|---|
| Chat attachments (both) | Sending a message is text-only; the attachment picker is not wired | The send operation's body is multipart form data (`body`, `clientKey`, `attachments`). `clientKey` is the retry key the server deduplicates on and is kept across retries exactly as Flutter keeps it. The multipart Input shape cannot be written correctly without the generated Swift in front of the writer, and a guessed one is worse than a declared gap, so attachments are deferred to a fix package; the kit protocol already carries the parameter so callers do not change. Receiving still shows an attachment action, because reading one is a plain file download. |

## PKG-CLEARCART-01 - «تفريغ السلة» on both apps

| Area | Difference | Why |
|---|---|---|
| The clear-cart icon (both) | Material `Delete` on Android, the SF Symbol `trash` on iOS, both in the error colour before the label | Flutter draws `delete_sweep_outlined`. The icon is decorative: the label is the control's name and it is the same ARB string on all three, so no meaning is lost and no icon asset is needed. |
| Where the button sits (both) | One row above the price-change notice, aligned to the end, drawn only when the cart has lines | Flutter's list has the same button in the same place, gated on the same condition (a non-empty cart). |
| The confirmation (both) | The platform's own dialog: Material 3 `AlertDialog` on Android, `alert` with a destructive role on iOS | Flutter draws `EdmnConfirmationDialog` with a destructive primary button. Title, body, confirm word and cancel word are the same four ARB strings on all three apps. |

## Admin app

- Android and iOS both render status chips from the same server code -> sentence map and the same tones; an unknown code
  prints as it is, neutrally, in both. No visual difference intended.
- Money is integer piastres formatted once at render time in both apps (grouping, dropped trailing zeros, single decimal,
  the Arabic pound suffix). No amount is computed on the device in either app.
- The admin iOS app reads the same endpoints as the Android admin app through `AdminGatewayLive` (PKG-NATIVE-09-ios-fix-1);
  before that package its screens showed the shipped "not available yet" sentence instead of data.
