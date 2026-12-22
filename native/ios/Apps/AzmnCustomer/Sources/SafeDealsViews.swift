import AzmnCore
import AzmnSessionKit
import SwiftUI

/// SAFE-DEALS (PRODUCT · SERVICE · ADVANCE) for the Customer App.
///
/// One short word per phase for «صفقاتي», the two entry cards on the home page, and the provider's
/// three-step creation sheet. Nothing is decided here: the server owns every rule and every amount —
/// these views only show what it returned and send what the user typed.

/// The one-word phase shown on a deal row. Mirrors `dealPhase` in the web console so both clients say
/// the same thing for the same server status.
enum DealPhase {
    case waitingOther, price, priceOther, payment, review, held, delivered, entitled, settled, dispute, cancelled

    var key: LocalizedStringKey {
        switch self {
        case .waitingOther: return "dealPhaseWaitingOther"
        case .price: return "dealPhasePrice"
        case .priceOther: return "dealPhasePriceOther"
        case .payment: return "dealPhasePayment"
        case .review: return "dealPhasePayment"
        case .held: return "dealPhaseHeld"
        case .delivered: return "dealPhaseDelivered"
        case .entitled: return "dealPhaseEntitled"
        case .settled: return "dealPhaseSettled"
        case .dispute: return "dealPhaseDispute"
        case .cancelled: return "dealPhaseCancelled"
        }
    }

    /// Same mapping as the web (`deal-status.tsx`): the server status decides, the role only re-words it.
    static func of(status: String, role: String) -> DealPhase? {
        switch status {
        case "DRAFT": return .cancelled
        case "INVITED", "SELLER_JOINED", "CHANGE_REQUESTED": return .waitingOther
        case "OFFER_PENDING_BUYER": return role == "BUYER" ? .price : .priceOther
        case "ACCEPTED", "PAYMENT_PENDING": return .payment
        case "PAYMENT_UNDER_REVIEW": return .review
        case "ACTIVE": return .held
        case "DELIVERED", "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING": return .delivered
        case "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE": return .entitled
        case "COMPLETED": return .settled
        case "DISPUTED", "REFUND_PENDING": return .dispute
        case "CANCELLED", "REFUNDED": return .cancelled
        default: return nil
        }
    }
}

