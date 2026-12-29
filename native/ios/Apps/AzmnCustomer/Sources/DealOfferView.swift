import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The seller's offer: price, shipping fee, delivery time, defects and the return policy, and on the first offer the name,
/// the pickup address and the payout account EDMN verifies before it pays anything.
///
/// The fields, their order and their defaults are the Flutter form's, so both apps ask a seller for the same thing and send
/// the same body. Nothing is computed here: the server decides what the offer means and what the buyer sees.
/// The line under a number field. One message per problem, so no form invents its own wording.
func numberProblemKey(_ problem: AzmnNumberProblem) -> LocalizedStringKey {
    switch problem {
    case .empty, .notANumber: return "numberRequired"
    case .tooSmall: return "numberNotPositive"
    case .rangeInverted: return "daysRangeInvalid"
    }
}

struct DealOfferView: View {
    @ObservedObject var model: AppModel
    let dealId: UUID
    /// The first offer also carries who the seller is and where the goods ship from; later offers only re-price.
    let first: Bool
    /// Called once the server accepted the offer, so the deal screen re-reads it and the sheet closes.
    let done: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var provinces: [GovernorateData] = []
    @State private var provinceId: Int?
    @State private var fullName = ""
    @State private var city = ""
    @State private var street = ""
    @State private var building = ""
    @State private var holderName = ""
    @State private var instapay = ""
    @State private var unitPrice = ""
    @State private var shippingFee = "0"
    @State private var deliveryMethod = ""
    @State private var minDays = "1"
    @State private var maxDays = "3"
    @State private var defects = ""
    @State private var acceptsReturns = false
    @State private var returnDays = ""
    @State private var saving = false
    @State private var failure: String?
    // One key for this offer: a retry after a lost response must not send the same terms twice.
    @State private var offerIntent = IdempotencyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if first {
                    AzmnField(key: "fullNameHint", text: $fullName)
                    AzmnSectionHeader(key: "governorate")
                    if provinces.isEmpty {
                        AzmnSpinner()
                    } else {
                        ForEach(provinces) { province in
                            Button {
                                provinceId = province.id
                            } label: {
                                Text(verbatim: province.displayName)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.textPrimary)
                                    .padding(AzmnSpacing.sm)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(province.id == provinceId ? AzmnColors.primaryLight : AzmnColors.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    AzmnField(key: "cityHint", text: $city)
                    AzmnField(key: "streetHint", text: $street)
                    AzmnField(key: "buildingHint", text: $building)
                    AzmnField(key: "holderName", text: $holderName)
                    AzmnField(key: "destInstapayAddress", text: $instapay)
                }
                AzmnField(
                    key: "dealUnitPriceHint",
                    text: $unitPrice,
                    isError: unitPriceProblem != nil,
                    supporting: unitPriceProblem.map(numberProblemKey),
                    keyboard: .decimalPad
                )
                AzmnField(
                    key: "shippingFee",
                    text: $shippingFee,
                    isError: shippingProblem != nil,
                    supporting: shippingProblem.map(numberProblemKey),
                    keyboard: .decimalPad
                )
                AzmnField(key: "dealDeliveryHint", text: $deliveryMethod)
                HStack(spacing: AzmnSpacing.xs) {
                    AzmnField(
                        key: "etaMin",
                        text: $minDays,
                        isError: minProblem != nil,
                        supporting: minProblem.map(numberProblemKey),
                        keyboard: .numberPad
                    )
                    AzmnField(
                        key: "etaMax",
                        text: $maxDays,
                        isError: maxProblem != nil,
                        supporting: maxProblem.map(numberProblemKey),
                        keyboard: .numberPad
                    )
                }
                AzmnField(key: "defects", text: $defects)
                Toggle(isOn: $acceptsReturns) {
                    Text("acceptsReturns").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textPrimary)
                }
                if acceptsReturns {
                    AzmnField(
                        key: "returnDaysHint",
                        text: $returnDays,
                        isError: returnProblem != nil,
                        supporting: returnProblem.map(numberProblemKey),
                        keyboard: .numberPad
                    )
                }
                Text("dealTermsAccept").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "sendOffer", loading: saving, enabled: !blocked) {
                    Task { await send() }
                }
                AzmnSecondaryButton(key: "cancel") { dismiss() }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .azmnScreen("makeOffer")
        .task {
            guard first else { return }
            provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
        }
    }

