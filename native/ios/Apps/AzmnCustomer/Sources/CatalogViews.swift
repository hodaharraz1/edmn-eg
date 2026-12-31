import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The product tile used by every list and rail: photo, title, price, store and stock.
/// Flutter's `ProductCardTile` (`catalog_home_screen.dart:620-663`): the card chrome, the `USED` chip, the heart and the
/// foot that is either the out-of-stock box or the add button. The heart appears only when `saved` is not nil and the add button
/// only when `addLabel` is not nil, which is Flutter's own rule: a caller with no wishlist or cart leaves them off.
struct ProductTile: View {
    let card: ProductCardData
    var width: CGFloat? = 160
    var height: CGFloat? = nil
    var saved: Bool? = nil
    var saveLabel: LocalizedStringKey = "wishlistAdd"
    var onToggleSaved: (() -> Void)? = nil
    var addLabel: LocalizedStringKey? = nil
    var adding = false
    var onAdd: (() -> Void)? = nil
    let onTap: () -> Void

    var body: some View {
        AzmnProductCard(
            title: card.titleAr,
            imageUrl: card.imageUrl,
            pricePiastres: card.minPricePiastres,
            onTap: onTap,
            compareAtPiastres: card.compareAtPricePiastres,
            badge: card.condition == "USED" ? String(localized: "conditionUsed") : nil,
            unavailableLabel: card.inStock ? nil : "unavailable",
            addLabel: addLabel,
            adding: adding,
            saved: saved,
            saveLabel: saveLabel,
            onToggleSaved: onToggleSaved,
            onAdd: onAdd,
            width: width,
            height: height
        )
    }
}

/// A horizontal rail of tiles with its header. Nothing is drawn for an empty list.
struct ProductRail: View {
    let titleKey: LocalizedStringKey
    /// HELP-02: the section's «؟», when it has one.
    var helpKey: String? = nil
    /// Flutter passes the section's icon at the call site (`catalog_home_screen.dart:73`, `recently_viewed.dart:135`).
    var icon: UInt32?
    let items: [ProductCardData]
    let onOpen: (ProductCardData) -> Void
    var onSeeAll: (() -> Void)?
    /// The saved set, already resolved by the caller: a nil `onSave` means the rail draws no heart, as Flutter's
    /// nullable `saved` does.
    var savedIds: Set<String>? = nil
    var onSave: ((ProductCardData) -> Void)? = nil
    var addLabel: LocalizedStringKey? = nil
    var addingId: UUID? = nil
    var onAdd: ((ProductCardData) -> Void)? = nil

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading) {
                AzmnSectionHeader(key: titleKey, icon: icon, actionKey: onSeeAll == nil ? nil : "seeAll", action: onSeeAll, helpKey: helpKey)
                    .padding(.horizontal, AzmnSpacing.screen)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: AzmnSpacing.sm) {
                        ForEach(items) { card in
                            ProductTile(
                                card: card,
                                width: 160,
                                saved: savedIds.map { $0.contains(card.id.apiString) },
                                saveLabel: savedIds?.contains(card.id.apiString) == true ? "wishlistRemove" : "wishlistAdd",
                                onToggleSaved: { onSave?(card) },
                                addLabel: addLabel,
                                adding: addingId == card.id,
                                onAdd: { onAdd?(card) },
                                onTap: { onOpen(card) }
                            )
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                }
            }
        }
    }
}

/// Flutter's `EdmnSearchBar` (`packages/edmn_design/lib/src/components/controls.dart:211-289`): one pill with the
/// search icon inside it, the hint as the placeholder and a clear button once there is text. `subtle` fill, `field`
/// radius 24, content padding 16/12, and the primary focus border at 1.5. The version this replaces was a bordered
/// field with a separate "search" button next to it, which Flutter never draws.
struct SearchBar: View {
    let initial: String
    let hintKey: LocalizedStringKey
    let onSubmit: (String) -> Void
    let onChange: ((String) -> Void)?
    @State private var text: String
    @FocusState private var focused: Bool

    /// [onChange] is for a screen that filters as the user types, which is what the orders tab does
    /// (`orders_screens.dart:47`); the search screens keep [onSubmit] alone.
    init(
        initial: String,
        hintKey: LocalizedStringKey = "searchProductsHint",
        onChange: ((String) -> Void)? = nil,
        onSubmit: @escaping (String) -> Void
    ) {
        self.initial = initial
        self.hintKey = hintKey
        self.onChange = onChange
        self.onSubmit = onSubmit
        _text = State(initialValue: initial)
    }

