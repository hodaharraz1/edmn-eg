import AzmnCore
import AzmnSessionKit
import SwiftUI

/// Opening a store. The server decides which step is still open, so the screen draws the checklist it returns and only
/// offers a form the seller may still fill. The identity photos, the commercial registration document and the payout
/// account are uploads and are not in this package; the checklist says which step is still missing.
struct SellerApplicationView: View {
    @ObservedObject var model: AppModel

    @State private var application: SellerApplicationData?
    @State private var provinces: [GovernorateData] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var agreed = false
    @State private var storeIntent = IdempotencyIntent()
    @State private var submitIntent = IdempotencyIntent()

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
                content
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("becomeSeller")
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                if let application {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(application.type == "BUSINESS" ? "sellerBusiness" : "sellerIndividual")
                                    .font(AzmnCairo.title3(.bold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                AzmnStatusChip(
                                    key: sellerStatusText(application.status),
                                    tone: sellerStatusTone(application.status)
                                )
                            }
                            if let reason = application.statusReason {
                                Text(reason)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                    }

                    AzmnSectionHeader(key: "sellerCenter")
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            ForEach(application.checklist) { step in
                                HStack {
                                    Text(step.label)
                                        .font(AzmnCairo.body)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(
                                        key: step.ok ? "saved" : "unavailable",
                                        tone: step.ok ? .success : .warning
                                    )
                                }
                            }
                        }
                    }

                    if application.editable {
                        ApplicationIdentityForm(
                            application: application,
                            provinces: provinces,
                            busy: busy
                        ) { draft in
                            Task {
                                await run { try await model.gateway.saveSellerApplicationIdentity(draft) }
                            }
                        }
                        if application.type == "BUSINESS" {
                            ApplicationBusinessForm(application: application, busy: busy) { draft in
                                Task {
                                    await run { try await model.gateway.saveSellerApplicationBusiness(draft) }
                                }
                            }
                        }
                        ApplicationStoreForm(
                            application: application,
                            provinces: provinces,
                            busy: busy
                        ) { name, address, governorate, description, phone in
                            Task {
                                await run(storeIntent) {
                                    try await model.gateway.saveSellerApplicationStore(
                                        name: name,
                                        returnAddress: address,
                                        returnGovernorateId: governorate,
                                        description: description.isEmpty ? nil : description,
                                        supportPhone: phone.isEmpty ? nil : phone,
                                        idempotencyKey: storeIntent.key
                                    )
                                }
                            }
                        }
                        SellerAgreementRow(agreed: $agreed)
                        AzmnPrimaryButton(key: "confirm", loading: busy, enabled: agreed && !busy) {
                            Task {
                                await run(submitIntent) {
                                    try await model.gateway.submitSellerApplication(idempotencyKey: submitIntent.key)
                                }
                            }
                        }
                    } else {
                        AzmnNotice(key: "sellerWebOnlyNote", tone: .info)
                    }
                } else {
                    AzmnMessageState(titleKey: "notSellerTitle", bodyKey: "becomeSellerBody")
                    AzmnPrimaryButton(key: "sellerIndividual", loading: busy, enabled: !busy) {
                        Task { await run { try await model.gateway.startSellerApplication(type: "INDIVIDUAL") } }
                    }
                    AzmnPrimaryButton(key: "sellerBusiness", loading: busy, enabled: !busy) {
                        Task { await run { try await model.gateway.startSellerApplication(type: "BUSINESS") } }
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
            application = try await model.gateway.sellerApplication()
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

    /// `intent` is the key for the calls that carry one; the identity, business and start calls send none, so they pass none.
    private func run(_ intent: IdempotencyIntent? = nil, _ block: () async throws -> SellerApplicationData) async {
        busy = true
        notice = nil
        do {
            application = try await block()
            intent?.onSuccess()
        } catch let refused as AuthFailure {
            intent?.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            intent?.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The seller's own identity as the application needs it: the national id is typed here and never shown again, and the
/// server keeps only its last four digits.
private struct ApplicationIdentityForm: View {
    let application: SellerApplicationData
    let provinces: [GovernorateData]
    let busy: Bool
    let onSave: (SellerIdentityDraft) -> Void

    @State private var legalName = ""
    @State private var nationalId = ""
    @State private var mobile = ""
    @State private var email = ""
    @State private var address = ""
    @State private var city = ""
    @State private var governorate: Int?

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "identityTitle")
                AzmnField(key: "recipientHint", text: $legalName)
                AzmnField(key: "idFront", text: $nationalId, keyboard: .numberPad)
                AzmnField(key: "phoneOnlyHint", text: $mobile, keyboard: .phonePad)
                AzmnField(key: "identifierLabel", text: $email, keyboard: .emailAddress)
                AzmnField(key: "shippingAddress", text: $address)
                AzmnField(key: "storeDescription", text: $city)
                GovernoratePicker(provinces: provinces, selected: governorate) { governorate = $0 }
                AzmnPrimaryButton(
                    key: "save",
                    loading: busy,
                    enabled: !busy
                        && legalName.trimmingCharacters(in: .whitespaces).count >= 3
                        && nationalId.trimmingCharacters(in: .whitespaces).count == 14
                        && mobile.trimmingCharacters(in: .whitespaces).count >= 10
                        && email.contains("@")
                        && address.trimmingCharacters(in: .whitespaces).count >= 5
                        && !city.trimmingCharacters(in: .whitespaces).isEmpty
                        && governorate != nil
                ) {
                    onSave(SellerIdentityDraft(
                        type: application.type,
                        legalName: legalName.trimmingCharacters(in: .whitespaces),
                        nationalId: nationalId.trimmingCharacters(in: .whitespaces),
                        mobile: mobile.trimmingCharacters(in: .whitespaces),
                        email: email.trimmingCharacters(in: .whitespaces),
                        addressLine: address.trimmingCharacters(in: .whitespaces),
                        city: city.trimmingCharacters(in: .whitespaces),
                        governorateId: governorate ?? 0
                    ))
                }
            }
        }
        .onAppear {
            legalName = application.legalName ?? ""
            mobile = application.mobile ?? ""
            email = application.email ?? ""
            address = application.addressLine ?? ""
            city = application.city ?? ""
            governorate = application.governorateId
        }
    }
}

