import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The product page: photos, title, the chosen variant's price, the variants, the facts the seller gave, the specs, the
/// reviews and the questions. Buying belongs to the cart package; nothing here draws a dead button for it.
struct ProductView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let slug: String
    /// LINK-QA-01: a `/product/{slug}#qa` link opens this page scrolled to its questions section.
    var focusQA: Bool = false

    var body: some View {
        LoadView(key: slug, cacheKey: "product:\(slug)", load: { [gateway = model.gateway, slug] in try await gateway.product(slug: slug) }) { product in
            ProductBody(model: model, router: router, wishlist: model.wishlist, product: product, focusQA: focusQA)
                // The page used to open under an empty bar; the product's own name sits there, inline so it never
                // pushes the photos down.
                .navigationTitle(product.displayTitle)
                .navigationBarTitleDisplayMode(.inline)
        }
        .background(AzmnColors.background)
    }
}

private struct ProductBody: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    /// Observed on its own: a save changes the store, and AppModel does not republish for it.
    @ObservedObject var wishlist: WishlistStore
    let product: ProductData
    var focusQA: Bool = false
    @State private var variantIndex = 0
    @State private var added = false
    @State private var adding = false
    @State private var buying = false
    /// CHROME-01: why the last add failed (stock, limit, network). The buttons used to stop spinning and say nothing.
    @State private var addError: String?
    @State private var quantity = 1
    @State private var viewedIntent = IdempotencyIntent()
    @State private var wishlistNotice: LocalizedStringKey?
    @State private var savingWishlist = false

    private var variant: VariantData? {
        product.variants.indices.contains(variantIndex) ? product.variants[variantIndex] : nil
    }

    /// The questions section's anchor. One constant so the marker and the scroll cannot drift apart.
    private static let questionsAnchor = "product-questions"

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                images
                header
                if product.variants.count > 1 { variantPicker }
                addedNotice
                saveRow
                storeRow
                SafetyMenu(model: model, target: .product(id: product.id, storeSlug: product.storeSlug))
                section("productDescription", product.description)
                section("conditionNotes", product.conditionNotes)
                section("defects", product.defects)
                section("includedAccessories", product.includedAccessories)
                section("warranty", product.warrantyInfo)
                processingDays
                specs
                ProductReviews(model: model, slug: product.slug)
                ProductQuestionsPreview(model: model, router: router, product: product)
                    .id(Self.questionsAnchor)
            }
            .padding(.bottom, AzmnSpacing.xxl)
        }
        // LINK-QA-01: the questions sit at the end of a page that loads in pieces, so the scroll is retried once: the
        // first attempt can land before the section has its height, and a single early scroll leaves the page at the top.
        .task(id: focusQA) {
            guard focusQA else { return }
            for delay in [UInt64(300_000_000), UInt64(900_000_000)] {
                try? await Task.sleep(nanoseconds: delay)
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(Self.questionsAnchor, anchor: .top)
                }
            }
        }
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .task(id: product.id) {
            // The anonymous view ping and, when signed in, the recently-viewed record. Neither is ever shown as an error.
            if model.session != nil {
                do {
                    try await model.gateway.recordRecentlyViewed(
                        productId: product.id,
                        idempotencyKey: viewedIntent.key
                    )
                    viewedIntent.onSuccess()
                } catch let failureCode as AuthFailure {
                    viewedIntent.onFailure(code: AppModel.problemCode(failureCode))
                } catch {
                    viewedIntent.onFailure(code: nil)
                }
            }
        }
        // Once per product, not on every appearance: `onAppear` fires again when the buyer comes back from a pushed
        // screen (the store, the reviews), and reset the variant they had chosen to the first available one.
        .onChange(of: product.id, initial: true) { _, _ in
            variantIndex = product.variants.firstIndex { $0.available } ?? 0
        }
    }

    private var images: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: AzmnSpacing.xs) {
                ForEach(product.images, id: \.url) { image in
                    RemoteImage(url: image.url)
                        .frame(width: 280, height: 280)
                        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    /// Flutter's header (`browse_screens.dart:432-478`): the title at `section` w800, the brand, the rating stars, the
    /// condition and stock chips, then the chosen variant's price with the struck price and the flash badge beside it.
    private var header: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            // Flutter puts the share button beside the title, in the header row (`browse_screens.dart:435-441`).
            HStack(alignment: .top, spacing: AzmnSpacing.xs) {
                Text(product.displayTitle)
                    .font(AzmnCairo.font(size: 20, weight: .heavy))
                    .lineSpacing(7)
                    .foregroundStyle(AzmnColors.textPrimary)
                Spacer(minLength: 0)
                ShareLink(item: shareText) {
                    AzmnIcons.glyph(AzmnIcons.shareRounded, size: AzmnSizes.icon)
                        .foregroundStyle(AzmnColors.primary)
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel(Text("share"))
            }
            if let brand = product.displayBrandName {
                Text(azmnFormat("brandLabel", brand)).font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
            }
            if product.ratingCount > 0 { rating }
            if let variant {
                HStack(spacing: AzmnSpacing.xs) {
                    Text(AzmnMoney.egp(variant.dealPricePiastres ?? variant.pricePiastres))
                        .font(AzmnType.priceLarge.font)
                        .foregroundStyle(variant.dealPricePiastres != nil ? AzmnColors.error : AzmnColors.textPrimary)
                    if variant.dealPricePiastres != nil {
                        struck(variant.pricePiastres)
                        flashBadge
                    } else if let compare = variant.compareAtPricePiastres, compare > variant.pricePiastres {
                        struck(compare)
                    }
                    Spacer(minLength: AzmnSpacing.xs)
                    AzmnStatusChip(key: variant.available ? "available" : "unavailable", tone: variant.available ? .success : .danger)
                }
            }
            if let installmentAmount {
                InstallmentLineView(model: model, amountPiastres: installmentAmount)
            }
            PriceAlerts(model: model, router: router, productId: product.id, inStock: variant?.available == true)
            HStack {
                AzmnStatusChip(key: product.isNew ? "conditionNew" : "conditionUsed", tone: .info)
                Spacer()
                AzmnQuantityStepper(value: quantity, enabled: variant?.available == true) { quantity = $0 }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
    }

    /// The text Flutter shares (`share.dart:40-41`): the product's shown name, the chosen variant's price and the
    /// public link on the web origin the app already deep-links to.
    private var shareText: String {
        let price = variant?.pricePiastres ?? (product.variants.isEmpty ? 0 : product.variants[0].pricePiastres)
        return String(
            format: String(localized: "shareProductText"),
            product.displayTitle,
            AzmnMoney.egp(price),
            "https://" + DeepLinks.shareHost + "/product/" + product.slug
        )
    }

    /// Flutter's `InstallmentLine` runs only for a signed-in shopper and only on a positive amount
    /// (`engage_widgets.dart:71-78`); the price it quotes is the one the page shows, the flash deal's when there is one.
    private var installmentAmount: Int? {
        guard model.session != nil, let variant else { return nil }
        let amount = variant.dealPricePiastres ?? variant.pricePiastres
        return amount > 0 ? amount : nil
    }

    /// Five stars filled to `ratingAvg.round()` and the review count beside them (`browse_screens.dart:445-452`).
    private var rating: some View {
        let filled = Int(product.ratingAvg.rounded())
        return HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { star in
                AzmnIcons.glyph(star <= filled ? AzmnIcons.starRounded : AzmnIcons.starBorderRounded, size: AzmnSizes.icon)
                    .foregroundStyle(AzmnColors.warning)
            }
            Text(verbatim: "(" + String(product.ratingCount) + ")")
                .font(AzmnType.body.font)
                .foregroundStyle(AzmnColors.textSecondary)
                .padding(.leading, AzmnSpacing.xxs)
        }
    }

    /// The live flash deal's badge (`browse_screens.dart:466-472`): `error` fill, the small radius, the caption face at
    /// w800 in `onPrimary`.
    private var flashBadge: some View {
        Text("flashDeal")
            .font(AzmnCairo.font(size: 11, weight: .heavy))
            .lineSpacing(4.4)
            .foregroundStyle(AzmnColors.onPrimary)
            .padding(.horizontal, AzmnSpacing.xs)
            .padding(.vertical, AzmnSpacing.xxs)
            .background(AzmnColors.error)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }

    private func struck(_ piastres: Int) -> some View {
        Text(AzmnMoney.egp(piastres))
            .font(AzmnType.body.font)
            .strikethrough()
            .foregroundStyle(AzmnColors.textSecondary)
    }

    /// Flutter's processing-days line (`browse_screens.dart:512-516`): an info notice with the shipping icon.
    @ViewBuilder private var processingDays: some View {
        if let days = product.processingDays {
            AzmnNoticeBox(
                tone: .info,
                icon: AzmnIcons.localShippingOutlined,
                content: Text(String(format: String(localized: "processingDays"), days))
            )
            .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    private var variantPicker: some View {
        VStack(alignment: .leading) {
            AzmnSectionHeader(key: "chooseVariant")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AzmnSpacing.xs) {
                    ForEach(Array(product.variants.enumerated()), id: \.element.id) { index, v in
                        Button { variantIndex = index } label: {
                            Text(v.label)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(index == variantIndex ? AzmnColors.onPrimary : (v.available ? AzmnColors.textPrimary : AzmnColors.disabled))
                                .padding(.horizontal, AzmnSpacing.md)
                                .padding(.vertical, AzmnSpacing.xs)
                                .background(index == variantIndex ? AzmnColors.primary : AzmnColors.subtle)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
    }

    /// The "added to the cart" line Flutter shows after a plain add; the buy-now path stays quiet.
    @ViewBuilder private var addedNotice: some View {
        if added {
            Text("addedToCart")
                .font(AzmnCairo.footnote)
                .foregroundStyle(AzmnColors.success)
                .padding(.horizontal, AzmnSpacing.screen)
        }
        if let addError {
            AzmnNotice(key: problemKey(addError), tone: .danger)
                .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    /// Flutter's product page puts buying in a pinned bottom bar (`browse_screens.dart:383-419`): a secondary
    /// "add to cart" and a primary "buy now" in the Acid Lime accent with the flash icon, each half the width with an
    /// `sm` gap, and one disabled primary carrying the cart icon when the chosen variant is unavailable.
    @ViewBuilder private var bottomBar: some View {
        if let variant {
            HStack(spacing: AzmnSpacing.sm) {
                if variant.available {
                    AzmnSecondaryButton(
                        key: "addToCart",
                        loading: adding,
                        enabled: !adding && !buying,
                        icon: AzmnIcons.addShoppingCartRounded
                    ) {
                        buy(quiet: false)
                    }
                    .accessibilityIdentifier("product.addToCart")
                    AzmnPrimaryButton(
                        key: "buyNow",
                        loading: buying,
                        enabled: !adding && !buying,
                        color: AzmnColors.accent,
                        contentColor: AzmnColors.onAccent,
                        icon: AzmnIcons.flashOnRounded
                    ) {
                        buy(quiet: true)
                    }
                    .accessibilityIdentifier("product.buyNow")
                } else {
                    AzmnPrimaryButton(key: "unavailable", enabled: false, icon: AzmnIcons.addShoppingCartRounded) {}
                        .accessibilityIdentifier("product.unavailable")
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.sm)
            .background(AzmnColors.background)
        }
    }

    /// Buying needs an account: the same redirect the account tabs use, and the product page stays put. Buy now adds the
    /// variant quietly and then opens the cart, which is what Flutter's `addToCart(quiet: true)` then `go('/cart')` does.
    private func buy(quiet: Bool) {
        guard let variant else { return }
        guard model.session != nil else {
            router.openLogin()
            return
        }
        addError = nil
        Task {
            if quiet {
                buying = true
                let ok = await model.cart.add(variantId: variant.id, quantity: quantity)
                buying = false
                if ok {
                    router.openCart(signedIn: true)
                } else {
                    addError = model.cart.errorCode ?? "network"
                }
            } else {
                adding = true
                added = await model.cart.add(variantId: variant.id, quantity: quantity)
                adding = false
                if !added { addError = model.cart.errorCode ?? "network" }
            }
        }
    }

    /// The heart, in the same place Flutter puts it: one save per tap, the server's list is the answer, and a
    /// signed-out tap opens sign-in the way the cart button does.
    private var saveRow: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            AzmnSecondaryButton(key: wishlist.isSaved(product.id) ? "wishlistRemove" : "wishlistAdd") {
                guard model.session != nil else {
                    router.openLogin()
                    return
                }
                Task {
                    savingWishlist = true
                    let nowSaved = await wishlist.toggle(productId: product.id)
                    savingWishlist = false
                    if let nowSaved {
                        if nowSaved {
                            wishlistNotice = "wishlistAdded"
                        } else {
                            wishlistNotice = "wishlistRemoved"
                        }
                    } else if let code = wishlist.errorCode {
                        wishlistNotice = problemKey(code)
                    }
                }
            }
            .disabled(savingWishlist)
            if let wishlistNotice {
                AzmnNotice(key: wishlistNotice, tone: .info)
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
    }

    private var storeRow: some View {
        Button { router.push(.store(slug: product.storeSlug)) } label: {
            AzmnCard {
                HStack {
                    VStack(alignment: .leading) {
                        Text(product.storeName).font(AzmnCairo.headline).foregroundStyle(AzmnColors.textPrimary)
                        if product.storeVerified {
                            Text("verifiedSeller").font(AzmnCairo.caption).foregroundStyle(AzmnColors.success)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.left").foregroundStyle(AzmnColors.textSecondary)
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, AzmnSpacing.screen)
    }

    @ViewBuilder
    private func section(_ key: LocalizedStringKey, _ text: String?) -> some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading) {
                AzmnSectionHeader(key: key)
                Text(text).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
            }
            .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    @ViewBuilder
    private var specs: some View {
        // APP-06: the chosen variant's value wins over the product's for the same spec name. Listing both showed two
        // conflicting values (the product's colour and storage beside the variant's) once the buyer picked a variant.
        let variantSpecs = variant?.specs ?? []
        let variantNames = Set(variantSpecs.map(\.name))
        let all = variantSpecs + product.specs.filter { !variantNames.contains($0.name) }
        if !all.isEmpty {
            VStack(alignment: .leading) {
                AzmnSectionHeader(key: "specifications")
                ForEach(all, id: \.self) { AzmnKeyValue(name: $0.name, value: $0.value) }
            }
            .padding(.horizontal, AzmnSpacing.screen)
        }
    }
}

/// Flutter's price alerts (`engage_widgets.dart:17-67`): the "notify me if the price drops" chip always and the
/// "notify me when it is back" chip only while the chosen variant is out of stock, each chip saying it is on, and a
/// signed-out tap opening sign-in.
///
/// Flutter lays the chips out in a `Wrap`; with the "on" label they do not fit one line in Arabic, so they are stacked.
/// Flutter shows its answer in a snackbar and this draws the same sentence in the app's notice box, the way the wishlist
/// row on this page already answers.
private struct PriceAlerts: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let productId: UUID
    let inStock: Bool
    @State private var active: Set<String> = []
    @State private var notice: LocalizedStringKey?
    @State private var inFlight = false
    @State private var priceIntent = IdempotencyIntent()
    @State private var stockIntent = IdempotencyIntent()

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            chip("PRICE_DROP", priceIntent)
            if !inStock { chip("BACK_IN_STOCK", stockIntent) }
            if let notice { AzmnNotice(key: notice, tone: .info) }
        }
        .task(id: productId) { await load() }
    }

    private func chip(_ kind: String, _ intent: IdempotencyIntent) -> some View {
        let on = active.contains(kind)
        let name = kind == "PRICE_DROP" ? String(localized: "alertPriceDrop") : String(localized: "alertBackInStock")
        let label = on ? String(localized: "alertOn") + ": " + name : name
        return AzmnSecondaryButton(
            text: label,
            compact: true,
            icon: on ? AzmnIcons.notificationsActiveRounded : AzmnIcons.notificationsNoneRounded
        ) {
            toggle(kind, intent, on: on)
        }
    }

    /// Signed out there is no list: the chip still draws, and a tap opens sign-in the way the cart button does.
    private func load() async {
        guard model.session != nil else {
            active = []
            return
        }
        active = (try? await model.gateway.priceAlerts(productId: productId)) ?? []
    }

    private func toggle(_ kind: String, _ intent: IdempotencyIntent, on: Bool) {
        guard model.session != nil else {
            router.openLogin()
            return
        }
        guard !inFlight else { return }
        Task {
            inFlight = true
            do {
                let kinds = on
                    ? try await model.gateway.cancelPriceAlert(productId: productId, kind: kind, idempotencyKey: intent.key)
                    : try await model.gateway.setPriceAlert(productId: productId, kind: kind, idempotencyKey: intent.key)
                intent.onSuccess()
                active = kinds
                notice = on ? "alertCancelledDone" : "alertSetDone"
            } catch let failure as AuthFailure {
                let code = AppModel.problemCode(failure)
                intent.onFailure(code: code)
                notice = problemKey(code)
            } catch {
                intent.onFailure(code: nil)
                notice = "network"
            }
            inFlight = false
        }
    }
}

private struct ProductReviews: View {
    @ObservedObject var model: AppModel
    let slug: String
    @State private var reviews: [ReviewData]?

    var body: some View {
        VStack(alignment: .leading) {
            AzmnSectionHeader(key: "reviews")
            if let reviews {
                if reviews.isEmpty {
                    Text("noReviews").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                } else {
                    ForEach(reviews) { review in
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack(spacing: 0) {
                                ForEach(1...5, id: \.self) { star in
                                    AzmnIcons.glyph(star <= review.rating ? AzmnIcons.starRounded : AzmnIcons.starBorderRounded, size: AzmnSizes.iconSm)
                                        .foregroundStyle(AzmnColors.warning)
                                }
                                Text(review.author)
                                    .font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                    .padding(.leading, AzmnSpacing.xs)
                            }
                            if let title = review.title, !title.isEmpty {
                                Text(title).font(AzmnType.bodyStrong.font).foregroundStyle(AzmnColors.textPrimary)
                            }
                            if let body = review.body, !body.isEmpty {
                                Text(body).font(AzmnType.body.font).foregroundStyle(AzmnColors.textPrimary)
                            }
                            if let response = review.sellerResponse, !response.isEmpty {
                                Text("\u{21B3} " + response)
                                    .font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                        .padding(.vertical, AzmnSpacing.xs)
                    }
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .task(id: slug) { reviews = try? await model.gateway.reviews(slug: slug, limit: 5) }
    }
}

private struct ProductQuestionsPreview: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let product: ProductData
    @State private var total: Int?

    var body: some View {
        VStack(alignment: .leading) {
            AzmnSectionHeader(key: "qaTitle")
            if let total {
                if total == 0 {
                    Text("qaEmpty").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                } else {
                    Button { router.push(.questions(productId: product.id, title: product.titleAr)) } label: {
                        Text(azmnFormat("qaSeeAll", String(total))).font(AzmnCairo.body)
                    }
                    .foregroundStyle(AzmnColors.primary)
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .task(id: product.id) { total = (try? await model.gateway.questions(productId: product.id, page: 1))?.total }
    }
}

/// The read-only list of questions and answers. Asking and answering arrive with the Q&A package.
struct QuestionsView: View {
    @ObservedObject var model: AppModel
    let productId: UUID

    var body: some View {
        VStack(alignment: .leading) {
            Text("qaTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                .padding(.horizontal, AzmnSpacing.screen)
            LoadView(key: productId, load: { [gateway = model.gateway, productId] in try await gateway.questions(productId: productId, page: 1) }) { page in
                if page.questions.isEmpty {
                    AzmnMessageState(titleKey: "qaEmpty")
                } else {
                    ScrollView {
                        LazyVStack(spacing: AzmnSpacing.sm) {
                            ForEach(page.questions) { question in
                                AzmnCard {
                                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                        Text(question.text).font(AzmnCairo.subheadline(.semibold))
                                        ForEach(question.answers) { answer in
                                            Text(answer.text).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(AzmnSpacing.screen)
                    }
                }
            }
        }
        .background(AzmnColors.background)
    }
}

/// A store page: its name and the store's own product list underneath.
struct StoreView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let slug: String
    @State private var name = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                SafetyMenu(model: model, target: .store(slug: slug))
            }
            .padding(.horizontal, AzmnSpacing.screen)
            ProductListView(model: model, router: router, titleKey: nil, titleText: name, base: ProductQuery(storeSlug: slug))
        }
        .task(id: slug) { name = (try? await model.gateway.store(slug: slug))?.name ?? "" }
    }
}

/// Flutter's installment line (`engage_widgets.dart:71-102`): an info notice whose title is the plan and the monthly
/// figure, with the provider's name and the trial-price note under it. Nothing is drawn until the quote arrives, and a
/// failure leaves the line out rather than showing an error.
struct InstallmentLineView: View {
    @ObservedObject var model: AppModel
    let amountPiastres: Int
    @State private var data: InstallmentLineData?

    var body: some View {
        Group {
            if let data {
                AzmnNoticeBox(tone: .info, content: Text(data.message), title: Text(data.title))
            }
        }
        .task(id: amountPiastres) {
            data = try? await model.gateway.installmentLine(amountPiastres: amountPiastres)
        }
    }
}