    var body: some View {
        HStack(spacing: AzmnSpacing.sm) {
            AzmnIcons.glyph(AzmnIcons.searchRounded, size: AzmnSizes.icon)
                .foregroundStyle(AzmnColors.textPrimary)
            TextField(hintKey, text: $text)
                .font(AzmnCairo.body)
                .onChange(of: text) { _, new in onChange?(new) }
                .foregroundStyle(AzmnColors.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .onSubmit { submit() }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    AzmnIcons.glyph(AzmnIcons.closeRounded, size: AzmnSizes.iconSm)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, AzmnSpacing.md)
        .padding(.vertical, AzmnSpacing.sm)
        .background(AzmnColors.subtle)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.field))
        .overlay(
            RoundedRectangle(cornerRadius: AzmnRadii.field)
                .stroke(focused ? AzmnColors.primary : AzmnColors.border, lineWidth: focused ? 1.5 : 1)
        )
        .padding(.horizontal, AzmnSpacing.screen)
    }

    private func submit() {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { onSubmit(q) }
    }
}

/// Home: search, categories, then the featured and latest rails and recently viewed, all in the server's order.
struct HomeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    /// The card whose add is in flight: Flutter spins the button on that card only.
    @State private var addingId: UUID?
    /// SAFE-DEALS: which type the creation sheet opens on, and the link the server returned for it.
    @State private var safeDealType: String?
    @State private var safeDealLink: String?

    private func add(_ card: ProductCardData) {
        addOrOpenProduct(model: model, router: router, card: card, addingId: $addingId)
    }

    var body: some View {
        VStack(spacing: 0) {
            // The header is pinned: it stays put while the content scrolls, as in the Flutter home.
            HomeHeader(model: model, router: router)
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    CategoryChips(model: model, router: router)
                    // Flutter puts the classifieds strip between the chips and the hero (`:59-60`).
                    ClassifiedsStrip { router.push(.feature(feature: "classifieds", screen: "root", args: [:])) }
                    // Flutter draws the hero from the featured list right after the chips (`:60-70`).
                    FeaturedHero(model: model, router: router)
                    HomeDealBanner { router.push(.feature(feature: "deals", screen: "root", args: [:])) }
                    // SAFE-DEALS: the two new protected-deal types, one tap each.
                    SafeDealsCards { safeDealType = $0 }
                    // Flutter puts the coupon row right after the deal banner and hides it when the list is empty (`:64`).
                    CouponsRail(model: model)
                    // Then «عروض اليوم» (`:65`), also hidden when there is nothing to show.
                    FlashDealsRail(model: model, router: router)
                    // The icons are Flutter's own, at the call site (`catalog_home_screen.dart:73` and `:100`).
                    HomeRail(
                        model: model,
                        router: router,
                        titleKey: "featuredProducts",
                        helpKey: "featuredProducts",
                        sort: "recommended",
                        size: 10,
                        icon: AzmnIcons.diamondOutlined,
                        // Flutter's header action is `see all` to `/search` with no sort (`:70-76`).
                        onSeeAll: { router.push(.search("", sort: nil)) },
                        wishlist: model.wishlist,
                        addingId: addingId,
                        onAdd: { add($0) }
                    )
                    // Flutter puts recently viewed between the featured rail and the latest header (`:88-89`).
                    RecentlyViewedRail(model: model, router: router, wishlist: model.wishlist)
                    // Flutter draws the latest products as a grid, not a rail (`catalog_home_screen.dart:104-109`).
                    HomeGrid(
                        model: model,
                        router: router,
                        wishlist: model.wishlist,
                        titleKey: "latestProducts",
                        helpKey: "latestProducts",
                        sort: "newest",
                        size: 12,
                        icon: AzmnIcons.newReleasesOutlined,
                        // Flutter's header action is `see all` to `/search?sort=newest` (`:97-103`).
                        onSeeAll: { router.push(.search("", sort: "newest")) },
                        addingId: addingId,
                        onAdd: { add($0) }
                    )
                }
                .padding(.vertical, AzmnSpacing.md)
            }
        }
        .background(AzmnColors.warmBackground)
        // SAFE-DEALS: the provider's three-step creation sheet, then the link the server returned.
        .sheet(isPresented: Binding(get: { safeDealType != nil }, set: { if !$0 { safeDealType = nil } })) {
            NewServiceDealView(model: model, initialType: safeDealType ?? "SERVICE") { link in
                safeDealType = nil
                safeDealLink = link
            }
        }
        .alert("safeDealsLinkTitle", isPresented: Binding(get: { safeDealLink != nil }, set: { if !$0 { safeDealLink = nil } })) {
            Button("safeDealsCopyLink") {
                UIPasteboard.general.string = safeDealLink
                safeDealLink = nil
            }
            Button("done", role: .cancel) { safeDealLink = nil }
        } message: {
            Text("safeDealsCopyHint")
        }
    }
}

