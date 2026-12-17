import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The store's own settings: what the buyer reads, how long the store takes to hand an order over, and the return policy.
/// The values start from the server's answer and are written back whole, because the endpoint replaces the settings.
struct StoreSettingsView: View {
    @ObservedObject var model: AppModel

    @State private var settings: SellerStoreSettingsData?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    var body: some View {
        Group {
            if let failure, settings == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let settings {
                StoreSettingsForm(settings: settings, busy: busy, notice: notice) { draft in
                    Task { await save(draft) }
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("storeSettings")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            settings = try await model.gateway.storeSettings()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func save(_ draft: SellerStoreSettingsDraft) async {
        busy = true
        notice = nil
        do {
            settings = try await model.gateway.saveStoreSettings(draft)
            notice = "saved"
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

private struct StoreSettingsForm: View {
    let settings: SellerStoreSettingsData
    let busy: Bool
    let notice: LocalizedStringKey?
    let onSave: (SellerStoreSettingsDraft) -> Void

    @State private var name = ""
    @State private var address = ""
    @State private var description = ""
    @State private var phone = ""
    @State private var days = ""
    @State private var voluntary = false
    @State private var voluntaryDays = ""
    @State private var threshold = ""
    @State private var payer = "BY_REASON"

    private static let payers = ["SELLER", "BUYER", "BY_REASON"]

    // NUMBER-FIELDS-01: a number that is not usable shows under its field and keeps the save button off. The threshold may be
    // left blank (no free shipping); the processing days may not.
    private var daysProblem: AzmnNumberProblem? {
        // Required by the server (0 to 30), so an empty box is a problem, not "not set"; 0 means it ships the same day.
        AzmnNumbers.wholeNumberProblem(days, minimum: 0)
    }

    private var thresholdProblem: AzmnNumberProblem? {
        threshold.trimmingCharacters(in: .whitespaces).isEmpty ? nil : AzmnNumbers.amountProblem(threshold)
    }

    private var voluntaryDaysProblem: AzmnNumberProblem? {
        voluntary ? AzmnNumbers.wholeNumberProblem(voluntaryDays) : nil
    }

    private var numbersBlocked: Bool {
        daysProblem != nil || thresholdProblem != nil || voluntaryDaysProblem != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        AzmnSectionHeader(key: "storeDetails")
                        AzmnField(key: "storeName", text: $name)
                        AzmnField(key: "storeDescription", text: $description)
                        AzmnField(key: "phoneOnlyHint", text: $phone, keyboard: .phonePad)
                        AzmnField(key: "shippingAddress", text: $address)
                    }
                }

                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        AzmnSectionHeader(key: "shippingRates")
                        AzmnField(
                            key: "processingDaysHint",
                            text: $days,
                            isError: daysProblem != nil,
                            supporting: daysProblem.map(numberProblemKey),
                            keyboard: .numberPad
                        )
                        AzmnField(
                            key: "freeShipping",
                            text: $threshold,
                            isError: thresholdProblem != nil,
                            supporting: thresholdProblem.map(numberProblemKey),
                            keyboard: .numberPad
                        )
                    }
                }

                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        AzmnSectionHeader(key: "returnsPolicy")
                        SellerToggleRow(key: "productReturnStoreDefault", on: $voluntary)
                        if voluntary {
                            AzmnField(
                                key: "returnDaysHint",
                                text: $voluntaryDays,
                                isError: voluntaryDaysProblem != nil,
                                supporting: voluntaryDaysProblem.map(numberProblemKey),
                                keyboard: .numberPad
                            )
                        }
                        HStack(spacing: AzmnSpacing.sm) {
                            ForEach(Self.payers, id: \.self) { option in
                                Button { payer = option } label: {
                                    Text(payerKey(option))
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(payer == option ? AzmnColors.primary : AzmnColors.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                AzmnPrimaryButton(
                    key: "save",
                    loading: busy,
                    enabled: !busy && !numbersBlocked
                        && name.trimmingCharacters(in: .whitespaces).count >= 3
                        && address.trimmingCharacters(in: .whitespaces).count >= 5
                ) {
                    guard let processingDays = Int(azmnLatinDigits(days).trimmingCharacters(in: .whitespaces)) else { return }
                    onSave(SellerStoreSettingsDraft(
                        name: name.trimmingCharacters(in: .whitespaces),
                        description: description.trimmingCharacters(in: .whitespaces),
                        returnAddress: address.trimmingCharacters(in: .whitespaces),
                        supportPhone: phone.trimmingCharacters(in: .whitespaces),
                        acceptsVoluntaryReturns: voluntary,
                        voluntaryReturnDays: Int(voluntaryDays),
                        returnConditions: settings.returnConditions,
                        returnConditionKeys: settings.returnConditionKeys,
                        returnShippingPayer: payer,
                        shippingPolicy: settings.shippingPolicy,
                        defaultProcessingDays: processingDays,
                        freeShippingThresholdPiastres: Int(threshold).map { $0 * 100 }
                    ))
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
        .onAppear {
            name = settings.name
            address = settings.returnAddress ?? ""
            description = settings.description ?? ""
            phone = settings.supportPhone ?? ""
            days = settings.defaultProcessingDays.map(String.init) ?? ""
            voluntary = settings.acceptsVoluntaryReturns
            voluntaryDays = settings.voluntaryReturnDays.map(String.init) ?? ""
            threshold = settings.freeShippingThresholdPiastres.map { String($0 / 100) } ?? ""
            payer = Self.payers.contains(settings.returnShippingPayer ?? "") ? (settings.returnShippingPayer ?? "BY_REASON") : "BY_REASON"
        }
    }
}

/// Who pays the return's shipping, in the words the buyer reads. The three words are the server's enum.
private func payerKey(_ payer: String) -> LocalizedStringKey {
    switch payer {
    case "SELLER": return "returnShipSellerPays"
    case "BUYER": return "returnShipBuyerPays"
    default: return "returnShipByReason"
    }
}

/// A switch row: the words on the left and a tick on the right. The shared checkbox is not in the iOS design layer, so the
/// rows that need one carry their own.
struct SellerToggleRow: View {
    let key: LocalizedStringKey
    @Binding var on: Bool

    var body: some View {
        Button { on.toggle() } label: {
            HStack(alignment: .top, spacing: AzmnSpacing.xs) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .foregroundStyle(on ? AzmnColors.primary : AzmnColors.textSecondary)
                Text(key)
                    .font(AzmnCairo.subheadline)
                    .foregroundStyle(AzmnColors.textPrimary)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The governorates the store ships to. Switch a row on, put the fee in whole pounds and the delivery window in days, then
/// save the whole table at once - the endpoint replaces it.
/// What a row's three fields hold while they are being typed. The row itself only takes a value that parses.
extension ShippingRowData {
    /// The row with one number changed, the other two untouched. The form writes one field at a time, and rebuilding the
    /// whole row by hand is how a field gets dropped.
    func with(
        enabled: Bool? = nil,
        feePiastres: Int? = nil,
        etaMinDays: Int? = nil,
        etaMaxDays: Int? = nil
    ) -> ShippingRowData {
        ShippingRowData(
            governorateId: governorateId,
            enabled: enabled ?? self.enabled,
            feePiastres: feePiastres ?? self.feePiastres,
            etaMinDays: etaMinDays ?? self.etaMinDays,
            etaMaxDays: etaMaxDays ?? self.etaMaxDays
        )
    }
}

private struct ShippingDraft {
    var fee: String
    var minDays: String
    var maxDays: String
}

struct ShippingRatesView: View {
    @ObservedObject var model: AppModel

    @State private var rows: [ShippingRowData] = []
    @State private var provinces: [GovernorateData] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    // NUMBER-FIELDS-01: the box keeps what the seller typed even when it is not a number yet. Before this, clearing a
    // field wrote 0 into the row and redrew it as "0", so the seller could not empty it and was never told why.
    @State private var drafts: [Int: ShippingDraft] = [:]

    private func draft(_ row: ShippingRowData) -> ShippingDraft {
        drafts[row.governorateId] ?? ShippingDraft(
            fee: String(row.feePiastres / 100),
            minDays: String(row.etaMinDays),
            maxDays: String(row.etaMaxDays)
        )
    }

    private var shippingProblem: AzmnNumberProblem? {
        AzmnNumbers.shippingProblem(rows.map { row in
            let current = draft(row)
            return AzmnNumbers.ShippingNumbers(
                enabled: row.enabled,
                fee: current.fee,
                minDays: current.minDays,
                maxDays: current.maxDays
            )
        })
    }

    var body: some View {
        Group {
            if let failure, !loaded {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if !loaded {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        AzmnNotice(key: "shippingRatesNote", tone: .info)
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        ForEach(rows) { row in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                                    HStack {
                                        Text(provinceName(row.governorateId))
                                            .font(AzmnCairo.subheadline(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        SellerToggleRow(key: "shippingRates", on: enabled(row))
                                    }
                                    if row.enabled {
                                        HStack(spacing: AzmnSpacing.sm) {
                                            let current = draft(row)
                                            let feeProblem = AzmnNumbers.amountProblem(current.fee)
                                            let daysProblem = AzmnNumbers.daysRangeProblem(
                                                min: current.minDays,
                                                max: current.maxDays
                                            )
                                            AzmnField(
                                                key: "shippingFee",
                                                text: fee(row),
                                                isError: feeProblem != nil,
                                                supporting: feeProblem.map(numberProblemKey),
                                                keyboard: .numberPad
                                            )
                                            AzmnField(
                                                key: "etaMin",
                                                text: etaMin(row),
                                                isError: daysProblem != nil,
                                                supporting: daysProblem.map(numberProblemKey),
                                                keyboard: .numberPad
                                            )
                                            AzmnField(
                                                key: "etaMax",
                                                text: etaMax(row),
                                                isError: daysProblem != nil,
                                                supporting: daysProblem.map(numberProblemKey),
                                                keyboard: .numberPad
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        AzmnPrimaryButton(
                            key: "save",
                            loading: busy,
                            enabled: !busy && !rows.isEmpty && shippingProblem == nil
                        ) {
                            Task { await save() }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.bottom, AzmnSpacing.screen)
                }
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("shippingRates")
        .task { await load() }
    }

    private func provinceName(_ id: Int) -> String {
        provinces.first { $0.id == id }?.nameAr ?? String(id)
    }

    private func enabled(_ row: ShippingRowData) -> Binding<Bool> {
        Binding(
            get: { row.enabled },
            set: { value in update(row.governorateId) { current in
                ShippingRowData(
                    governorateId: current.governorateId,
                    enabled: value,
                    feePiastres: current.feePiastres,
                    etaMinDays: current.etaMinDays,
                    etaMaxDays: current.etaMaxDays
                )
            } }
        )
    }

    private func fee(_ row: ShippingRowData) -> Binding<String> {
        Binding(
            get: { draft(row).fee },
            set: { value in
                let text = azmnLatinDigits(value).filter { $0.isNumber }
                var current = draft(row)
                current.fee = text
                drafts[row.governorateId] = current
                guard let pounds = Int(text), AzmnNumbers.amountProblem(text) == nil else { return }
                update(row.governorateId) { $0.with(feePiastres: pounds * 100) }
            }
        )
    }

    private func etaMin(_ row: ShippingRowData) -> Binding<String> {
        Binding(
            get: { draft(row).minDays },
            set: { value in
                let text = azmnLatinDigits(value).filter { $0.isNumber }
                var current = draft(row)
                current.minDays = text
                drafts[row.governorateId] = current
                guard let days = Int(text), AzmnNumbers.wholeNumberProblem(text) == nil else { return }
                update(row.governorateId) { $0.with(etaMinDays: days) }
            }
        )
    }

    private func etaMax(_ row: ShippingRowData) -> Binding<String> {
        Binding(
            get: { draft(row).maxDays },
            set: { value in
                let text = azmnLatinDigits(value).filter { $0.isNumber }
                var current = draft(row)
                current.maxDays = text
                drafts[row.governorateId] = current
                guard let days = Int(text), AzmnNumbers.wholeNumberProblem(text) == nil else { return }
                update(row.governorateId) { $0.with(etaMaxDays: days) }
            }
        )
    }

    private func update(_ governorateId: Int, _ change: (ShippingRowData) -> ShippingRowData) {
        rows = rows.map { $0.governorateId == governorateId ? change($0) : $0 }
    }

    private func load() async {
        failure = nil
        do {
            rows = try await model.gateway.shippingRates()
            if provinces.isEmpty {
                provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
            }
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loaded = true
    }

    private func save() async {
        busy = true
        notice = nil
        do {
            rows = try await model.gateway.saveShippingRates(rows)
            notice = "saved"
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}
