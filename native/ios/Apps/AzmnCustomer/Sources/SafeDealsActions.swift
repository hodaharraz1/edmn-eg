import AzmnCore
import AzmnSessionKit
import SwiftUI

/// SAFE-DEALS: the actions the deal page adds on top of the product flow — the provider declaring a service
/// delivered with proof, the buyer saying it never arrived, the report with its five reasons — plus the price
/// acceptance screen a provider's link lands on and the «+» sheet that starts one of the three deals.
///
/// Nothing is decided here. Every rule (who may declare, when, with how much proof, when the money moves) is the
/// server's; these screens send what the user typed and then let the deal page re-read the deal.

// MARK: - The provider declares the service delivered

/// «سلّمت»: a SERVICE/ADVANCE deal has no hand-over code, so the provider's written, evidenced declaration is the
/// delivery. The server wants a note of at least three characters and at least one proof for these two types, and it
/// refuses an ADVANCE declaration before the agreed hand-over moment — which this screen also greys out.
struct DealDeliverySheet: View {
    @ObservedObject var model: AppModel
    let deal: DealData
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var proofs: [PickedFile] = []
    @State private var busy = false
    @State private var failure: String?
    @State private var intent = IdempotencyIntent()

    /// The agreed moment has not come yet: an ADVANCE deal cannot be declared delivered before it.
    private var lockedUntil: Date? {
        guard deal.dealType == "ADVANCE", let at = deal.handoverAt, at > Date() else { return nil }
        return at
    }

    private var valid: Bool {
        note.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 && !proofs.isEmpty && lockedUntil == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    Text("dealDeclareDeliveryBody")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                    if let lockedUntil {
                        AzmnNoticeBox(
                            tone: .warning,
                            content: Text(String(format: String(localized: "dealAdvanceLockedAt"), AzmnDate.date(lockedUntil)))
                        )
                    }
                    AzmnField(key: "dealDeliverNoteHint", text: $note)
                    if !proofs.isEmpty {
                        AzmnKeyValue(name: String(localized: "dealProofsAdded"), value: String(proofs.count))
                        AzmnSecondaryButton(key: "dealClearProofs") { proofs = [] }
                    }
                    // Five is the server's cap on one declaration.
                    if proofs.count < 5 {
                        AzmnSecondaryButton(key: "dealAddProof") {
                            FilePicking.shared.gallery { picked in proofs.append(picked) }
                        }
                        AzmnSecondaryButton(key: "addEvidenceFile") {
                            FilePicking.shared.pickFile(allowPdf: false) { picked in proofs.append(picked) }
                        }
                    }
                    if let failure {
                        AzmnNotice(key: problemKey(failure), tone: .danger)
                    }
                    AzmnPrimaryButton(key: "dealDeclareDelivery", loading: busy, enabled: valid) { submit() }
                }
                .padding(AzmnSpacing.screen)
            }
            .background(AzmnColors.background)
            .navigationTitle("dealDeclareDeliveryTitle")
        }
    }

    private func submit() {
        busy = true
        failure = nil
        Task {
            do {
                _ = try await model.gateway.markDealShipped(
                    dealId: deal.id,
                    note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                    proofs: proofs,
                    idempotencyKey: intent.key
                )
                intent.onSuccess()
                busy = false
                dismiss()
                onDone()
            } catch let refused as AuthFailure {
                let code = AppModel.problemCode(refused)
                intent.onFailure(code: code)
                failure = code
                busy = false
            } catch {
                intent.onFailure(code: nil)
                failure = "network"
                busy = false
            }
        }
    }
}

// MARK: - The report with five reasons

/// «بلّغ»: a complaint record beside the deal, with one of the five reasons the server accepts. It never moves money
/// and never holds the deal by itself, which the body says in as many words.
struct DealReportSheet: View {
    @ObservedObject var model: AppModel
    let dealId: UUID
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var note = ""
    @State private var busy = false
    @State private var sent = false
    @State private var failure: String?
    @State private var intent = IdempotencyIntent()

