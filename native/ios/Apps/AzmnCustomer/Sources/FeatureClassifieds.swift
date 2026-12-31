import AzmnClassifiedsKit
import AzmnCore
import SwiftUI

/// The ads screens on iOS, wired to the shell.
///
/// The kit owns the views and the models; this file is the seam: it maps a route to a view, loads through the app's
/// gateway (which implements ClassifiedsCalling), and pushes routes for the screens the kit does not draw itself.
struct ClassifiedsFeature: AzmnFeature {
    let id = "classifieds"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "root", "":
            return AnyView(ClassifiedsHubScreen(env: env))
        case "vehicles", "real-estate":
            return AnyView(ClassifiedsBrowseScreen(env: env, section: screen))
        case "listing":
            if let id = args["id"] {
                return AnyView(ClassifiedsListingScreen(env: env, listingId: id))
            }
            return AnyView(AzmnMessageState(titleKey: "classifiedsEmptyTitle"))
        case "mine":
            return AnyView(ClassifiedsListScreen(env: env, mine: true))
        case "favorites":
            return AnyView(ClassifiedsListScreen(env: env, mine: false))
        default:
            return AnyView(ClassifiedsHubScreen(env: env))
        }
    }
}

/// The hub: the two sections with their categories, my ads, my saved ads, a new ad, and the safety warning.
private struct ClassifiedsHubScreen: View {
    let env: FeatureEnv
    @State private var taxonomy: Loadable<ClassifiedsTaxonomy> = .loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch taxonomy {
            case .loading:
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let code):
                AzmnMessageState(titleKey: problemKey(code), actionKey: "retry") { attempt += 1 }
            case .ready(let data):
                ClassifiedsHubView(
                    taxonomy: data,
                    onSection: { slug in env.router.push(.feature(feature: "classifieds", screen: slug, args: [:])) },
                    onMine: { env.router.push(.feature(feature: "classifieds", screen: "mine", args: [:])) },
                    onFavorites: { env.router.push(.feature(feature: "classifieds", screen: "favorites", args: [:])) },
                    onNewAd: { env.router.push(.feature(feature: "classifieds", screen: "new", args: [:])) }
                )
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("classifieds")
        .task(id: attempt) {
            do {
                taxonomy = .ready(try await env.model.gateway.taxonomy())
            } catch {
                taxonomy = .failed(Problem.code(error))
            }
        }
    }
}

/// One section: the categories, the sorts, the list, and a "more" row while there is more.
private struct ClassifiedsBrowseScreen: View {
    let env: FeatureEnv
    let section: String

    @State private var filters = ClassifiedsFilters()
    @State private var cards: [ClassifiedsCard] = []
    @State private var total = 0
    @State private var page = 1
    @State private var loading = true
    @State private var loadingMore = false
    @State private var failure: String?
    @State private var categories: [ClassifiedsSectionData.Category] = []
    @State private var title = ""

    var body: some View {
        Group {
            if failure != nil, cards.isEmpty {
                AzmnMessageState(titleKey: problemKey(failure ?? "network"), actionKey: "retry") {
                    Task { await load(reset: true) }
                }
            } else if loading, cards.isEmpty {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ClassifiedsBrowseView(
                    title: title,
                    categories: categories,
                    cards: cards,
                    total: total,
                    filters: filters,
                    loadingMore: loadingMore,
                    onCategory: { slug in
                        filters.category = slug
                        Task { await load(reset: true) }
                    },
                    onSort: { sort in
                        filters.sort = sort
                        Task { await load(reset: true) }
                    },
                    onOpen: { id in env.router.push(.feature(feature: "classifieds", screen: "listing", args: ["id": id])) },
                    onMore: { Task { await load(reset: false) } },
                    onNewAd: { env.router.push(.feature(feature: "classifieds", screen: "new", args: [:])) }
                )
            }
        }
        .background(AzmnColors.background)
        // The section's own name once the server has sent it (عربيات · عقارات).
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            filters.section = section
            if let data = try? await env.model.gateway.taxonomy() {
                let match = data.sections.first { $0.slug == section }
                categories = match?.categories ?? []
                title = match?.label ?? ""
            }
            await load(reset: true)
        }
    }

    private func load(reset: Bool) async {
        if reset { page = 1; loading = true } else { loadingMore = true }
        failure = nil
        do {
            let answer = try await env.model.gateway.browse(filters, page: reset ? 1 : page + 1)
            cards = reset ? answer.cards : cards + answer.cards
            total = answer.total
            page = answer.page
        } catch {
            failure = Problem.code(error)
        }
        loading = false
        loadingMore = false
    }
}

/// My ads and my saved ads: the same list, two sources.
private struct ClassifiedsListScreen: View {
    let env: FeatureEnv
    let mine: Bool