/// Flutter's `_ClassifiedsStrip` (`catalog_home_screen.dart:868-905`): one card under the category chips that opens the
/// classifieds, a 56 photo on `small` corners, the title and tagline beside it, and the arrow on the far side.
private struct ClassifiedsStrip: View {
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: AzmnSpacing.xxs) {
            card
            // HELP-02: «؟» beside the strip, outside the button so a tap on it explains instead of navigating.
            AzmnHelpButton(key: "classifieds")
        }
        .padding(.horizontal, AzmnSpacing.screen)
    }

    private var card: some View {
        Button(action: onOpen) {
            HStack(spacing: AzmnSpacing.sm) {
                CategoryPhoto(slug: "vehicles")
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text("classifieds")
                        .font(AzmnType.bodyStrong.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                    Text("classifiedsTagline")
                        .font(AzmnType.caption.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                AzmnIcons.glyph(AzmnIcons.chevronLeft, size: 24)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
            .padding(AzmnSpacing.sm)
            .background(RoundedRectangle(cornerRadius: AzmnRadii.card).fill(AzmnColors.surface))
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).strokeBorder(AzmnColors.border, lineWidth: 1))
            .azmnCardShadow()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.classifieds")
        .padding(.top, AzmnSpacing.sm)
    }
}

/// CATEGORIES-TOP-01: the categories left the bottom bar and open the home page as a row of round photos under a
/// header, with «كل الأقسام» beside the header and as the last circle of the row.
private struct CategoryChips: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            HStack {
                Text("homeCategoriesTitle").font(AzmnCairo.headline(.bold)).foregroundStyle(AzmnColors.textPrimary)
                AzmnHelpButton(key: "homeCategoriesTitle")
                Spacer()
                Button { router.push(.categories) } label: {
                    Text("allCategories").font(AzmnCairo.footnote(.bold)).foregroundStyle(AzmnColors.primary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.allCategories")
            }
            .padding(.horizontal, AzmnSpacing.screen)
            LoadView(key: 0, cacheKey: "catalog:categories", load: { [gateway = model.gateway] in try await gateway.categories() }) { categories in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: AzmnSpacing.sm) {
                        ForEach(categories) { category in
                            Button {
                                router.push(.category(id: category.id, slug: category.slug, name: category.displayName))
                            } label: {
                                circle(name: Text(verbatim: category.displayName)) {
                                    CategoryPhoto(slug: category.slug)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("home.category")
                        }
                        Button { router.push(.categories) } label: {
                            circle(name: Text("allCategories")) {
                                ZStack {
                                    AzmnColors.primaryLight
                                    AzmnIcons.glyph(AzmnIcons.gridViewRounded, size: AzmnSizes.icon).foregroundStyle(AzmnColors.primary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.xxs)
                }
            }
            .frame(height: 104)
        }
    }

    private func circle<Photo: View>(name: Text, @ViewBuilder photo: () -> Photo) -> some View {
        VStack(spacing: AzmnSpacing.xxs) {
            photo()
                .frame(width: 68, height: 68)
                .clipShape(Circle())
                .overlay(Circle().stroke(AzmnColors.surface, lineWidth: 3))
                .azmnCardShadow()
            name
                .font(AzmnCairo.caption(.semibold))
                .foregroundStyle(AzmnColors.textPrimary)
                .lineLimit(1)
        }
        .frame(width: 72)
    }
}

private struct HomeRail: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let titleKey: LocalizedStringKey
    /// HELP-02: the section's «؟», keyed by its title.
    var helpKey: String? = nil
    let sort: String
    let size: Int
    let icon: UInt32?
    var onSeeAll: (() -> Void)? = nil
    /// Observed here, not in the rail: the store publishes the saved set, `AppModel` does not republish it.
    @ObservedObject var wishlist: WishlistStore
    var addingId: UUID? = nil
    var onAdd: ((ProductCardData) -> Void)? = nil

    var body: some View {
        LoadView(key: sort, load: { [gateway = model.gateway, sort, size] in
            try await gateway.searchProducts(ProductQuery(sort: sort), page: 1, pageSize: size).items
        }) { items in
            ProductRail(
                titleKey: titleKey,
                helpKey: helpKey,
                icon: icon,
                items: items,
                onOpen: { router.push(.product(slug: $0.slug)) },
                onSeeAll: onSeeAll,
                savedIds: wishlist.ids,
                onSave: { card in
                    toggleSave(wishlist: wishlist, signedIn: model.session != nil, router: router, productId: card.id)
                },
                addLabel: "add",
                addingId: addingId,
                onAdd: onAdd
            )
        }
        .frame(minHeight: 0)
    }
}

/// «كوبونات ليك» (`catalog_home_screen.dart:697-747`): an 84-high row of 220-wide coupon tiles, hidden entirely when the
/// list is empty. The tile is `surface` with a 1pt `primary` border at 40%, `card` corners and `sm` padding; the code is
/// `bodyStrong` at w800 in `primaryDark` with 1pt of letter spacing and an LTR direction, the headline under it is
/// `secondary` in `textSecondary`.
private struct CouponsRail: View {
    @ObservedObject var model: AppModel

    var body: some View {
        LoadView(key: "coupons", cacheKey: "catalog:coupons", load: { [gateway = model.gateway] in try await gateway.publicCoupons() }) { coupons in
            if !coupons.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    AzmnSectionHeader(key: "availableCoupons", icon: AzmnIcons.localOfferOutlined, helpKey: "availableCoupons")
                        .padding(.horizontal, AzmnSpacing.screen)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AzmnSpacing.sm) {
                            ForEach(coupons, id: \.code) { coupon in CouponTile(coupon: coupon) }
                        }
                        .padding(.horizontal, AzmnSpacing.screen)
                    }
                    .frame(height: 84)
                }
            }
        }
    }
}

