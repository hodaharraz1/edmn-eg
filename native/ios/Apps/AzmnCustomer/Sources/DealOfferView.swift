import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The seller's offer: price, shipping fee, delivery time, defects and the return policy, and on the first offer the name,
/// the pickup address and the payout account EDMN verifies before it pays anything.
///
/// The fields, their order and their defaults are the Flutter form's, so both apps ask a seller for the same thing and send
/// the same body. Nothing is computed here: the server decides what the offer means and what the buyer sees.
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
                        ProgressView()
                    } else {
                        ForEach(provinces) { province in
                            Button {
                                provinceId = province.id
                            } label: {
                                Text(province.nameAr)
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
                AzmnField(key: "dealUnitPriceHint", text: $unitPrice, keyboard: .decimalPad)
                AzmnField(key: "shippingFee", text: $shippingFee, keyboard: .decimalPad)
                AzmnField(key: "dealDeliveryHint", text: $deliveryMethod)
                HStack(spacing: AzmnSpacing.xs) {
                    AzmnField(key: "etaMin", text: $minDays, keyboard: .numberPad)
                    AzmnField(key: "etaMax", text: $maxDays, keyboard: .numberPad)
                }
                AzmnField(key: "defects", text: $defects)
                Toggle(isOn: $acceptsReturns) {
                    Text("acceptsReturns").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textPrimary)
                }
                if acceptsReturns {
                    AzmnField(key: "returnDaysHint", text: $returnDays, keyboard: .numberPad)
                }
                Text("dealTermsAccept").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "sendOffer", loading: saving) {
                    Task { await send() }
                }
                AzmnSecondaryButton(key: "cancel") { dismiss() }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("makeOffer")
        .task {
            guard first else { return }
            provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
        }
    }

    private func send() async {
        guard !saving else { return }
        saving = true
        failure = nil
        let days = Int(minDays.trimmingCharacters(in: .whitespaces)) ?? 1
        let maxDaysValue = Int(maxDays.trimmingCharacters(in: .whitespaces)) ?? 3
        let window = acceptsReturns ? (Int(returnDays.trimmingCharacters(in: .whitespaces)) ?? 7) : nil
        do {
            _ = try await model.gateway.submitDealOffer(
                dealId: dealId,
                fullName: first ? fullName.trimmingCharacters(in: .whitespaces) : nil,
                governorateId: first ? (provinceId ?? 1) : nil,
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