    @State private var cards: [ClassifiedsCard] = []
    @State private var loading = true
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if loading {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let failure {
                AzmnMessageState(titleKey: problemKey(failure), actionKey: "retry") { attempt += 1 }
            } else if cards.isEmpty {
                AzmnMessageState(titleKey: mine ? "classifiedsEmptyMineTitle" : "classifiedsEmptyFavoritesTitle")
            } else {
                ScrollView {
                    VStack(spacing: AzmnSpacing.sm) {
                        ForEach(cards) { card in
                            ClassifiedsCardRow(card: card) {
                                env.router.push(.feature(feature: "classifieds", screen: "listing", args: ["id": card.id]))
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.md)
                }
                .background(AzmnColors.background)
        .navigationTitle(LocalizedStringKey(mine ? "classifiedsMyAds" : "classifiedsFavorites"))
        .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: attempt) {
            loading = true
            do {
                cards = mine ? try await env.model.gateway.mine().cards : try await env.model.gateway.favorites()
            } catch {
                failure = Problem.code(error)
            }
            loading = false
        }
    }
}

/// One ad. The kit draws it; this screen loads it and performs the three actions the server allows.
private struct ClassifiedsListingScreen: View {
    let env: FeatureEnv
    let listingId: String

    @State private var listing: Loadable<ClassifiedListing> = .loading
    @State private var busy = false
    @State private var attempt = 0
    @State private var savedIntent = IdempotencyIntent()
    @State private var phoneIntent = IdempotencyIntent()
    @State private var messageIntent = IdempotencyIntent()
    @State private var reportIntent = IdempotencyIntent()
    @State private var reportShown = false
    @State private var reportReasons: [ClassifiedsReportReason] = []
    @State private var reasonsLoading = false
    @State private var reasonsFailed = false
    @State private var reporting = false
    @State private var notice: (key: LocalizedStringKey, tone: AzmnStatusChip.Tone)?

    var body: some View {
        Group {
            switch listing {
            case .loading:
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let code):
                AzmnMessageState(titleKey: problemKey(code), actionKey: "retry") { attempt += 1 }
            case .ready(let data):
                ClassifiedListingView(
                    listing: data,
                    busy: busy,
                    onFavorite: {
                        act(savedIntent) {
                            try await env.model.gateway.setSaved(
                                id: data.id,
                                saved: !data.saved,
                                idempotencyKey: savedIntent.key
                            )
                        }
                    },
                    onRequestPhone: {
                        act(phoneIntent) {
                            try await env.model.gateway.requestPhone(id: data.id, idempotencyKey: phoneIntent.key)
                        }
                    },
                    onMessage: {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                let conversation = try await env.model.gateway.messageAdvertiser(
                                    id: data.id,
                                    idempotencyKey: messageIntent.key
                                )
                                messageIntent.onSuccess()
                                env.router.push(.feature(feature: "messaging", screen: "thread", args: ["threadId": conversation]))
                            } catch {
                                messageIntent.onFailure(code: Problem.code(error))
                            }
                        }
                    },
                    onReport: {
                        reportShown = true
                        loadReportReasons()
                    }
                )
            }
        }
        .background(AzmnColors.background)
        .navigationTitle(LocalizedStringKey("classifieds"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            do {
                listing = .ready(try await env.model.gateway.listing(id: listingId))
            } catch {
                listing = .failed(Problem.code(error))
            }
        }
        .overlay(alignment: .top) {
            if let notice {
                AzmnNotice(key: notice.key, tone: notice.tone)
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.top, AzmnSpacing.sm)
            }
        }
        .sheet(isPresented: $reportShown) {
            ClassifiedsReportSheet(
                reasons: reportReasons,
                loading: reasonsLoading,
                failed: reasonsFailed,
                busy: reporting,
                onRetry: { loadReportReasons() },
                onCancel: { reportShown = false },
                onSubmit: { code, note in submitReport(code: code, note: note) }
            )
        }
    }

    private func loadReportReasons() {
        reasonsLoading = true
        reasonsFailed = false
        Task {
            do {
                reportReasons = try await env.model.gateway.classifiedReportReasons()
            } catch {
                reasonsFailed = true
            }
            reasonsLoading = false
        }
    }

    private func submitReport(code: String, note: String?) {
        reporting = true
        Task {
            defer { reporting = false }
            do {
                try await env.model.gateway.report(
                    id: listingId,
                    reason: code,
                    note: note,
                    idempotencyKey: reportIntent.key
                )
                reportIntent.onSuccess()
                reportShown = false
                notice = ("classifiedsReportDone", .success)
            } catch {
                let failure = Problem.code(error)
                reportIntent.onFailure(code: failure)
                notice = (problemKey(failure), .danger)
            }
        }
    }

    private func act(_ intent: IdempotencyIntent? = nil, _ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work()
                intent?.onSuccess()
            } catch {
                intent?.onFailure(code: Problem.code(error))
            }
            attempt += 1
        }
    }
}
