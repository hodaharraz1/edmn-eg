import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The store's promotions: the coupons it has, each one pausable and resumable, and the flash deals it submitted with the
/// server's decision. Creating a coupon or a deal needs a start and an end date, and the date picker is not in this
/// package, so those two forms are not drawn rather than sending a discount with no window.
struct SellerPromotionsView: View {
    @ObservedObject var model: AppModel

    @State private var coupons: [SellerCouponData]?
    @State private var deals: [SellerFlashDealData] = []
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busyId: String?

    var body: some View {
        Group {
            if let failure, coupons == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let coupons {
                content(coupons)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("sellerPromotions")
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ coupons: [SellerCouponData]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                // `seller_promotions_screens.dart:53` passes `Icons.local_offer_outlined`.
                AzmnSectionHeader(key: "myCoupons", icon: AzmnIcons.localOfferOutlined)
                if coupons.isEmpty {
                    Text("noCouponsYet")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                ForEach(coupons) { coupon in
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(coupon.code)
                                    .font(AzmnCairo.title3(.bold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                AzmnStatusChip(key: couponStatusText(coupon.status), tone: .info)
                            }
                            AzmnKeyValue(name: String(localized: "couponType"), value: couponTypeWord(coupon))
                            AzmnKeyValue(name: String(localized: "minOrderLabel"), value: AzmnMoney.egp(coupon.minOrderPiastres))
                            Text(AzmnDate.date(coupon.startsAt) + " - " + AzmnDate.date(coupon.endsAt))
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            AzmnPrimaryButton(
                                key: coupon.status == "PAUSED" ? "resumeLabel" : "pauseLabel",
                                loading: busyId == coupon.id,
                                enabled: busyId == nil && (coupon.status == "PAUSED" || coupon.status == "ACTIVE")
                            ) {
                                Task { await pause(coupon) }
                            }
                        }
                    }
                }

                // `seller_promotions_screens.dart:62` passes `Icons.bolt_outlined`.
                AzmnSectionHeader(key: "flashDeal", icon: AzmnIcons.boltOutlined)
                AzmnNotice(key: "flashReviewNote", tone: .info)
                if deals.isEmpty {
                    Text("noFlashDealsYet")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                ForEach(deals) { deal in
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(deal.productTitleAr)
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                AzmnStatusChip(key: flashStatusText(deal.status), tone: flashStatusTone(deal.status))
                            }
                            AzmnKeyValue(name: String(localized: "dealPrice"), value: AzmnMoney.egp(deal.dealPricePiastres))
                            AzmnKeyValue(
                                name: String(localized: "dealQuantity"),
                                value: String(deal.quantitySold) + " / " + String(deal.quantityTotal)
                            )
                            if let note = deal.decisionNote {
                                Text(note)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.warning)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        failure = nil
        do {
            coupons = try await model.gateway.sellerCoupons()
            deals = try await model.gateway.sellerFlashDeals()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func pause(_ coupon: SellerCouponData) async {
        guard let id = UUID(uuidString: coupon.id) else { return }
        busyId = coupon.id
        notice = nil
        do {
            try await model.gateway.setSellerCouponPaused(id, paused: coupon.status != "PAUSED")
            coupons = try await model.gateway.sellerCoupons()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = problemKey(Problem.code(error))
        }
        busyId = nil
    }
}

/// The store's orders as CSV. The endpoint answers with the document's text, so the screen shows it as it arrived; writing
/// a file is the document layer's job and it is not in this package.
struct SellerCsvView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.exportSellerOrdersCsv() }) { csv in
            ScrollView {
                AzmnCard {
                    Text(csv)
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, AzmnSpacing.screen)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("dashCsv")
    }
}

/// A coupon's kind, in the words the buyer reads. The three words are the server's enum.
private func couponTypeWord(_ coupon: SellerCouponData) -> String {
    switch coupon.type {
    case "PERCENT":
        return coupon.percentBps.map { String($0 / 100) + "%" } ?? String(localized: "couponType")
    case "FIXED":
        return AzmnMoney.egp(coupon.fixedPiastres)
    default:
        return String(localized: "couponType")
    }
}
