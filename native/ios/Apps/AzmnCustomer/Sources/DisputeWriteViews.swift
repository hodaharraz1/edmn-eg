import AzmnCore
import AzmnSessionKit
import SwiftUI

/// Opening a dispute on one seller order. The reason list is the server's own vocabulary and the description has a floor
/// the contract sets (20 characters), so the button stays dead until the server would take the request. The claimed
/// amount is optional and typed in pounds, then sent in piastres.
struct OpenDisputeView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let sellerOrderId: String

    /// The dispute reason codes, in the order the contract lists them.
    private static let reasons = [
        "NOT_RECEIVED",
        "NOT_AS_DESCRIBED",
        "DAMAGED",
        "DEFECTIVE",
        "WRONG_ITEM",
        "COUNTERFEIT",
        "SELLER_UNRESPONSIVE",
        "OTHER",
    ]

    @State private var reason: String?
    @State private var text = ""
    @State private var claim = ""
    @State private var saving = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var intent = IdempotencyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AzmnNotice(key: "disputeTryFirst", tone: .info)
                AzmnNotice(key: "disputeFreezeNote", tone: .warning)
                AzmnSectionHeader(key: "disputeReasonTitle")
                ForEach(Self.reasons, id: \.self) { code in
                    Button {
                        reason = code
                    } label: {
                        AzmnCard {
                            HStack {
                                Text(returnReasonLabel(code))
                                    .font(AzmnCairo.body(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                if reason == code {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(AzmnColors.primary)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                AzmnField(
                    key: "disputeDescriptionHint",
                    text: $text,
                    isError: !text.isEmpty && trimmedCount < 20,
                    supporting: !text.isEmpty && trimmedCount < 20 ? "describeMore20" : nil
                )
                AzmnField(key: "disputeClaimHint", text: $claim, keyboard: .numberPad)
                if let notice {
                    AzmnNotice(key: notice, tone: .warning)
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "openDispute", loading: saving, enabled: canSend) {
                    Task { await send() }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("openDispute")
    }

    private var trimmedCount: Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    private var canSend: Bool { !saving && reason != nil && trimmedCount >= 20 }

    private func send() async {
        guard let reason else {
            notice = "chooseReason"
            return
        }
        guard trimmedCount >= 20 else {
            notice = "describeMore20"
            return
        }
        guard let orderId = try? routeUUID(sellerOrderId) else {
            failure = "validation"
            return
        }
        saving = true
        failure = nil
        notice = nil
        do {
            let created = try await model.gateway.openDispute(
                sellerOrderId: orderId,
                dealId: nil,
                reasonCode: reason,
                description: text.trimmingCharacters(in: .whitespacesAndNewlines),
                claimedAmountPiastres: piastres(claim),
                idempotencyKey: intent.key
            )
            intent.onSuccess()
            router.push(.feature(
                feature: "disputes",
                screen: "detail",
                args: ["disputeId": created.id.uuidString]
            ))
        } catch let code as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        } catch {
            intent.onFailure(code: nil)
            failure = "network"
        }
        saving = false
    }

    /// Pounds typed by the buyer to the piastres the contract carries, and nil for an empty box.
    private func piastres(_ typed: String) -> Int? {
        let cleaned = typed.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty, let value = Double(cleaned), value > 0 else { return nil }
        return Int((value * 100).rounded())
    }
}