private struct CouponTile: View {
    let coupon: PublicCouponData

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            Text(coupon.code)
                .font(AzmnCairo.font(size: 14, weight: .heavy))
                .tracking(1)
                .foregroundStyle(AzmnColors.primaryDark)
                .environment(\.layoutDirection, .leftToRight)
            Text(headline)
                .font(AzmnType.secondary.font)
                .foregroundStyle(AzmnColors.textSecondary)
        }
        .padding(AzmnSpacing.sm)
        .frame(width: 220, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
        .overlay(
            RoundedRectangle(cornerRadius: AzmnRadii.card)
                .stroke(AzmnColors.primary.opacity(0.4), lineWidth: 1)
        )
    }

    /// Flutter builds this line as `discount` plus a percent or a money amount (`:708-712`). The percent is a double in
    /// Flutter, so 1500 bps renders as `15.0%` there and is kept as it is here.
    private var headline: String {
        switch coupon.type {
        case "PERCENT":
            return String(localized: "discount") + " " + String(Double(coupon.percentBps ?? 0) / 100) + "%"
        case "FIXED":
            return String(localized: "discount") + " " + AzmnMoney.egp(coupon.fixedPiastres ?? 0)
        default:
            return String(localized: "freeShipping")
        }
    }
}

/// The hero pager, fed by the same featured query the rail uses. Flutter reads one cached provider for both; SwiftUI's
/// `LoadView` does not cache across instances, so this is its own request for the first eight products.
private struct FeaturedHero: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        LoadView(key: "hero", cacheKey: "catalog:hero", load: { [gateway = model.gateway] in
            try await gateway.searchProducts(ProductQuery(sort: "recommended"), page: 1, pageSize: 8).items
        }) { items in
            if !items.isEmpty {
                HeroCarousel(
                    items: items,
                    wishlist: model.wishlist,
                    signedIn: model.session != nil,
                    router: router
                ) { router.push(.product(slug: $0)) }
            }
        }
    }
}

/// Flutter's `_HeroCarousel` (`catalog_home_screen.dart:427-465`): a 380-high pager at `viewportFraction: 0.82`, the
/// first eight products, each page padded `screen` on the leading side and `xs` on the other three, then the dots.
private struct HeroCarousel: View {
    let items: [ProductCardData]
    /// Observed directly: the store publishes the saved set, `AppModel` does not republish it.
    @ObservedObject var wishlist: WishlistStore
    let signedIn: Bool
    @ObservedObject var router: AzmnRouter
    let onOpen: (String) -> Void

    @State private var page: String?

    private var shown: [ProductCardData] { Array(items.prefix(8)) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: AzmnSpacing.sm) {
                    ForEach(shown) { product in
                        HeroCard(
                            product: product,
                            saved: wishlist.isSaved(product.id),
                            onSave: {
                                toggleSave(
                                    wishlist: wishlist,
                                    signedIn: signedIn,
                                    router: router,
                                    productId: product.id
                                )
                            }
                        ) { onOpen($0) }
                            .padding(.vertical, AzmnSpacing.xs)
                            // CHROME-01: the page is 82% of the visible width and the screen margin is a content margin,
                            // so the first card starts at the margin in both directions. The old leading padding inside
                            // the frame plus the first-slug scroll position pushed the first card past the right edge in
                            // Arabic (UI test screenshot, build 100097).
                            .containerRelativeFrame(.horizontal) { length, _ in length * 0.82 }
                            .id(product.slug)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, AzmnSpacing.screen, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $page)
            // 380 filled the whole phone below the categories; 300 leaves the next section in sight.
            .frame(height: 300)
            Spacer().frame(height: AzmnSpacing.xs)
            HeroDots(count: shown.count, index: shown.firstIndex(where: { $0.slug == page }) ?? 0)
        }
        .onAppear { if page == nil { page = shown.first?.slug } }
    }
}

/// Flutter's `_HeroCard` (`:489-560`): the photo under a scrim from 45% down, the discount badge top-leading in
/// `promoRed`, and the title over the price at the bottom, all on `onPrimary` because they sit on the scrim.
private struct HeroCard: View {
    let product: ProductCardData
    let saved: Bool
    let onSave: () -> Void
    let onOpen: (String) -> Void