    /// NUMBER-FIELDS-01: what the seller typed decides whether the offer can be sent. Nothing below turns an unusable
    /// field into a default; the message sits under the field and the button stays off.
    private var minProblem: AzmnNumberProblem? {
        AzmnNumbers.daysRangeProblem(min: minDays, max: maxDays) == .rangeInverted
            ? .rangeInverted : AzmnNumbers.wholeNumberProblem(minDays)
    }

    private var maxProblem: AzmnNumberProblem? {
        AzmnNumbers.daysRangeProblem(min: minDays, max: maxDays) == .rangeInverted
            ? .rangeInverted : AzmnNumbers.wholeNumberProblem(maxDays)
    }

    private var returnProblem: AzmnNumberProblem? {
        acceptsReturns ? AzmnNumbers.wholeNumberProblem(returnDays) : nil
    }

    private var unitPriceProblem: AzmnNumberProblem? {
        unitPrice.trimmingCharacters(in: .whitespaces).isEmpty
            ? nil : AzmnNumbers.amountProblem(unitPrice, allowZero: false)
    }

    private var shippingProblem: AzmnNumberProblem? {
        AzmnNumbers.amountProblem(shippingFee)
    }

    private var blocked: Bool {
        minProblem != nil || maxProblem != nil || returnProblem != nil
            || unitPriceProblem != nil || shippingProblem != nil
    }

    private func send() async {
        guard !saving, !blocked else { return }
        // After the guard, never before it: a return with `saving` already true would spin the button for good.
        saving = true
        failure = nil
        // Read once, and only when every field is usable; there is no fallback value behind any of them.
        guard let days = Int(minDays.trimmingCharacters(in: .whitespaces)),
              let maxDaysValue = Int(maxDays.trimmingCharacters(in: .whitespaces)),
              !acceptsReturns || Int(returnDays.trimmingCharacters(in: .whitespaces)) != nil,
              // SAFE-DEALS: the first offer carries the seller's address, so a governorate must be picked. There is no
              // fallback id here either: a guessed governorate is wrong data on a real deal.
              !first || provinceId != nil
        else { return }
        let window = acceptsReturns ? Int(returnDays.trimmingCharacters(in: .whitespaces)) : nil
        do {
            _ = try await model.gateway.submitDealOffer(
                dealId: dealId,
                fullName: first ? fullName.trimmingCharacters(in: .whitespaces) : nil,
                governorateId: first ? provinceId : nil,
                city: city.trimmingCharacters(in: .whitespaces),
                street: street.trimmingCharacters(in: .whitespaces),
                building: building.trimmingCharacters(in: .whitespaces),
                payoutHolderName: first ? holderName.trimmingCharacters(in: .whitespaces) : nil,
                payoutInstapayAddress: first ? instapay.trimmingCharacters(in: .whitespaces) : nil,
                unitPrice: unitPrice.trimmingCharacters(in: .whitespaces),
                shippingFee: shippingFee.trimmingCharacters(in: .whitespaces).isEmpty ? "0" : shippingFee.trimmingCharacters(in: .whitespaces),
                deliveryMethod: deliveryMethod.trimmingCharacters(in: .whitespaces),
                deliveryMinDays: days,
                deliveryMaxDays: maxDaysValue,
                defects: defects.trimmingCharacters(in: .whitespaces),
                returnWindowDays: window,
                idempotencyKey: offerIntent.key
            )
            offerIntent.onSuccess()
            done()
            dismiss()
        } catch let failureCode as AuthFailure {
            offerIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            offerIntent.onFailure(code: nil)
            failure = "network"
        }
        saving = false
    }
}