private struct ApplicationBusinessForm: View {
    let application: SellerApplicationData
    let busy: Bool
    let onSave: (SellerBusinessDraft) -> Void

    @State private var legalName = ""
    @State private var address = ""
    @State private var representative = ""
    @State private var registration = ""
    @State private var tax = ""

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "sellerBusiness")
                AzmnField(key: "businessName", text: $legalName)
                AzmnField(key: "businessAddress", text: $address)
                AzmnField(key: "authorizedRepresentative", text: $representative)
                AzmnField(key: "commercialRegistration", text: $registration)
                AzmnField(key: "taxRegistration", text: $tax)
                AzmnPrimaryButton(
                    key: "save",
                    loading: busy,
                    enabled: !busy
                        && legalName.trimmingCharacters(in: .whitespaces).count >= 3
                        && address.trimmingCharacters(in: .whitespaces).count >= 5
                        && representative.trimmingCharacters(in: .whitespaces).count >= 3
                ) {
                    onSave(SellerBusinessDraft(
                        businessLegalName: legalName.trimmingCharacters(in: .whitespaces),
                        businessAddress: address.trimmingCharacters(in: .whitespaces),
                        authorizedRepresentative: representative.trimmingCharacters(in: .whitespaces),
                        commercialRegistrationNo: registration.trimmingCharacters(in: .whitespaces),
                        taxRegistrationNo: tax.trimmingCharacters(in: .whitespaces)
                    ))
                }
            }
        }
        .onAppear {
            legalName = application.businessLegalName ?? ""
            address = application.businessAddress ?? ""
            representative = application.authorizedRepresentative ?? ""
        }
    }
}