    private var percent: Int? {
        guard let price = product.minPricePiastres,
              let compareAt = product.compareAtPricePiastres,
              compareAt > price
        else { return nil }
        return Int(((Double(compareAt - price) / Double(compareAt)) * 100).rounded())
    }

    var body: some View {
        Button { onOpen(product.slug) } label: {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: product.imageUrl)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: AzmnColors.imageScrimTop, location: 0.45),
                        .init(color: AzmnColors.imageScrimBottom, location: 1.0),
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                if let percent {
                    // `discountPercentLabel` declares `percent` as an `int` (`app_ar.arb:1672-1678`), so the generated format is
                    // `%1$lld` (`scripts/native/generate-native-l10n.ts:157`). A Swift `String` in that slot is read as an
                    // integer and printed as the pointer, which is the number the owner saw on the phone.
                    Text(String(format: String(localized: "discountPercentLabel"), percent))
                        .font(AzmnCairo.font(size: 14, weight: .heavy))
                        .foregroundStyle(AzmnColors.onPrimary)
                        .padding(.horizontal, AzmnSpacing.sm)
                        .padding(.vertical, AzmnSpacing.xxs)
                        .background(RoundedRectangle(cornerRadius: AzmnRadii.small).fill(AzmnColors.promoRed))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(AzmnSpacing.sm)
                }
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(product.titleAr)
                        .font(AzmnCairo.font(size: 16, weight: .heavy))
                        .foregroundStyle(AzmnColors.onPrimary)
                        .lineLimit(2)
                    HStack(spacing: AzmnSpacing.xs) {
                        Text(AzmnMoney.egp(product.minPricePiastres))
                            .font(AzmnCairo.font(size: 18, weight: .heavy))
                            .foregroundStyle(AzmnColors.onPrimary)
                        if percent != nil {
                            Text(AzmnMoney.egp(product.compareAtPricePiastres))
                                .font(AzmnType.secondary.font)
                                .foregroundStyle(AzmnColors.onPrimary.opacity(0.75))
                                .strikethrough()
                        }
                    }
                }
                .padding(AzmnSpacing.md)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AzmnColors.subtle)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
        }
        .buttonStyle(.plain)
        // Flutter puts the heart top-trailing at `sm` (`:534-543`), over the scrim and clear of the badge. It sits above
        // the card's own button so the tap saves instead of opening the product.
        .overlay(alignment: .topTrailing) {
            AzmnSaveButton(
                saved: saved,
                label: saved ? "wishlistRemove" : "wishlistAdd",
                action: onSave
            )
            .padding(AzmnSpacing.sm)
        }
    }
}

/// Flutter's `ProductCardTile.onAdd` (`catalog_home_screen.dart:652-660`): a product with one variant is added straight to
/// the cart, anything else opens the product page so the buyer picks; signed out it opens sign-in instead of writing.
@MainActor
func addOrOpenProduct(model: AppModel, router: AzmnRouter, card: ProductCardData, addingId: Binding<UUID?>) {
    guard card.inStock, let variant = card.defaultVariantId, card.variantCount <= 1 else {
        router.push(.product(slug: card.slug))
        return
    }
    guard model.session != nil else {
        router.openLogin()
        return
    }
    addingId.wrappedValue = card.id
    Task {
        let ok = await model.cart.add(variantId: variant)
        addingId.wrappedValue = nil
        // CHROME-01: a refused quick add said nothing. The product page shows the stock and the variants, and its own
        // add explains a refusal, so the buyer is taken there instead of left wondering.
        if !ok { router.push(.product(slug: card.slug)) }
    }
}

/// Flutter's `toggleWishlist` (`wishlist_screens.dart:48-61`): signed out the heart is a way into sign-in, not a write;
/// signed in the store toggles and takes the server's answer. Flutter also shows a message on success; the native hero
/// has no snackbar to show it in yet, so the heart itself is the answer.
@MainActor
private func toggleSave(wishlist: WishlistStore, signedIn: Bool, router: AzmnRouter, productId: UUID) {
    guard signedIn else {
        router.openLogin()
        return
    }
    Task { await wishlist.toggle(productId: productId) }
}

/// Flutter's `_Dots` (`:467-487`): 6 high, the current one 18 wide, `sunburstText` against `disabled`, `fast` motion.
private struct HeroDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3)
                    .fill(i == index ? AzmnColors.sunburstText : AzmnColors.disabled)
                    .frame(width: i == index ? 18 : 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: AzmnMotion.fast), value: index)
    }
}