    private static let reasons = ["NOT_AS_DESCRIBED", "NO_DELIVERY", "ABUSE", "FRAUD", "OTHER"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    Text("dealReportBody")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                    AzmnSectionHeader(key: "chooseReason")
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        ForEach(Self.reasons, id: \.self) { code in
                            Button {
                                reason = code
                            } label: {
                                Text(dealReportReasonKey(code))
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .padding(.horizontal, AzmnSpacing.sm)
                                    .padding(.vertical, AzmnSpacing.xxs)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(reason == code ? AzmnColors.onPrimary : AzmnColors.textPrimary)
                                    .background(reason == code ? AzmnColors.primary : AzmnColors.subtle)
                                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    AzmnField(key: "reportNoteHint", text: $note)
                    if sent {
                        AzmnNotice(key: "reportSent", tone: .success)
                        AzmnPrimaryButton(key: "done") { dismiss() }
                    } else {
                        if let failure {
                            AzmnNotice(key: problemKey(failure), tone: .danger)
                        }
                        AzmnPrimaryButton(key: "sendReport", loading: busy, enabled: !reason.isEmpty) { submit() }
                    }
                }
                .padding(AzmnSpacing.screen)
            }
            .background(AzmnColors.background)
            .navigationTitle("dealReportTitle")
        }
    }

    private func submit() {
        busy = true
        failure = nil
        Task {
            do {
                _ = try await model.gateway.reportDeal(
                    dealId: dealId,
                    reason: reason,
                    note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                    idempotencyKey: intent.key
                )
                intent.onSuccess()
                busy = false
                sent = true
                onDone()
            } catch let refused as AuthFailure {
                let code = AppModel.problemCode(refused)
                intent.onFailure(code: code)
                failure = code
                busy = false
            } catch {
                intent.onFailure(code: nil)
                failure = "network"
                busy = false
            }
        }
    }
}

/// The five report reasons, worded for the buyer who reads them.
func dealReportReasonKey(_ code: String) -> LocalizedStringKey {
    switch code.uppercased() {
    case "NOT_AS_DESCRIBED": return "dealReportReasonNOT_AS_DESCRIBED"
    case "NO_DELIVERY": return "dealReportReasonNO_DELIVERY"
    case "ABUSE": return "dealReportReasonABUSE"
    case "FRAUD": return "dealReportReasonFRAUD"
    default: return "dealReportReasonOTHER"
    }
}

// MARK: - The price acceptance a provider's link lands on

/// A provider's link opens a deal whose price the provider set. The buyer is bound in by the claim, and the price is
/// theirs to accept or turn down before any payment exists: the server's `RESPOND_TO_OFFER` at the terms version the
/// deal carries. The amount shown is the server's, never one this screen computed.
struct DealPriceView: View {
    @ObservedObject var model: AppModel
    let deal: DealData
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var failure: String?
    @State private var acceptIntent = IdempotencyIntent()
    @State private var rejectIntent = IdempotencyIntent()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    AzmnSectionHeader(key: "dealPriceTitle")
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(deal.title)
                                .font(AzmnCairo.title3(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            if let description = deal.description, !description.isEmpty {
                                Text(description)
                                    .font(AzmnCairo.body)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            AzmnKeyValue(
                                name: String(localized: "dealBuyerPays"),
                                value: AzmnMoney.egp(deal.money.buyerPaysPiastres ?? 0)
                            )
                            if let deadline = deal.deliveryDeadline {
                                AzmnKeyValue(name: String(localized: "dealDeadlineHint"), value: AzmnDate.date(deadline))
                            }
                        }
                    }
                    Text("dealPriceBody")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                    if let failure {
                        AzmnNotice(key: problemKey(failure), tone: .danger)
                    }
                    if let version = deal.terms.currentVersion {
                        AzmnPrimaryButton(key: "acceptOffer", loading: busy) {
                            answer(version: version, decision: "ACCEPT", intent: acceptIntent)
                        }
                        AzmnSecondaryButton(key: "rejectOffer") {
                            answer(version: version, decision: "REJECT", intent: rejectIntent)
                        }
                    } else {
                        AzmnNotice(key: "dealPriceMissing", tone: .warning)
                        AzmnPrimaryButton(key: "done") { dismiss() }
                    }
                }
                .padding(AzmnSpacing.screen)
            }
            .background(AzmnColors.background)
            .navigationTitle("protectedDeal")
        }
    }

    private func answer(version: Int, decision: String, intent: IdempotencyIntent) {
        busy = true
        failure = nil
        Task {
            do {
                _ = try await model.gateway.respondDealOffer(
                    dealId: deal.id,
                    version: version,
                    decision: decision,
                    idempotencyKey: intent.key
                )
                intent.onSuccess()
                busy = false
                dismiss()
                onDone()
            } catch let refused as AuthFailure {
                let code = AppModel.problemCode(refused)
                intent.onFailure(code: code)
                failure = code
                busy = false
            } catch {
                intent.onFailure(code: nil)
                failure = "network"
                busy = false
            }
        }
    }
}

// MARK: - The «+» sheet

/// The three ways to start a protected deal, offered by the floating bar's «+». It is a chooser only: each option hands
/// its screen name back to the shell, which owns navigation.
struct DealCreateSheet: View {
    /// The caller closes this sheet and opens the chosen screen, so the two presentations never overlap.
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            AzmnSectionHeader(key: "addDealTitle")
            AzmnPrimaryButton(key: "addDealNewProduct") { pick("product") }
            AzmnPrimaryButton(key: "addDealService") { pick("service") }
            AzmnSecondaryButton(key: "addDealJoin") { pick("join") }
            Spacer(minLength: 0)
        }
        .padding(AzmnSpacing.screen)
        .presentationDetents([.height(300)])
    }

    private func pick(_ screen: String) {
        onPick(screen)
    }
}