private struct ApplicationStoreForm: View {
    let application: SellerApplicationData
    let provinces: [GovernorateData]
    let busy: Bool
    let onSave: (String, String, Int, String, String) -> Void

    @State private var name = ""
    @State private var address = ""
    @State private var governorate: Int?
    @State private var description = ""
    @State private var phone = ""

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "storeSettings")
                AzmnField(key: "storeName", text: $name)
                AzmnField(key: "shippingAddress", text: $address)
                GovernoratePicker(provinces: provinces, selected: governorate) { governorate = $0 }
                AzmnField(key: "storeDescription", text: $description)
                AzmnField(key: "phoneOnlyHint", text: $phone, keyboard: .phonePad)
                AzmnPrimaryButton(
                    key: "save",
                    loading: busy,
                    enabled: !busy
                        && name.trimmingCharacters(in: .whitespaces).count >= 2
                        && address.trimmingCharacters(in: .whitespaces).count >= 5
                        && governorate != nil
                ) {
                    onSave(
                        name.trimmingCharacters(in: .whitespaces),
                        address.trimmingCharacters(in: .whitespaces),
                        governorate ?? 0,
                        description.trimmingCharacters(in: .whitespaces),
                        phone.trimmingCharacters(in: .whitespaces)
                    )
                }
            }
        }
        .onAppear {
            name = application.storeName ?? ""
            address = application.storeReturnAddress ?? ""
            governorate = application.governorateId
            phone = application.mobile ?? ""
        }
    }
}

/// The seller's tick on the terms. The words are the agreement's own note, and the button carries the state so the tick
/// is never a decoration: the submit button below reads the same value.
private struct SellerAgreementRow: View {
    @Binding var agreed: Bool