/// The two SAFE-DEALS entries on the home page. The tap is handed back to the caller, which decides
/// where the creation flow opens (the router owns navigation).
struct SafeDealsCards: View {
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            Text("safeDealsSectionTitle")
                .font(AzmnCairo.font(size: 18, weight: .heavy))
                .foregroundStyle(AzmnColors.primaryDark)
            HStack(spacing: AzmnSpacing.sm) {
                card(titleKey: "safeDealsServiceTitle", bodyKey: "safeDealsServiceBody", type: "SERVICE")
                card(titleKey: "safeDealsAdvanceTitle", bodyKey: "safeDealsAdvanceBody", type: "ADVANCE")
            }
        }
    }

    private func card(titleKey: LocalizedStringKey, bodyKey: LocalizedStringKey, type: String) -> some View {
        Button { onSelect(type) } label: {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                Text(titleKey)
                    .font(AzmnCairo.font(size: 15, weight: .heavy))
                    .foregroundStyle(AzmnColors.primaryDark)
                    .multilineTextAlignment(.leading)
                Text(bodyKey)
                    .font(AzmnCairo.font(size: 12, weight: .semibold))
                    .foregroundStyle(AzmnColors.textSecondary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .padding(AzmnSpacing.sm)
            .background(RoundedRectangle(cornerRadius: AzmnRadii.card).fill(AzmnColors.surface))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("safeDealsCard-\(type)")
    }
}

/// The provider's creation sheet: three steps (what is needed + role, amount, timing) then the link.
/// The price entered here becomes the offer the other side must accept — nothing is charged here.
struct NewServiceDealView: View {
    @ObservedObject var model: AppModel
    let initialType: String
    /// Handed the share link once the server created the deal.
    let created: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var step = 1
    @State private var type = "SERVICE"
    @State private var title = ""
    @State private var summary = ""
    @State private var price = ""
    @State private var deliveryMethod = ""
    @State private var deliverBy = Calendar.current.date(byAdding: .day, value: 5, to: Date()) ?? Date()
    @State private var handoverPlace = ""
    @State private var fullName = ""
    /// SAFE-DEALS: the governorate is a picker fed by the same endpoint every address screen uses
    /// (`GET /api/v1/governorates`), and the deal cannot be created without one. A guessed id would be wrong data in
    /// every deal, so there is no default here at all.
    @State private var provinces: [GovernorateData] = []
    @State private var provinceId: Int?
    @State private var city = ""
    @State private var street = ""
    @State private var building = ""
    @State private var holderName = ""
    @State private var instapay = ""
    @State private var acceptsTerms = false
    @State private var saving = false
    @State private var failure: String?
    @State private var key = UUID().uuidString

    var body: some View {
        NavigationStack {
            Form {
                if step == 1 {
                    Section("safeDealsStepRequired") {
                        Picker("safeDealsTypeService", selection: $type) {
                            Text("safeDealsTypeService").tag("SERVICE")
                            Text("safeDealsTypeAdvance").tag("ADVANCE")
                        }
                        TextField("safeDealsFieldTitle", text: $title)
                        TextField("safeDealsFieldDescription", text: $summary, axis: .vertical)
                    }
                } else if step == 2 {
                    Section("safeDealsStepAmount") {
                        TextField("safeDealsFieldPrice", text: $price).keyboardType(.decimalPad)
                    }
                } else {
                    Section("safeDealsStepTiming") {
                        TextField("safeDealsFieldDeliveryMethod", text: $deliveryMethod)
                        DatePicker("safeDealsFieldDeliverBy", selection: $deliverBy, displayedComponents: [.date, .hourAndMinute])
                        if type == "ADVANCE" { TextField("safeDealsFieldGovernorate", text: $handoverPlace) }
                    }
                    Section {
                        TextField("safeDealsFieldFullName", text: $fullName)
                        if provinces.isEmpty {
                            AzmnSpinner()
                        } else {
                            Picker("safeDealsFieldGovernorate", selection: $provinceId) {
                                Text("fieldRequired").tag(Int?.none)
                                ForEach(provinces) { province in
                                    Text(province.nameAr).tag(Int?.some(province.id))
                                }
                            }
                        }
                        TextField("safeDealsFieldCity", text: $city)
                        TextField("safeDealsFieldStreet", text: $street)
                        TextField("safeDealsFieldBuilding", text: $building)
                        TextField("safeDealsFieldPayoutHolder", text: $holderName)
                        TextField("safeDealsFieldInstapay", text: $instapay)
                            .textInputAutocapitalization(.never)
                    }
                    Section {
                        Toggle("safeDealsTermsAccept", isOn: $acceptsTerms)
                    }
                }
                if let failure {
                    Section { Text(LocalizedStringKey(failure)).foregroundStyle(.red) }
                }
            }
            .navigationTitle("safeDealsCreateTitle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if step < 3 {
                        Button("next") { step += 1 }.disabled(title.isEmpty || summary.isEmpty || price.isEmpty)
                    } else {
                        Button("safeDealsSubmit") { Task { await submit() } }
                            .disabled(saving || !acceptsTerms || deliveryMethod.isEmpty || fullName.isEmpty || provinceId == nil)
                    }
                }
            }
            .onAppear { type = initialType }
            .task {
                provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
            }
        }
    }

    private func submit() async {
        // No fallback: the button is only live with a governorate picked, and the value sent is the one chosen.
        guard let governorateId = provinceId else {
            failure = "validation"
            return
        }
        saving = true
        failure = nil
        do {
            let result = try await model.gateway.createProviderDeal(
                dealType: type,
                title: title.trimmingCharacters(in: .whitespaces),
                description: summary.trimmingCharacters(in: .whitespaces),
                unitPrice: price.trimmingCharacters(in: .whitespaces),
                deliveryMethod: deliveryMethod.trimmingCharacters(in: .whitespaces),
                processingDays: 0,
                deliveryMinDays: 1,
                deliveryMaxDays: 3,
                deliverBy: deliverBy,
                handoverPlace: handoverPlace.trimmingCharacters(in: .whitespaces),
                inspectionDays: 2,
                fullName: fullName.trimmingCharacters(in: .whitespaces),
                contactEmail: "",
                governorateId: governorateId,
                city: city.trimmingCharacters(in: .whitespaces),
                street: street.trimmingCharacters(in: .whitespaces),
                building: building.trimmingCharacters(in: .whitespaces),
                payoutType: "INSTAPAY",
                holderName: holderName.trimmingCharacters(in: .whitespaces),
                instapayAddress: instapay.trimmingCharacters(in: .whitespaces),
                idempotencyKey: key
            )
            created(result.inviteLink)
            dismiss()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        saving = false
    }
}
