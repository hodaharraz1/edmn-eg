import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The ticket's status word. A status this build does not know keeps the server's own code.
private func ticketStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "OPEN": return "ticketOpen"
    case "IN_PROGRESS": return "ticketInProgress"
    case "WAITING_CUSTOMER", "WAITING_YOU": return "ticketWaitingYou"
    case "WAITING_SELLER": return "ticketWaitingSeller"
    case "RESOLVED": return "ticketResolved"
    case "CLOSED": return "ticketClosed"
    case "ESCALATED": return "ticketEscalated"
    default: return nil
    }
}

private func ticketStatusText(_ status: String) -> LocalizedStringKey {
    ticketStatusKey(status) ?? LocalizedStringKey(status)
}

private func ticketStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "RESOLVED": return .success
    case "CLOSED": return .danger
    case "ESCALATED": return .warning
    default: return .info
    }
}

private func ticketTypeKey(_ type: String) -> LocalizedStringKey? {
    switch type.uppercased() {
    case "ORDER": return "ticketTypeOrder"
    case "PAYMENT": return "ticketTypePayment"
    case "SHIPPING": return "ticketTypeShipping"
    case "RETURN": return "ticketTypeReturn"
    case "PRODUCT": return "ticketTypeProduct"
    case "SELLER", "SELLER_FINANCE": return "ticketTypeSellerFinance"
    case "ACCOUNT": return "ticketTypeAccount"
    case "REFUND": return "ticketTypeRefund"
    case "TECHNICAL": return "ticketTypeTechnical"
    default: return nil
    }
}

private func ticketTypeText(_ type: String) -> LocalizedStringKey {
    ticketTypeKey(type) ?? LocalizedStringKey(type)
}

/// The same word as a plain string, for the places that read a value rather than a key.
private func ticketTypeWord(_ type: String) -> String {
    switch type.uppercased() {
    case "ORDER": return String(localized: "ticketTypeOrder")
    case "PAYMENT": return String(localized: "ticketTypePayment")
    case "SHIPPING": return String(localized: "ticketTypeShipping")
    case "RETURN": return String(localized: "ticketTypeReturn")
    case "PRODUCT": return String(localized: "ticketTypeProduct")
    case "SELLER", "SELLER_FINANCE": return String(localized: "ticketTypeSellerFinance")
    case "ACCOUNT": return String(localized: "ticketTypeAccount")
    case "REFUND": return String(localized: "ticketTypeRefund")
    case "TECHNICAL": return String(localized: "ticketTypeTechnical")
    default: return type
    }
}

/// The types the form offers. The server's list is longer than the words the catalogue has, and the extra ones are left
/// out rather than printed as their codes.
private let ticketTypes = [
    "ORDER", "PAYMENT", "SHIPPING", "RETURN", "PRODUCT", "SELLER", "ACCOUNT", "REFUND", "TECHNICAL",
]

