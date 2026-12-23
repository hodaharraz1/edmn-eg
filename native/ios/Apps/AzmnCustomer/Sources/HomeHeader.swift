import AzmnCore
import Foundation
import SwiftUI

/// `EdmnSunburstBackground` (`packages/edmn_design/lib/src/components/sunburst.dart`): a radial gradient whose centre
/// sits above the top edge, plus nine white wedges fanning out of a point higher still. Every number is Flutter's:
/// `Alignment(0, -1.6)` puts the centre at y = -0.3 of the box, `radius: 1.8` is 1.8 of the shorter side, the stops are
/// 0 / 0.55 / 1, and each wedge runs from `(w/2, -0.6h)` at `pi*(i/18)*1.15 - pi*0.075` to
/// `pi*((i+0.7)/18)*1.15 - pi*0.075`, three heights long.
struct AzmnSunburstBackground: View {
    private static let rayCount = 18

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                gradient(side: side)
                Canvas { context, canvas in
                    let origin = CGPoint(x: canvas.width / 2, y: -canvas.height * 0.6)
                    let reach = canvas.height * 3
                    var index = 0
                    while index < Self.rayCount {
                        let ray = Self.wedge(index, rays: Self.rayCount, origin: origin, reach: reach)
                        context.fill(ray, with: .color(AzmnColors.rayOverlay))
                        index += 2
                    }
                }
            }
        }
    }

    private func gradient(side: CGFloat) -> RadialGradient {
        RadialGradient(
            stops: [
                .init(color: AzmnColors.sunburstCore, location: 0),
                .init(color: AzmnColors.sunburst, location: 0.55),
                .init(color: AzmnColors.sunburstDeep, location: 1),
            ],
            center: UnitPoint(x: 0.5, y: -0.3),
            startRadius: 0,
            endRadius: 1.8 * side
        )
    }

    /// One ray, `3h` long from `(w/2, -0.6h)`. The angle maths stays in `Double` and crosses into `CGFloat` once per
    /// coordinate, so the result builder never has to solve an expression that mixes the two.
    private static func wedge(_ index: Int, rays: Int, origin: CGPoint, reach: CGFloat) -> Path {
        let first = Double.pi * (Double(index) / Double(rays)) * 1.15 - Double.pi * 0.075
        let second = Double.pi * ((Double(index) + 0.7) / Double(rays)) * 1.15 - Double.pi * 0.075
        let firstX = CGFloat(cos(first)) * reach
        let firstY = CGFloat(sin(first)) * reach
        let secondX = CGFloat(cos(second)) * reach
        let secondY = CGFloat(sin(second)) * reach
        var wedge = Path()
        wedge.move(to: origin)
        wedge.addLine(to: CGPoint(x: origin.x + firstX, y: origin.y + firstY))
        wedge.addLine(to: CGPoint(x: origin.x + secondX, y: origin.y + secondY))
        wedge.closeSubpath()
        return wedge
    }
}

/// The guest's governorate, kept on the device the way Flutter's `quickLocationProvider` keeps it. It is not a secret, so
/// it sits in `UserDefaults` beside the other app preferences (`AppLanguage` stores its language the same way).
struct AzmnQuickGovernorate: Equatable {
    static let idKey = "edmn.customer.pref.quickGovernorate.id"
    static let nameKey = "edmn.customer.pref.quickGovernorate.name"

    var id: Int
    var name: String

    static func read() -> AzmnQuickGovernorate? {
        let defaults = UserDefaults.standard
        guard let id = defaults.object(forKey: idKey) as? Int else { return nil }
        return AzmnQuickGovernorate(id: id, name: defaults.string(forKey: nameKey) ?? "")
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(id, forKey: Self.idKey)
        defaults.set(name, forKey: Self.nameKey)
    }
}

