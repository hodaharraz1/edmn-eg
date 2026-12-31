import AzmnCore
import AzmnSessionKit
import SwiftUI
import UniformTypeIdentifiers

/// Manual payment, the same screen as the Flutter `payment_screen.dart`: what is due, the accounts to transfer to, the
/// receipts already sent and their review, and the receipt upload. Uploading never marks the payment paid; the server
/// queues it for EDMN review and the screen says so in words.
struct PaymentView: View {
    /// A destination's field keys as the buyer reads them, as Flutter's `destinationLabel`; an unknown key is shown as sent.
    static func destinationFieldLabel(_ key: String) -> String {
        switch key {
        case "bankName": return String(localized: "destBankName")
        case "accountName": return String(localized: "destAccountName")
        case "accountNumber": return String(localized: "destAccountNumber")
        case "iban": return "IBAN"
        case "instapayAddress": return String(localized: "destInstapayAddress")
        case "walletNumber": return String(localized: "destWalletNumber")
        default: return key
        }
    }

    @ObservedObject var model: AppModel
    let paymentId: String

    /// Bumped after a receipt is sent, so the screen reads the payment again instead of guessing its new state.
    @State private var reload = 0
    @State private var submitted = false

    private struct ReloadKey: Equatable, Sendable {
        let id: String
        let attempt: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if submitted {
                    AzmnNotice(key: "receiptSubmitted", tone: .info)
                }
                LoadView(
                    key: ReloadKey(id: paymentId, attempt: reload),
                    load: { [gateway = model.gateway, paymentId] in
                        guard let id = UUID(uuidString: paymentId) else {
                            throw AuthFailure.refused(code: "not_found")
                        }
                        return try await gateway.payment(id)
                    }
                ) { payment in
                    paymentBody(payment)
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .azmnScreen("paymentTitle")
    }

    @ViewBuilder
    private func paymentBody(_ payment: PaymentData) -> some View {
        if payment.isTest {
            AzmnNotice(key: "testPaymentNotice", tone: .warning)
        }
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                HStack {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        Text("amountDue").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                        Text(AzmnMoney.egp(payment.amountDuePiastres))
                            .font(AzmnCairo.title3(.semibold))
                            .foregroundStyle(AzmnColors.primary)
                            // The purchase tour types this exact amount: the server confirms only a receipt that matches it.
                            .accessibilityIdentifier("payment.amountDue")
                    }
                    Spacer()
                    AzmnStatusChip(key: paymentStatusKey(payment.status), tone: paymentStatusTone(payment.status))
                }
                if let number = payment.orderNumber {
                    AzmnKeyValue(name: String(localized: "orderRefLabel"), value: number)
                }
                if payment.status == "AWAITING_PAYMENT" || payment.status == "REJECTED" {
                    Text(azmnFormat("payBefore", AzmnDate.dateTime(payment.dueAt)))
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                if let reason = payment.lastRejectionReasonAr {
                    AzmnNotice(key: azmnFormatKey("receiptRejected", reason), tone: .danger)
                }
            }
        }
        if !payment.destinations.isEmpty {
            AzmnSectionHeader(key: "transferTo")
            ForEach(payment.destinations) { destination in
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(destination.label)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            if destination.isTest {
                                AzmnStatusChip(key: "testTag", tone: .warning)
                            }
                        }
                        ForEach(destination.details) { row in
                            AzmnKeyValue(name: Self.destinationFieldLabel(row.key), value: row.value)
                        }
                        if let instructions = destination.instructionsAr {
                            Text(instructions).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                        }
                    }
                }
            }
        }
        if !payment.submissions.isEmpty {
            AzmnSectionHeader(key: "submissions")
            ForEach(payment.submissions) { row in
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(AzmnMoney.egp(row.claimedAmountPiastres))
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            AzmnStatusChip(key: submissionStatusKey(row.status), tone: submissionStatusTone(row.status))
                        }
                        Text(AzmnDate.dateTime(row.submittedAt))
                            .font(AzmnCairo.caption)
                            .foregroundStyle(AzmnColors.textSecondary)
                        if let reason = row.reviewReasonAr {
                            Text(azmnFormat("receiptRejected", reason)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.error)
                        }
                    }
                }
            }
        }
        if payment.canSubmitProof {
            ReceiptFormView(model: model, paymentId: payment.id) {
                submitted = true
                reload += 1
            }
        }
    }
}

/// The receipt upload: the file, the amount the buyer says they transferred, and two optional fields. One `clientKey`
/// is held for the whole form, so a retry after a lost response cannot file the same receipt twice.
private struct ReceiptFormView: View {
    @ObservedObject var model: AppModel
    let paymentId: UUID
    let onSent: () -> Void

