import AzmnCore
import SwiftUI

/// The hub: the two sections with their categories, my ads, my saved ads, and the safety warning the server sends.
///
/// The views take data and closures, never a client: the app loads and hands over, so a generator rename cannot reach this
/// file. Copy comes from the ARB keys the app ships, through `LocalizedStringKey`.
public struct ClassifiedsHubView: View {
    private let taxonomy: ClassifiedsTaxonomy
    private let onSection: (String) -> Void
    private let onMine: () -> Void
    private let onFavorites: () -> Void
    private let onNewAd: () -> Void

    public init(
        taxonomy: ClassifiedsTaxonomy,
        onSection: @escaping (String) -> Void,
        onMine: @escaping () -> Void,
        onFavorites: @escaping () -> Void,
        onNewAd: @escaping () -> Void
    ) {
        self.taxonomy = taxonomy
        self.onSection = onSection
        self.onMine = onMine
        self.onFavorites = onFavorites
        self.onNewAd = onNewAd
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                ForEach(taxonomy.sections) { section in
                    Button {
                        onSection(section.slug)
                    } label: {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(section.label)
                                .font(AzmnType.section.font)
                                .foregroundStyle(AzmnColors.primaryDark)
                            Text(section.categories.map(\.label).joined(separator: " - "))
                                .font(AzmnType.caption.font)
                                .foregroundStyle(AzmnColors.textSecondary)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AzmnSpacing.md)
                        .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: AzmnSpacing.sm) {
                    secondaryButton("classifiedsMyAds", action: onMine)
                    secondaryButton("classifiedsFavorites", action: onFavorites)
                }
                Button(action: onNewAd) {
                    Text("classifiedsNewAd")
                        .font(AzmnType.button.font)
                        .foregroundStyle(AzmnColors.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: AzmnSizes.buttonHeight)
                        .background(AzmnColors.primary, in: Capsule())
                }
                .buttonStyle(.plain)
                if !taxonomy.safetyWarning.isEmpty {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        Text("classifiedsSafetyTitle")
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.warning)
                        Text(taxonomy.safetyWarning)
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AzmnSpacing.sm)
                    .background(AzmnColors.warningLight, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
    }