/// The pinned home header: Flutter's `_SunburstHeader`. The sunburst runs under the status bar and the row inside it
/// holds the delivery pill, the account button, the wishlist button and the search pill, in that order.
struct HomeHeader: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    @State private var defaultAddress: AccountAddressData?
    @State private var quick = AzmnQuickGovernorate.read()
    @State private var picking = false

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            HStack(spacing: AzmnSpacing.xs) {
                Button { openLocation() } label: { locationPill }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("deliveryAddress"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                circleButton(AzmnIcons.personOutlineRounded, labelKey: "accountTitle", tint: AzmnColors.primary) {
                    router.push(.account)
                }
                // CART-TOP-01: the cart left the bottom bar and sits beside the account button, with its count.
                circleButton(
                    AzmnIcons.cartRounded,
                    labelKey: "cartTitle",
                    tint: AzmnColors.primary,
                    badge: model.cart.cart?.itemCount ?? 0
                ) {
                    router.openCart(signedIn: model.session != nil)
                }
                circleButton(AzmnIcons.favoriteRounded, labelKey: "wishlistTitle", tint: AzmnColors.brandRed) {
                    router.push(.feature(feature: "account", screen: "wishlist", args: [:]))
                }
            }
            HomeSearchPill { router.push(.search("", sort: nil)) }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .padding(.top, AzmnSpacing.xs)
        .padding(.bottom, AzmnSpacing.md)
        .frame(maxWidth: .infinity)
        .background { AzmnSunburstBackground().ignoresSafeArea(edges: .top) }
        .task(id: model.session?.userId) { await loadDefaultAddress() }
        .sheet(isPresented: $picking) {
            HomeGovernoratePicker(model: model) { chosen in
                chosen.save()
                quick = chosen
                picking = false
            }
        }
    }

    /// Signed in: the default delivery address, else the guest's saved governorate, else the prompt. Flutter reads the
    /// same three in the same order in `_LocationPill`.
    private var pillText: Text {
        if let address = defaultAddress {
            // Flutter shows `label ?? homeLabel` for an address saved without one.
            let label = address.rawLabel.isEmpty ? String(localized: "homeLabel") : address.rawLabel
            return Text(verbatim: "\(label) - \(address.street)")
        }
        if let quick, !quick.name.isEmpty {
            return Text(verbatim: quick.name)
        }
        return Text("selectGovernorate")
    }

    private var locationPill: some View {
        HStack(spacing: AzmnSpacing.xxs) {
            AzmnIcons.glyph(AzmnIcons.homeRounded, size: AzmnSizes.icon)
                .foregroundStyle(AzmnColors.sunburstText)
            pillText
                .font(AzmnCairo.font(size: 12, weight: .bold))
                .foregroundStyle(AzmnColors.sunburstText)
                .lineLimit(1)
                .truncationMode(.tail)
            AzmnIcons.glyph(AzmnIcons.keyboardArrowDownRounded, size: AzmnSizes.iconSm)
                .foregroundStyle(AzmnColors.sunburstText)
        }
        .padding(.horizontal, AzmnSpacing.sm)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: AzmnRadii.chip)
                .fill(AzmnColors.surface)
                .azmnCardShadow()
        )
    }

    /// A solid circle with the icon dead centre. The wishlist one is `filled`, which is the red heart Flutter draws.
    private func circleButton(
        _ codepoint: UInt32,
        labelKey: String,
        tint: Color,
        badge: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            AzmnIcons.glyph(codepoint, size: AzmnSizes.icon)
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(Circle().fill(AzmnColors.surface).azmnCardShadow())
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(verbatim: badge > 99 ? "99+" : "\(badge)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Circle().fill(AzmnColors.brandRed))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(labelKey)))
        .accessibilityValue(badge > 0 ? Text(verbatim: "\(badge)") : Text(verbatim: ""))
    }

    /// Signed in the pill opens the address book; a guest picks a governorate here, exactly as Flutter does.
    private func openLocation() {
        if model.session != nil {
            router.push(.feature(feature: "account", screen: "addresses", args: [:]))
        } else {
            picking = true
        }
    }

    private func loadDefaultAddress() async {
        guard model.session != nil else {
            defaultAddress = nil
            return
        }
        let list = (try? await model.gateway.addresses()) ?? []
        defaultAddress = list.first(where: { $0.isDefault }) ?? list.first
    }
}

