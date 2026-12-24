import AzmnCore
import AzmnSessionKit
import SwiftUI
import UIKit

/// SERVICES-TAB-01: the services section. A provider (a craftsman, a designer, a tutor, a hall) starts a protected deal
/// here and sends the link; the person who pays opens that link here. Below are the service and deposit deals this
/// account is part of. The money rules are the server's: this page only starts the flows that already exist.
struct ServicesHubView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var deals: [DealSummaryData] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var createType: String?
    /// SERVICES-ANY-01: the title the chosen kind starts the form with ("شقة", "عربية"…); empty for "anything else".
    @State private var createTitle = ""
    @State private var createdLink: String?

    private var serviceDeals: [DealSummaryData] {
        deals
            .filter { $0.dealType == "SERVICE" || $0.dealType == "ADVANCE" }
            // Open deals first, then the closed ones, each in the server's order.
            .sorted { !dealIsClosed($0.status) && dealIsClosed($1.status) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        Text("servicesHubTitle")
                            .font(AzmnCairo.font(size: 18, weight: .bold))
                            .foregroundStyle(AzmnColors.primary)
                        Text("servicesHubBody")
                            .font(AzmnCairo.body)
                            .foregroundStyle(AzmnColors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: AzmnSpacing.xs) {
                    ServiceStep(number: 1, key: "dealStepHold")
                    ServiceStep(number: 2, key: "dealStepDeliver")
                    ServiceStep(number: 3, key: "dealStepRelease")
                }
                anythingSection
                ServiceActionCard(glyph: AzmnIcons.handymanRounded, titleKey: "servicesOfferTitle",
                                  bodyKey: "servicesOfferBody", helpKey: "servicesOffer") {
                    start("SERVICE")
                }
                ServiceActionCard(glyph: AzmnIcons.paymentsOutlined, titleKey: "servicesAdvanceTitle",
                                  bodyKey: "servicesAdvanceBody", helpKey: "servicesAdvance") {
                    start("ADVANCE")
                }
                ServiceActionCard(glyph: AzmnIcons.receiptLongRounded, titleKey: "servicesPayTitle",
                                  bodyKey: "servicesPayBody", helpKey: "servicesPay") {
                    if model.session == nil {
                        router.openLogin()
                    } else {
                        router.push(.feature(feature: "deals", screen: "join", args: [:]))
                    }
                }
                HStack {
                    AzmnSectionHeader(key: "servicesMine")
                    Spacer()
                    AzmnHelpButton(key: "servicesMine")
                }
                if model.session == nil {
                    AzmnMessageState(titleKey: "signInPromptTitle", bodyKey: "signInPromptBody", actionKey: "signIn") {
                        router.openLogin()
                    }
                } else if loading && deals.isEmpty {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let failure, deals.isEmpty {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else if serviceDeals.isEmpty {
                    AzmnMessageState(titleKey: "servicesMineEmpty", bodyKey: "servicesMineEmptyBody")
                } else {
                    ForEach(serviceDeals) { deal in
                        Button {
                            router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": deal.id.uuidString]))
                        } label: {
                            ServiceDealRow(deal: deal)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .azmnScreen("servicesTab")
        .refreshable { if model.session != nil { await load() } }
        .task(id: model.session?.userId) {
            if model.session != nil { await load() } else { deals = [] }
        }
        .sheet(isPresented: Binding(get: { createType != nil }, set: { if !$0 { createType = nil } })) {
            NewServiceDealView(model: model, initialType: createType ?? "SERVICE", initialTitle: createTitle) { link in
                createType = nil
                createdLink = link
                Task { await load() }
            }
        }
        .alert("safeDealsLinkTitle", isPresented: Binding(get: { createdLink != nil }, set: { if !$0 { createdLink = nil } })) {
            Button("safeDealsCopyLink") {
                UIPasteboard.general.string = createdLink
                createdLink = nil
            }
            Button("done", role: .cancel) { createdLink = nil }
        } message: {
            Text("safeDealsCopyHint")
        }
    }

    /// SERVICES-ANY-01: everyday things people pay upfront for, each one a protected deal of the kind that fits it.
    /// A kind only picks the deal type and the form's starting title; the buyer writes the rest, and the server's rules
    /// for that type are unchanged.
    private static let kinds: [(key: String, type: String)] = [
        ("servicesKindApartment", "ADVANCE"),
        ("servicesKindCar", "ADVANCE"),
        ("servicesKindHall", "ADVANCE"),
        ("servicesKindFurniture", "ADVANCE"),
        ("servicesKindTrip", "ADVANCE"),
        ("servicesKindHandyman", "SERVICE"),
        ("servicesKindLessons", "SERVICE"),
        ("servicesKindOnline", "SERVICE"),
        ("servicesKindOther", "ADVANCE"),
    ]

    private var anythingSection: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text("servicesAnythingTitle")
                    .font(AzmnCairo.font(size: 17, weight: .bold))
                    .foregroundStyle(AzmnColors.textPrimary)
                Text("servicesAnythingBody")
                    .font(AzmnCairo.footnote)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: AzmnSpacing.xs), GridItem(.flexible())],
                          spacing: AzmnSpacing.xs) {
                    ForEach(Self.kinds, id: \.key) { kind in
                        Button {
                            let other = kind.key == "servicesKindOther"
                            start(kind.type, title: other ? "" : String(localized: String.LocalizationValue(kind.key)))
                        } label: {
                            Text(LocalizedStringKey(kind.key))
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(AzmnColors.primary.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.button))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("services.kind.\(kind.key)")
                    }
                }
            }
        }
    }

    /// Starting a deal needs an account: a signed-out provider is sent to sign-in first.
    private func start(_ type: String, title: String = "") {
        if model.session == nil {
            router.openLogin()
        } else {
            createTitle = title
            createType = type
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            deals = try await model.gateway.deals()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

private struct ServiceStep: View {
    let number: Int
    let key: LocalizedStringKey

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(number)")
                    .font(AzmnCairo.font(size: 16, weight: .bold))
                    .foregroundStyle(AzmnColors.primary)
                Text(key)
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ServiceActionCard: View {
    let glyph: UInt32
    let titleKey: LocalizedStringKey
    let bodyKey: LocalizedStringKey
    let helpKey: String
    let action: () -> Void

    var body: some View {
        AzmnCard {
            HStack(alignment: .top, spacing: AzmnSpacing.sm) {
                Button(action: action) {
                    HStack(alignment: .top, spacing: AzmnSpacing.sm) {
                        AzmnIcons.glyph(glyph, size: 28)
                            .foregroundStyle(AzmnColors.primary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(AzmnColors.primary.opacity(0.1)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(titleKey)
                                .font(AzmnCairo.body(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text(bodyKey)
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                AzmnHelpButton(key: helpKey)
            }
        }
    }
}

private struct ServiceDealRow: View {
    let deal: DealSummaryData

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                HStack {
                    Text(deal.title).font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                    Spacer()
                    AzmnStatusChip(key: dealStatusKey(deal.status, role: deal.role), tone: dealStatusTone(deal.status))
                }
                Text(deal.dealType == "ADVANCE" ? LocalizedStringKey("dealsFilterAdvance") : LocalizedStringKey("dealsFilterService"))
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
                Text(verbatim: deal.ref)
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
                if let total = deal.totalPiastres {
                    Text(AzmnMoney.egp(total)).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                }
            }
        }
    }
}