    var body: some View {
        Button { agreed.toggle() } label: {
            HStack(alignment: .top, spacing: AzmnSpacing.xs) {
                Image(systemName: agreed ? "checkmark.square.fill" : "square")
                    .foregroundStyle(agreed ? AzmnColors.primary : AzmnColors.textSecondary)
                Text("sellerTermsNote")
                    .font(AzmnCairo.subheadline)
                    .foregroundStyle(AzmnColors.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The governorates as the server lists them: a row of names, the picked one in the brand colour.
struct GovernoratePicker: View {
    let provinces: [GovernorateData]
    let selected: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AzmnSpacing.sm) {
                ForEach(provinces) { province in
                    Button { onSelect(province.id) } label: {
                        Text(verbatim: province.displayName)
                            .font(AzmnCairo.subheadline(.semibold))
                            .foregroundStyle(province.id == selected ? AzmnColors.primary : AzmnColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// The National ID check (Flutter's `IdentityScreen`, `seller_setup_screens.dart:52-150`): the status as the server holds
/// it and, while the server still takes a submission, the form: the legal name, the 14-digit number and both photos.
/// Every buyer needs it approved before ordering, paying or withdrawing (identity/service.ts), not only a seller.
struct IdentityView: View {
    @ObservedObject var model: AppModel
    @State private var reload = 0
    @State private var sent = false

    var body: some View {
        LoadView(key: reload, load: { [gateway = model.gateway] in try await gateway.myIdentity() }) { identity in
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    if sent {
                        AzmnNotice(key: "sentForReview", tone: .success)
                    }
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            AzmnStatusChip(key: identityStatusKey(identity.status), tone: identityTone(identity.status))
                                .accessibilityIdentifier("identity.status")
                            if let name = identity.legalName {
                                AzmnKeyValue(name: String(localized: "recipientHint"), value: name)
                            }
                            if let last4 = identity.last4 {
                                Text(String(format: String(localized: "identityLast4"), last4))
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            if let reason = identity.reason {
                                AzmnKeyValue(name: String(localized: "sellerMoreInfo"), value: reason)
                            }
                        }
                    }
                    AzmnNotice(key: "identityWhy", tone: .info)
                    if Self.takesSubmission(identity.status) {
                        IdentityFormView(model: model) {
                            sent = true
                            reload += 1
                        }
                    }
                }
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.bottom, AzmnSpacing.screen)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("identityTitle")
    }

    /// The statuses in which the server accepts a new submission (Flutter's `canSubmit`).
    static func takesSubmission(_ status: String) -> Bool {
        ["INCOMPLETE", "MORE_INFO_REQUIRED", "REVERIFICATION_REQUIRED"].contains(status.uppercased())
    }
}

/// The submission itself. The rules are Flutter's: a name of three words or more and exactly 14 digits, both checked
/// before anything is sent; the photos go through the shared photo pipeline (bounded, re-encoded, no EXIF).
private struct IdentityFormView: View {
    @ObservedObject var model: AppModel
    let onSent: () -> Void

    @State private var legalName = ""
    @State private var nationalId = ""
    @State private var front: PickedFile?
    @State private var back: PickedFile?
    @State private var errors: Set<String> = []
    @State private var problem: String?
    @State private var sending = false
    @State private var key = UUID().apiString.replacingOccurrences(of: "-", with: "")

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            AzmnSectionHeader(key: "identityTitle")
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    AzmnField(
                        key: "legalNameHint",
                        text: $legalName,
                        isError: errors.contains("name"),
                        supporting: errors.contains("name") ? "legalNameHint" : nil,
                        identifier: "identity.name"
                    )
                    AzmnField(
                        key: "nationalIdHint",
                        text: $nationalId,
                        isError: errors.contains("number"),
                        supporting: errors.contains("number") ? "nationalIdHint" : nil,
                        keyboard: .numberPad,
                        identifier: "identity.number"
                    )
                    photoRow("idFront", file: front, identifier: "identity.front") { front = $0 }
                    photoRow("idBack", file: back, identifier: "identity.back") { back = $0 }
                    if let problem {
                        AzmnNotice(key: problemKey(problem), tone: .danger)
                    }
                    AzmnPrimaryButton(key: "submitForReview", loading: sending) {
                        Task { await send() }
                    }
                    .accessibilityIdentifier("identity.submit")
                }
            }
        }
    }

    private func photoRow(
        _ label: LocalizedStringKey,
        file: PickedFile?,
        identifier: String,
        assign: @escaping (PickedFile) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            Text(label).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
            Text(file?.name ?? String(localized: "pickImage"))
                .font(AzmnCairo.footnote)
                .foregroundStyle(file == nil ? AzmnColors.textSecondary : AzmnColors.textPrimary)
            AzmnSecondaryButton(key: "pickImage") {
                #if DEBUG
                if let test = FilePicking.uiTestFile {
                    assign(test)
                    return
                }
                #endif
                FilePicking.shared.gallery(assign)
            }
            .accessibilityIdentifier(identifier)
        }
    }

    private func send() async {
        var found: Set<String> = []
        let name = legalName.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = Self.latinDigits(nationalId.trimmingCharacters(in: .whitespacesAndNewlines))
        if name.split(whereSeparator: { $0.isWhitespace }).count < 3 { found.insert("name") }
        if number.range(of: "^[0-9]{14}$", options: .regularExpression) == nil { found.insert("number") }
        errors = found
        guard found.isEmpty else { return }
        guard front != nil, back != nil else {
            problem = "validation"
            return
        }
        sending = true
        problem = nil
        do {
            try await model.gateway.submitIdentity(legalName: name, nationalId: number, front: front, back: back, key: key)
            key = UUID().apiString.replacingOccurrences(of: "-", with: "")
            onSent()
        } catch let failure as AuthFailure {
            problem = AppModel.problemCode(failure)
        } catch {
            problem = "network"
        }
        sending = false
    }

    /// The number pad follows the app's Arabic locale and may type Arabic-Indic digits; the server wants Latin ones.
    static func latinDigits(_ text: String) -> String {
        String(text.map { char in char.wholeNumberValue.map { Character(String($0)) } ?? char })
    }
}