/// The white search pill: a search icon and a hint that cycles through four example searches every 2.8 seconds, and stays
/// on the first one when the system asks for reduced motion (`MediaQuery.disableAnimationsOf` in Flutter).
struct HomeSearchPill: View {
    var onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    private let hintKeys = ["searchHintPhones", "searchHintWatches", "searchHintConsoles", "searchHintAppliances"]

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: AzmnSpacing.xs) {
                AzmnIcons.glyph(AzmnIcons.searchRounded, size: AzmnSizes.icon)
                    .foregroundStyle(AzmnColors.textSecondary)
                Text(LocalizedStringKey(hintKeys[index % hintKeys.count]))
                    .font(AzmnCairo.font(size: 14, weight: .regular))
                    .foregroundStyle(AzmnColors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, AzmnSpacing.md)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: AzmnRadii.chip)
                    .fill(AzmnColors.surface)
                    .azmnCardShadow()
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("searchProductsHint"))
        // The UI test's handle on the way into search (TypingUITests).
        .accessibilityIdentifier("home.search")
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                if Task.isCancelled { return }
                index += 1
            }
        }
    }
}

/// Flutter's `_DealBanner`: a brand message, not data, on the header gradient with the emblem at 70 on the trailing side.
struct HomeDealBanner: View {
    var onTap: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: AzmnSpacing.sm) {
                VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                    Text("protectedDealBannerTitle")
                        .font(AzmnCairo.font(size: 20, weight: .heavy))
                        .foregroundStyle(AzmnColors.onAccent)
                        .padding(.horizontal, AzmnSpacing.sm)
                        .padding(.vertical, AzmnSpacing.xxs)
                        .background(RoundedRectangle(cornerRadius: AzmnRadii.small).fill(AzmnColors.accent))
                    Text("protectedDealBannerBody")
                        .font(AzmnCairo.font(size: 14, weight: .semibold))
                        .foregroundStyle(AzmnColors.onPrimary)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 0) {
                        Text("shopNow")
                            .font(AzmnCairo.font(size: 12, weight: .heavy))
                            .foregroundStyle(AzmnColors.primaryDark)
                        AzmnIcons.glyph(AzmnIcons.chevronRightRounded, size: AzmnSizes.iconSm)
                            .foregroundStyle(AzmnColors.primaryDark)
                            // `chevron_right` declares matchTextDirection, so Flutter mirrors it in Arabic.
                            .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
                    }
                    .padding(.horizontal, AzmnSpacing.sm)
                    .padding(.vertical, AzmnSpacing.xxs)
                    .background(Capsule().fill(AzmnColors.surface))
                }
                Spacer(minLength: 0)
                AzmnLogo(variant: .emblem, height: 70)
            }
            .padding(AzmnSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [AzmnColors.primaryDeep, AzmnColors.primaryDark, AzmnColors.primary],
                    startPoint: layoutDirection == .rightToLeft ? .topTrailing : .topLeading,
                    endPoint: layoutDirection == .rightToLeft ? .bottomLeading : .bottomTrailing
                )
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
                .azmnCardShadow()
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.deals")
    }
}

/// The governorate list the guest picks from: the same 27 names the address form and the shipping price use.
struct HomeGovernoratePicker: View {
    @ObservedObject var model: AppModel
    var onPick: (AzmnQuickGovernorate) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [GovernorateData] = []
    @State private var failed = false
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    HStack { Spacer(); AzmnSpinner(); Spacer() }
                } else if failed {
                    Text("stateErrorTitle")
                        .font(AzmnCairo.font(size: 14, weight: .regular))
                } else {
                    ForEach(items) { item in
                        Button {
                            onPick(AzmnQuickGovernorate(id: item.id, name: item.nameAr))
                            dismiss()
                        } label: {
                            Text(verbatim: item.nameAr)
                                .font(AzmnCairo.font(size: 15, weight: .regular))
                                .foregroundStyle(AzmnColors.textPrimary)
                        }
                    }
                }
            }
            .navigationTitle(Text("selectGovernorate"))
        }
        .task {
            let installation = await model.installationId()
            items = (try? await model.gateway.governorates(installationId: installation)) ?? []
            failed = items.isEmpty
            loading = false
        }
    }
}
