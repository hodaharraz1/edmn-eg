import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The product page: photos, title, the chosen variant's price, the variants, the facts the seller gave, the specs, the
/// reviews and the questions. Buying belongs to the cart package; nothing here draws a dead button for it.
struct ProductView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let slug: String

    var body: some View {
        LoadView(key: slug, load: { [gateway = model.gateway, slug] in try await gateway.product(slug: slug) }) { product in
            ProductBody(model: model, router: router, wishlist: model.wishlist, product: product)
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
    @State private var variantIndex = 0
    @State private var added = false
    @State private var adding = false
    @State private var buying = false
    @State private var viewedIntent = IdempotencyIntent()
    @State private var wishlistNotice: LocalizedStringKey?
    @State private var savingWishlist = false

    private var variant: VariantData? {
        product.variants.indices.contains(variantIndex) ? product.variants[variantIndex] : nil
    }

    var body: some View {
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
                section("warranty", product.warrantyInfo)
                specs
                ProductReviews(model: model, slug: product.slug)
                ProductQuestionsPreview(model: model, router: router, product: product)
            }
            .padding(.bottom, AzmnSpacing.xxl)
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
        .onAppear {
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

    private var header: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            Text(product.titleAr).font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
            if let brand = product.brandName {
                Text("brandLabel \(brand)").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
            }
            HStack {
                AzmnStatusChip(key: product.isNew ? "conditionNew" : "conditionUsed", tone: .info)
                if let variant {
                    AzmnStatusChip(key: variant.available ? "inStock" : "outOfStock", tone: variant.available ? .success : .danger)
                }
            }
            if let variant {
                AzmnPrice(piastres: variant.dealPricePiastres ?? variant.pricePiastres)
                if variant.dealPricePiastres != nil {
                    struck(variant.pricePiastres)
                } else if let compare = variant.compareAtPricePiastres, compare > variant.pricePiastres {
                    struck(compare)
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
    }

    private func struck(_ piastres: Int) -> some View {
        Text(AzmnMoney.egp(piastres)).font(AzmnCairo.footnote).strikethrough().foregroundStyle(AzmnColors.textSecondary)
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
                } else {
                    AzmnPrimaryButton(key: "unavailable", enabled: false, icon: AzmnIcons.addShoppingCartRounded) {}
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
        Task {
            if quiet {
                buying = true
                let ok = await model.cart.add(variantId: variant.id)
                buying = false
                if ok { router.select(.cart, signedIn: true) }
            } else {
                adding = true
                added = await model.cart.add(variantId: variant.id)
                adding = false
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
        let all = (variant?.specs ?? []) + product.specs
        if !all.isEmpty {
            VStack(alignment: .leading) {
                AzmnSectionHeader(key: "specifications")
                ForEach(all, id: \.self) { AzmnKeyValue(name: $0.name, value: $0.value) }
            }
            .padding(.horizontal, AzmnSpacing.screen)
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
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text("\(review.author)  \(review.rating)/5").font(AzmnCairo.subheadline(.semibold))
                                if let title = review.title, !title.isEmpty { Text(title).font(AzmnCairo.body) }
                                if let body = review.body, !body.isEmpty { Text(body).font(AzmnCairo.body) }
                            }
                        }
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
                        Text("qaSeeAll \(String(total))").font(AzmnCairo.body)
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