/// «عروض اليوم» (`catalog_home_screen.dart:749-771`): a 240-high row of 160-wide deal cards, hidden entirely when the
/// list is empty. Each card is Flutter's `_FlashDealCard` (`:772-835`): `card` corners, `EdmnShadows.card`, a 1.35
/// cover image, the title in `bodyStrong` at w700, the deal price in `price`/`error` over the struck original, a 5-high
/// `accent` bar on `warmBackground`, then the sold count and the countdown.
private struct FlashDealsRail: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        LoadView(key: "flashDeals", cacheKey: "catalog:flashDeals", load: { [gateway = model.gateway] in try await gateway.flashDeals() }) { deals in
            if !deals.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    AzmnSectionHeader(key: "todaysDeals", icon: AzmnIcons.boltOutlined, helpKey: "todaysDeals")
                        .padding(.horizontal, AzmnSpacing.screen)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AzmnSpacing.sm) {
                            ForEach(deals, id: \.dealId) { deal in
                                FlashDealTile(deal: deal) { router.push(.product(slug: $0)) }
                            }
                        }
                        .padding(.horizontal, AzmnSpacing.screen)
                    }
                    .frame(height: 240)
                }
            }
        }
    }
}

private struct FlashDealTile: View {
    let deal: FlashDealCardData
    let onOpen: (String) -> Void

    var body: some View {
        Button { onOpen(deal.productSlug) } label: {
            VStack(alignment: .leading, spacing: 0) {
                RemoteImage(url: deal.imageUrl)
                    .aspectRatio(1.35, contentMode: .fit)
                VStack(alignment: .leading, spacing: 0) {
                    Text(deal.titleAr)
                        .font(AzmnCairo.font(size: 14, weight: .bold))
                        .foregroundStyle(AzmnColors.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: AzmnSpacing.xxs) {
                        Text(AzmnMoney.egp(deal.dealPricePiastres))
                            .font(AzmnType.price.font)
                            .foregroundStyle(AzmnColors.error)
                        if deal.originalPricePiastres > deal.dealPricePiastres {
                            Text(AzmnMoney.egp(deal.originalPricePiastres))
                                .font(AzmnType.secondary.font)
                                .foregroundStyle(AzmnColors.textSecondary)
                                .strikethrough()
                                .lineLimit(1)
                        }
                    }
                    Spacer().frame(height: AzmnSpacing.xxs)
                    progress
                    Spacer().frame(height: AzmnSpacing.xxs)
                    HStack(spacing: AzmnSpacing.xxs) {
                        Text(String(
                            format: String(localized: "flashSoldOf"),
                            String(deal.quantitySold),
                            String(deal.quantityTotal)
                        ))
                        .font(AzmnType.caption.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                        Spacer()
                        FlashDealCountdown(endsAt: deal.endsAt)
                    }
                }
                .padding(AzmnSpacing.xs)
            }
            .frame(width: 160)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(AzmnColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
            // Flutter's `EdmnShadows.card` (`tokens.dart:117-121`), the same helper the rest of the app uses.
            .azmnCardShadow()
        }
        .buttonStyle(.plain)
    }

    /// `LinearProgressIndicator(value: sold/total, minHeight: 5)` on `warmBackground` in `accent` (`:805-808`).
    private var progress: some View {
        let ratio = deal.quantityTotal > 0
            ? min(max(Double(deal.quantitySold) / Double(deal.quantityTotal), 0), 1)
            : 0
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: AzmnRadii.small).fill(AzmnColors.warmBackground)
                RoundedRectangle(cornerRadius: AzmnRadii.small).fill(AzmnColors.accent)
                    .frame(width: geo.size.width * ratio)
            }
        }
        .frame(height: 5)
    }
}

/// Flutter's `_Countdown` (`:836-864`): ticks every 30 seconds, shows days past 24 hours, hours past one, otherwise
/// minutes plus one, and draws nothing once the deal has ended.
private struct FlashDealCountdown: View {
    /// The generated `FlashDealCard.endsAt` is already a `Date`, so nothing is parsed here.
    let endsAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let text = label(at: context.date) {
                Text(text)
                    .font(AzmnType.caption.font)
                    .foregroundStyle(AzmnColors.error)
            }
        }
    }

    private func label(at now: Date) -> String? {
        let left = endsAt.timeIntervalSince(now)
        guard left > 0 else { return nil }
        let hours = Int(left) / 3600
        let text: String
        if hours >= 24 {
            text = "\(Int(left) / 86400) " + String(localized: "daysShort")
        } else if hours >= 1 {
            text = "\(hours) " + String(localized: "hoursShort")
        } else {
            text = "\((Int(left) / 60) + 1) " + String(localized: "minutesShort")
        }
        return String(format: String(localized: "flashEndsIn"), text)
    }
}

private struct RecentlyViewedRail: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    /// Observed so a save repaints the hearts on this rail too, the same way the home rails do it.
    @ObservedObject var wishlist: WishlistStore

    var body: some View {
        if model.session != nil {
            LoadView(key: model.session?.accessToken ?? "", load: { [gateway = model.gateway] in try await gateway.recentlyViewed() }) { items in
                ProductRail(
                    titleKey: "recentlyViewedTitle",
                    icon: AzmnIcons.historyRounded,
                    items: items,
                    onOpen: { router.push(.product(slug: $0.slug)) },
                    onSeeAll: { router.push(.recentlyViewed) },
                    savedIds: wishlist.ids,
                    onSave: { card in
                        toggleSave(wishlist: wishlist, signedIn: model.session != nil, router: router, productId: card.id)
                    },
                    addLabel: "add"
                )
            }
            .frame(minHeight: 0)
        }
    }
}