    @State private var file: PickedReceipt?
    @State private var claimed = ""
    @State private var reference = ""
    @State private var payerName = ""
    @State private var sending = false
    @State private var problem: String?
    @State private var amountMissing = false
    @State private var picking = false
    @State private var clientKey = UUID().apiString.replacingOccurrences(of: "-", with: "")

    private struct PickedReceipt {
        let name: String
        let data: Data
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            AzmnSectionHeader(key: "uploadReceipt")
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    Text(file?.name ?? String(localized: "uploadReceiptHint"))
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(file == nil ? AzmnColors.textSecondary : AzmnColors.textPrimary)
                    AzmnSecondaryButton(key: "uploadReceipt") { pickReceipt() }
                        .accessibilityIdentifier("payment.upload")
                    AzmnField(
                        key: "claimedAmountHint",
                        text: $claimed,
                        isError: amountMissing,
                        supporting: amountMissing ? LocalizedStringKey("fieldRequired") : nil,
                        keyboard: .decimalPad,
                        identifier: "payment.claimed"
                    )
                    AzmnField(key: "referenceHint", text: $reference)
                    AzmnField(key: "payerNameHint", text: $payerName)
                    if let problem {
                        AzmnNotice(key: problemKey(problem), tone: .danger)
                    }
                    AzmnPrimaryButton(key: "submitReceipt", loading: sending) {
                        Task { await send() }
                    }
                    .accessibilityIdentifier("payment.submit")
                }
            }
        }
        // A receipt is a photo or a PDF, the formats the server sniffs and accepts. HEIC is left out on purpose: the
        // server rejects it, so offering it would let the buyer pick a file that can never upload.
        .fileImporter(isPresented: $picking, allowedContentTypes: [.jpeg, .png, .pdf, .webP]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                problem = "network"
                return
            }
            file = PickedReceipt(name: url.lastPathComponent, data: data)
        }
    }

    /// A Debug build launched by the purchase tour takes a generated image here (FilePicking.uiTestFile); everyone
    /// else gets the Files picker.
    private func pickReceipt() {
        #if DEBUG
        if let test = FilePicking.uiTestFile {
            file = PickedReceipt(name: test.name, data: test.bytes)
            return
        }
        #endif
        picking = true
    }

    private func send() async {
        guard let file else {
            problem = "validation"
            return
        }
        let amount = claimed.trimmingCharacters(in: .whitespacesAndNewlines)
        if amount.isEmpty {
            amountMissing = true
            return
        }
        sending = true
        problem = nil
        do {
            try await model.gateway.submitPaymentProof(
                paymentId,
                proof: file.data,
                fileName: file.name,
                claimedAmount: amount,
                reference: reference.trimmingCharacters(in: .whitespacesAndNewlines),
                payerName: payerName.trimmingCharacters(in: .whitespacesAndNewlines),
                clientKey: clientKey
            )
            self.file = nil
            claimed = ""
            reference = ""
            payerName = ""
            onSent()
        } catch let failure as AuthFailure {
            problem = AppModel.problemCode(failure)
        } catch {
            problem = "network"
        }
        sending = false
    }
}

/// The payment's own status, in the buyer's words. An unknown status is shown as awaiting payment, never hidden.
func paymentStatusKey(_ status: String) -> LocalizedStringKey {
    switch status {
    case "AWAITING_PAYMENT", "PENDING": return "statusPendingPayment"
    case "PAYMENT_UNDER_REVIEW", "UNDER_REVIEW": return "receiptUnderReview"
    case "CONFIRMED", "PAID": return "paymentConfirmed"
    case "REJECTED": return "paymentRejected"
    default: return "statusPendingPayment"
    }
}

func paymentStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status {
    case "CONFIRMED", "PAID": return .success
    case "REJECTED": return .danger
    case "PAYMENT_UNDER_REVIEW", "UNDER_REVIEW": return .info
    default: return .warning
    }
}

/// One receipt's review state. A receipt nobody has looked at yet is under review, not an error.
private func submissionStatusKey(_ status: String) -> LocalizedStringKey {
    switch status {
    case "ACCEPTED": return "paymentConfirmed"
    case "REJECTED": return "paymentRejected"
    case "SUPERSEDED": return "superseded"
    default: return "receiptUnderReview"
    }
}

private func submissionStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status {
    case "ACCEPTED": return .success
    case "REJECTED": return .danger
    case "SUPERSEDED": return .info
    default: return .warning
    }
}