    private func secondaryButton(_ key: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(key)
                .font(AzmnType.button.font)
                .foregroundStyle(AzmnColors.primary)
                .frame(maxWidth: .infinity, minHeight: AzmnSizes.secondaryButtonHeight)
                .overlay(Capsule().stroke(AzmnColors.primary, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// One section: the category pills, the three sorts, the list, and a "more" row while there is more.
public struct ClassifiedsBrowseView: View {
    private let title: String
    private let categories: [ClassifiedsSectionData.Category]
    private let cards: [ClassifiedsCard]
    private let total: Int
    private let filters: ClassifiedsFilters
    private let loadingMore: Bool
    private let onCategory: (String?) -> Void
    private let onSort: (String) -> Void
    private let onOpen: (String) -> Void
    private let onMore: () -> Void
    private let onNewAd: () -> Void

    public init(
        title: String,
        categories: [ClassifiedsSectionData.Category],
        cards: [ClassifiedsCard],
        total: Int,
        filters: ClassifiedsFilters,
        loadingMore: Bool,
        onCategory: @escaping (String?) -> Void,
        onSort: @escaping (String) -> Void,
        onOpen: @escaping (String) -> Void,
        onMore: @escaping () -> Void,
        onNewAd: @escaping () -> Void
    ) {
        self.title = title
        self.categories = categories
        self.cards = cards
        self.total = total
        self.filters = filters
        self.loadingMore = loadingMore
        self.onCategory = onCategory
        self.onSort = onSort
        self.onOpen = onOpen
        self.onMore = onMore
        self.onNewAd = onNewAd
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        pill(String(localized: "classifiedsBrowseAll"), selected: filters.category == nil) { onCategory(nil) }
                        ForEach(categories) { category in
                            pill(category.label, selected: filters.category == category.slug) {
                                onCategory(category.slug)
                            }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        pill(String(localized: "classifiedsSortNewest"), selected: filters.sort == "newest") { onSort("newest") }
                        pill(String(localized: "classifiedsSortCheapest"), selected: filters.sort == "cheapest") { onSort("cheapest") }
                        pill(String(localized: "classifiedsSortPriciest"), selected: filters.sort == "priciest") { onSort("priciest") }
                    }
                }
                if total > 0 {
                    Text("\(total)")
                        .font(AzmnType.caption.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                if cards.isEmpty {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        Text("classifiedsEmptyTitle")
                            .font(AzmnType.cardTitle.font)
                            .foregroundStyle(AzmnColors.textPrimary)
                        Text("classifiedsEmptyMessage")
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                        Button(action: onNewAd) {
                            Text("classifiedsNewAd")
                                .font(AzmnType.button.font)
                                .foregroundStyle(AzmnColors.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, AzmnSpacing.lg)
                } else {
                    ForEach(cards) { card in
                        ClassifiedsCardRow(card: card) { onOpen(card.id) }
                    }
                    if cards.count < total {
                        Button(action: onMore) {
                            if loadingMore {
                                ProgressView()
                            } else {
                                Text("loadMore")
                                    .font(AzmnType.button.font)
                                    .foregroundStyle(AzmnColors.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, minHeight: AzmnSizes.minTouch)
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
        .navigationTitle(Text(title))
    }

    /// One pill. The label is a plain String, so a caller can pass either a server label or a localised key; a bare literal
    /// would be ambiguous between String and LocalizedStringKey.
    private func pill(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(AzmnType.secondary.font)
                .foregroundStyle(selected ? AzmnColors.onPrimary : AzmnColors.textPrimary)
                .padding(.horizontal, AzmnSpacing.sm)
                .padding(.vertical, AzmnSpacing.xs)
                .background(selected ? AzmnColors.primary : AzmnColors.surface, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// One card row: photo, title, price, the negotiable note, the spec line, the place, the date and the status.
public struct ClassifiedsCardRow: View {
    private let card: ClassifiedsCard
    private let onOpen: () -> Void

    public init(card: ClassifiedsCard, onOpen: @escaping () -> Void) {
        self.card = card
        self.onOpen = onOpen
    }

    public var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: AzmnSpacing.sm) {
                AsyncImage(url: card.imageUrl.flatMap(URL.init(string:))) { image in
                    // CHROME-01: cropped to its box; laid out alone a filled photo is wider than the box and drags it.
                    Color.clear.overlay { image.resizable().scaledToFill() }.clipped()
                } placeholder: {
                    AzmnColors.subtle
                }
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(card.title)
                        .font(AzmnType.cardTitle.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .lineLimit(2)
                    Text(ClassifiedsMoney.egp(card.pricePiasters))
                        .font(AzmnType.price.font)
                        .foregroundStyle(AzmnColors.primary)
                    if card.negotiable {
                        Text("classifiedsNegotiable")
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                    if !card.specLine.isEmpty {
                        Text(card.specLine)
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                            .lineLimit(1)
                    }
                    if !card.place.isEmpty {
                        Text(card.place)
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                            .lineLimit(1)
                    }
                    if let status = card.status {
                        Text(status)
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.primary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(AzmnSpacing.sm)
            .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
        }
        .buttonStyle(.plain)
    }
}

/// One ad: the photo, the price, the place, the specs, the description, the advertiser, the safety warning, and the
/// actions the server allows. A read-only listing shows no actions at all.
public struct ClassifiedListingView: View {
    private let listing: ClassifiedListing
    private let busy: Bool
    private let onFavorite: () -> Void
    private let onRequestPhone: () -> Void
    private let onMessage: () -> Void
    private let onReport: () -> Void

    public init(
        listing: ClassifiedListing,
        busy: Bool,
        onFavorite: @escaping () -> Void,
        onRequestPhone: @escaping () -> Void,
        onMessage: @escaping () -> Void,
        onReport: @escaping () -> Void = {}
    ) {
        self.listing = listing
        self.busy = busy
        self.onFavorite = onFavorite
        self.onRequestPhone = onRequestPhone
        self.onMessage = onMessage
        self.onReport = onReport
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AsyncImage(url: listing.images.first.flatMap(URL.init(string:))) { image in
                    // CHROME-01: the listing photo filled past the screen's width and pushed the whole page wider than
                    // the phone; it is cropped to its 220-high box now.
                    Color.clear.overlay { image.resizable().scaledToFill() }.clipped()
                } placeholder: {
                    AzmnColors.subtle
                }
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))

                Text(listing.title)
                    .font(AzmnType.section.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                HStack {
                    Text(ClassifiedsMoney.egp(listing.pricePiasters))
                        .font(AzmnType.priceLarge.font)
                        .foregroundStyle(AzmnColors.primary)
                    if listing.negotiable {
                        Text("classifiedsNegotiable")
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                }
                if !listing.place.isEmpty {
                    Text(listing.place)
                        .font(AzmnType.secondary.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                if !listing.specs.isEmpty {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        Text("classifiedsSpecs")
                            .font(AzmnType.cardTitle.font)
                            .foregroundStyle(AzmnColors.textPrimary)
                        ForEach(listing.specs, id: \.label) { spec in
                            HStack {
                                Text(spec.label)
                                    .font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                Spacer()
                                Text(spec.value)
                                    .font(AzmnType.bodyStrong.font)
                                    .foregroundStyle(AzmnColors.textPrimary)
                            }
                        }
                    }
                }
                Text(listing.description)
                    .font(AzmnType.body.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                Text(listing.advertiserName)
                    .font(AzmnType.bodyStrong.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                if !listing.safetyWarning.isEmpty {
                    Text(listing.safetyWarning)
                        .font(AzmnType.secondary.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .padding(AzmnSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AzmnColors.warningLight, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
                }
                if !listing.mine {
                    HStack(spacing: AzmnSpacing.sm) {
                        Button(action: onFavorite) {
                            Image(systemName: listing.saved ? "heart.fill" : "heart")
                                .foregroundStyle(listing.saved ? AzmnColors.brandRed : AzmnColors.primary)
                                .frame(width: AzmnSizes.minTouch, height: AzmnSizes.minTouch)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                        Button(action: onMessage) {
                            Text("classifiedsMessageAdvertiser")
                                .font(AzmnType.button.font)
                                .foregroundStyle(AzmnColors.primary)
                                .frame(maxWidth: .infinity, minHeight: AzmnSizes.secondaryButtonHeight)
                                .overlay(Capsule().stroke(AzmnColors.primary, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                        phoneButton
                    }
                    Button(action: onReport) {
                        Text("classifiedsReport")
                            .font(AzmnType.button.font)
                            .foregroundStyle(AzmnColors.primary)
                            .frame(maxWidth: .infinity, minHeight: AzmnSizes.secondaryButtonHeight)
                            .overlay(Capsule().stroke(AzmnColors.primary, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
    }

    @ViewBuilder
    private var phoneButton: some View {
        switch listing.phoneRequest {
        case .approved:
            if let phone = listing.phone {
                Text(phone)
                    .font(AzmnType.bodyStrong.font)
                    .foregroundStyle(AzmnColors.primary)
            }
        case .pending:
            Text("classifiedsPhonePending")
                .font(AzmnType.caption.font)
                .foregroundStyle(AzmnColors.textSecondary)
        case .declined:
            Text("classifiedsPhoneDeclined")
                .font(AzmnType.caption.font)
                .foregroundStyle(AzmnColors.textSecondary)
        case .none:
            Button(action: onRequestPhone) {
                Text("classifiedsRequestPhone")
                    .font(AzmnType.button.font)
                    .foregroundStyle(AzmnColors.onPrimary)
                    .frame(maxWidth: .infinity, minHeight: AzmnSizes.buttonHeight)
                    .background(AzmnColors.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
    }
}

/// The report sheet: the server's reasons, one optional note, and a send button that stays off until a reason is picked.
///
/// The reasons arrive from the app (which loads them from the server); this view only draws them and reports the pick as
/// the server's own code.
public struct ClassifiedsReportSheet: View {
    private let reasons: [ClassifiedsReportReason]
    private let loading: Bool
    private let failed: Bool
    private let busy: Bool
    private let onRetry: () -> Void
    private let onCancel: () -> Void
    private let onSubmit: (String, String?) -> Void

    @State private var picked: String?
    @State private var note = ""

    public init(
        reasons: [ClassifiedsReportReason],
        loading: Bool,
        failed: Bool,
        busy: Bool,
        onRetry: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onSubmit: @escaping (String, String?) -> Void
    ) {
        self.reasons = reasons
        self.loading = loading
        self.failed = failed
        self.busy = busy
        self.onRetry = onRetry
        self.onCancel = onCancel
        self.onSubmit = onSubmit
    }

    public var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if failed {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        Text("reportReasonLoadFailed")
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                        Button(action: onRetry) {
                            Text("retry")
                                .font(AzmnType.button.font)
                                .foregroundStyle(AzmnColors.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(AzmnSpacing.screen)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                            Text("classifiedsReportPickReason")
                                .font(AzmnType.secondary.font)
                                .foregroundStyle(AzmnColors.textSecondary)
                            ForEach(reasons) { reason in
                                Button {
                                    picked = reason.code
                                } label: {
                                    HStack(spacing: AzmnSpacing.sm) {
                                        Text(reason.label)
                                            .font(AzmnType.body.font)
                                            .foregroundStyle(picked == reason.code ? AzmnColors.primary : AzmnColors.textPrimary)
                                        Spacer()
                                        if picked == reason.code {
                                            Image(systemName: "checkmark")
                                                .foregroundStyle(AzmnColors.primary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, minHeight: AzmnSizes.minTouch, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                            }
                            TextField("classifiedsReportNote", text: $note)
                                .font(AzmnType.body.font)
                                .textFieldStyle(.roundedBorder)
                        }
                        .padding(AzmnSpacing.screen)
                    }
                }
            }
            .background(AzmnColors.background)
            .navigationTitle(Text("classifiedsReport"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) { Text("cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: send) { Text("classifiedsReport") }
                        .disabled(picked == nil || busy)
                }
            }
        }
    }

    private func send() {
        guard let picked else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        onSubmit(picked, trimmed.isEmpty ? nil : trimmed)
    }
}