/// Flutter's `ProductGrid` under its section header (`catalog_home_screen.dart:665-698` and `:97-110`): two columns, three
/// on a wide layout, `sm` gaps both ways, `screen` side padding with `xs` above and below, and a 300-high cell. An empty
/// list draws Flutter's empty state instead of nothing.
private struct HomeGrid: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    @ObservedObject var wishlist: WishlistStore
    let titleKey: LocalizedStringKey
    /// HELP-02: the section's «؟», keyed by its title.
    var helpKey: String? = nil
    let sort: String
    let size: Int
    let icon: UInt32?
    var onSeeAll: (() -> Void)? = nil
    var addingId: UUID? = nil
    var onAdd: ((ProductCardData) -> Void)? = nil

    /// Flutter switches to three columns at 600pt of width; a regular size class is the same line on iOS.
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: AzmnSpacing.sm), count: sizeClass == .regular ? 3 : 2)
    }

    var body: some View {
        LoadView(key: sort, load: { [gateway = model.gateway, sort, size] in
            try await gateway.searchProducts(ProductQuery(sort: sort), page: 1, pageSize: size).items
        }) { items in
            VStack(alignment: .leading, spacing: 0) {
                AzmnSectionHeader(key: titleKey, icon: icon, actionKey: onSeeAll == nil ? nil : "seeAll", action: onSeeAll, helpKey: helpKey)
                    .padding(.horizontal, AzmnSpacing.screen)
                if items.isEmpty {
                    AzmnMessageState(titleKey: "noProductsTitle", bodyKey: "noProductsBody")
                } else {
                    LazyVGrid(columns: columns, spacing: AzmnSpacing.sm) {
                        ForEach(items) { card in
                            let saved = wishlist.ids.contains(card.id.apiString)
                            ProductTile(
                                card: card,
                                width: nil,
                                height: 300,
                                saved: saved,
                                saveLabel: saved ? "wishlistRemove" : "wishlistAdd",
                                onToggleSaved: {
                                    toggleSave(
                                        wishlist: wishlist,
                                        signedIn: model.session != nil,
                                        router: router,
                                        productId: card.id
                                    )
                                },
                                addLabel: "add",
                                adding: addingId == card.id,
                                onAdd: { onAdd?(card) },
                                onTap: { router.push(.product(slug: card.slug)) }
                            )
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.xs)
                }
            }
        }
        .frame(minHeight: 0)
    }
}

/// The category tab: every top-level category as a tile, three to a row like the Flutter grid.
struct CategoriesView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("categories").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                Spacer()
                AzmnHelpButton(key: "categories")
            }
            .padding(.horizontal, AzmnSpacing.screen)
            LoadView(key: 0, cacheKey: "catalog:categories", load: { [gateway = model.gateway] in try await gateway.categories() }) { categories in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AzmnSpacing.sm), count: 3), spacing: AzmnSpacing.sm) {
                        ForEach(categories) { category in
                            Button {
                                router.push(.category(id: category.id, slug: category.slug, name: category.displayName))
                            } label: {
                                Text(verbatim: category.displayName)
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 90)
                                    .background(AzmnColors.primaryLight)
                                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.tile))
                            }
                        }
                    }
                    .padding(AzmnSpacing.screen)
                }
            }
        }
        .background(AzmnColors.background)
    }
}