/// The tickets this account opened, and the form that opens a new one.
struct SupportTicketsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [SupportTicketRowData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var writing = false
    @State private var type = "ORDER"
    @State private var subject = ""
    @State private var messageBody = ""
    @State private var busy = false
    // One key per ticket the user writes: a retry after a lost response must be the same ticket, not a second one.
    @State private var sendIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, items == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let items {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        AzmnNotice(key: "supportIntro", tone: .info)
                        if writing {
                            form
                        } else {
                            AzmnPrimaryButton(key: "newTicket") { writing = true }
                        }
                        if items.isEmpty && !writing {
                            Text("noTickets")
                                .font(AzmnCairo.body)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        ForEach(items) { ticket in
                            Button {
                                router.push(.feature(feature: "account", screen: "ticket", args: ["ticketId": ticket.id]))
                            } label: {
                                AzmnCard {
                                    HStack {
                                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                            Text(ticket.subject)
                                                .font(AzmnCairo.body(.semibold))
                                                .foregroundStyle(AzmnColors.textPrimary)
                                            Text(ticket.number + " - " + ticketTypeWord(ticket.type))
                                                .font(AzmnCairo.caption)
                                                .foregroundStyle(AzmnColors.textSecondary)
                                        }
                                        Spacer()
                                        AzmnStatusChip(key: ticketStatusText(ticket.status), tone: ticketStatusTone(ticket.status))
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("myTickets")
        .task { await load() }
    }

    private var form: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "newTicket")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.sm) {
                        ForEach(ticketTypes, id: \.self) { option in
                            Button {
                                type = option
                            } label: {
                                Text(ticketTypeText(option))
                                    .font(AzmnCairo.caption(type == option ? .bold : .regular))
                                    .foregroundStyle(type == option ? AzmnColors.primary : AzmnColors.textSecondary)
                            }
                        }
                    }
                }
                AzmnField(key: "ticketSubject", text: $subject)
                AzmnField(key: "ticketBody", text: $messageBody)
                Text("ticketPrivacyNote")
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
                AzmnPrimaryButton(
                    key: "sendTicket",
                    loading: busy,
                    enabled: !busy && subject.trimmingCharacters(in: .whitespaces).count >= 5
                        && messageBody.trimmingCharacters(in: .whitespaces).count >= 10
                ) {
                    Task { await send() }
                }
            }
        }
    }

    private func load() async {
        failure = nil
        do {
            items = try await model.gateway.supportTickets()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func send() async {
        busy = true
        notice = nil
        do {
            try await model.gateway.openSupportTicket(
                type: type,
                subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
                body: messageBody.trimmingCharacters(in: .whitespacesAndNewlines),
                idempotencyKey: sendIntent.key
            )
            sendIntent.onSuccess()
            notice = "ticketSent"
            writing = false
            subject = ""
            messageBody = ""
            await load()
        } catch let refused as AuthFailure {
            sendIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            sendIntent.onFailure(code: nil)
            notice = "errorNetwork"
        }
        busy = false
    }
}

/// One ticket: the conversation, the reply box, and the note that a reply reopens it.
struct SupportTicketView: View {
    @ObservedObject var model: AppModel
    let ticketId: String

    @State private var ticket: SupportTicketData?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var reply = ""
    @State private var busy = false
    @State private var replyIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let ticket {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                HStack {
                                    Text(ticket.subject)
                                        .font(AzmnCairo.headline)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(key: ticketStatusText(ticket.status), tone: ticketStatusTone(ticket.status))
                                }
                                AzmnKeyValue(name: String(localized: "ticketType"), value: ticketTypeWord(ticket.type))
                                AzmnKeyValue(name: String(localized: "ticketTitle"), value: ticket.number)
                                Text(AzmnDate.dateTime(ticket.createdAt))
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                        ForEach(ticket.messages) { message in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(message.body)
                                        .font(AzmnCairo.body)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(AzmnDate.dateTime(message.createdAt))
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                }
                            }
                        }
                        if ticket.allowedActions.contains("REPLY") {
                            AzmnField(key: "writeReply", text: $reply)
                            Text("replyReopensTicket")
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            AzmnPrimaryButton(
                                key: "send",
                                loading: busy,
                                enabled: !busy && reply.trimmingCharacters(in: .whitespaces).count >= 2
                            ) {
                                Task { await sendReply() }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("ticketTitle")
        .task { await load() }
    }

    private func load() async {
        guard let id = UUID(uuidString: ticketId) else {
            failure = "not_found"
            return
        }
        failure = nil
        do {
            ticket = try await model.gateway.supportTicket(id)
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func sendReply() async {
        guard let id = UUID(uuidString: ticketId) else { return }
        busy = true
        notice = nil
        do {
            try await model.gateway.replySupportTicket(
                id,
                body: reply.trimmingCharacters(in: .whitespacesAndNewlines),
                idempotencyKey: replyIntent.key
            )
            replyIntent.onSuccess()
            reply = ""
            await load()
        } catch let refused as AuthFailure {
            replyIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            replyIntent.onFailure(code: nil)
            notice = "errorNetwork"
        }
        busy = false
    }
}