/// Product list for a category, a search or a store. Pages are appended; a failed page keeps the ones already loaded and
/// offers a retry for the next one, which is what the Flutter list does.
struct ProductListView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let titleKey: LocalizedStringKey?
    let titleText: String?
    let base: ProductQuery
    var searchable = false

    @State private var items: [ProductCardData] = []
    @State private var page = 0
    @State private var pages = 1
    @State private var loading = false
    @State private var failure: String?
    @State private var sort: String?
    @State private var condition: String?
    /// The card whose add is in flight, the same rule the rails follow.
    @State private var addingId: UUID?

    private var reloadKey: String { "\(base.hashValue)|\(sort ?? "")|\(condition ?? "")" }

    init(
        model: AppModel,
        router: AzmnRouter,
        titleKey: LocalizedStringKey? = nil,
        titleText: String? = nil,
        base: ProductQuery,
        searchable: Bool = false
    ) {
        self.model = model
        self.router = router
        self.titleKey = titleKey
        self.titleText = titleText
        self.base = base
        self.searchable = searchable
        // Flutter's `/search?sort=newest` opens the list with the sort already chosen, not with an empty filter.
        _sort = State(initialValue: base.sort)
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack(spacing: AzmnSpacing.xs) {
                Group {
                    if let titleKey { Text(titleKey) } else { Text(titleText ?? "") }
                }
                .font(AzmnCairo.title2(.bold))
                .foregroundStyle(AzmnColors.textPrimary)
                // HELP-02: what the order and the filters on this list mean.
                AzmnHelpButton(key: "searchResults")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AzmnSpacing.screen)
            if searchable { SearchBar(initial: base.q ?? "") { router.push(.search($0, sort: nil)) } }
            filters
            if items.isEmpty && !loading && failure == nil {
                AzmnMessageState(titleKey: "noProductsTitle", bodyKey: "noProductsBody")
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AzmnSpacing.sm), count: 2), spacing: AzmnSpacing.sm) {
                        ForEach(items) { card in
                            let saved = model.wishlist.ids.contains(card.id.apiString)
                            ProductTile(
                                card: card,
                                width: nil,
                                saved: saved,
                                saveLabel: saved ? "wishlistRemove" : "wishlistAdd",
                                onToggleSaved: {
                                    toggleSave(
                                        wishlist: model.wishlist,
                                        signedIn: model.session != nil,
                                        router: router,
                                        productId: card.id
                                    )
                                },
                                addLabel: "add",
                                adding: addingId == card.id,
                                onAdd: { addOrOpenProduct(model: model, router: router, card: card, addingId: $addingId) },
                                onTap: { router.push(.product(slug: card.slug)) }
                            )
                        }
                    }
                    .padding(AzmnSpacing.screen)
                    footer
                }
            }
        }
        .background(AzmnColors.background)
        .task(id: reloadKey) { await load(reset: true) }
    }

    @ViewBuilder
    private var footer: some View {
        if loading {
            AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.md)
        } else if let failure {
            AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                Task { await load(reset: false) }
            }
            .frame(height: 160)
        } else if page < pages {
            AzmnSecondaryButton(key: "loadMore") { Task { await load(reset: false) } }
                .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AzmnSpacing.xs) {
                pill("sortNewest", selected: sort == "newest") { sort = sort == "newest" ? nil : "newest" }
                pill("sortPriceAsc", selected: sort == "price_asc") { sort = sort == "price_asc" ? nil : "price_asc" }
                pill("sortPriceDesc", selected: sort == "price_desc") { sort = sort == "price_desc" ? nil : "price_desc" }
                pill("sortRating", selected: sort == "top_rated") { sort = sort == "top_rated" ? nil : "top_rated" }
                pill("conditionNew", selected: condition == "NEW") { condition = condition == "NEW" ? nil : "NEW" }
                pill("conditionUsed", selected: condition == "USED") { condition = condition == "USED" ? nil : "USED" }
            }
            .padding(.horizontal, AzmnSpacing.screen)
        }
    }

    private func pill(_ key: LocalizedStringKey, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(key)
                .font(AzmnCairo.footnote)
                .foregroundStyle(selected ? AzmnColors.onPrimary : AzmnColors.textPrimary)
                .padding(.horizontal, AzmnSpacing.sm)
                .padding(.vertical, AzmnSpacing.xxs)
                .background(selected ? AzmnColors.primary : AzmnColors.subtle)
                .clipShape(Capsule())
        }
    }

    private func load(reset: Bool) async {
        if loading { return }
        if reset {
            items = []
            page = 0
            pages = 1
        }
        guard page < pages else { return }
        loading = true
        failure = nil
        var query = base
        query.sort = sort
        query.condition = condition
        do {
            let result = try await model.gateway.searchProducts(query, page: page + 1, pageSize: 20)
            items.append(contentsOf: result.items)
            page = result.page
            pages = result.pages
        } catch is CancellationError {
            // A newer load replaced this one: nothing to show.
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

struct RecentlyViewedView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    /// The card whose add is in flight, the same rule the rails follow.
    @State private var addingId: UUID?

    var body: some View {
        VStack(alignment: .leading) {
            Text("recentlyViewedTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                .padding(.horizontal, AzmnSpacing.screen)
            LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.recentlyViewed() }) { items in
                if items.isEmpty {
                    AzmnMessageState(titleKey: "emptyRecentlyViewed")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AzmnSpacing.sm), count: 2), spacing: AzmnSpacing.sm) {
                            ForEach(items) { card in
                                let saved = model.wishlist.ids.contains(card.id.apiString)
                                ProductTile(
                                    card: card,
                                    width: nil,
                                    saved: saved,
                                    saveLabel: saved ? "wishlistRemove" : "wishlistAdd",
                                    onToggleSaved: {
                                        toggleSave(
                                            wishlist: model.wishlist,
                                            signedIn: model.session != nil,
                                            router: router,
                                            productId: card.id
                                        )
                                    },
                                    addLabel: "add",
                                    adding: addingId == card.id,
                                    onAdd: { addOrOpenProduct(model: model, router: router, card: card, addingId: $addingId) },
                                    onTap: { router.push(.product(slug: card.slug)) }
                                )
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
