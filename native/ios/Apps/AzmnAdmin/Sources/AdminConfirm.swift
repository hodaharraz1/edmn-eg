import Foundation
import SwiftUI

/// One confirmation: the words a screen shows before it changes something on the server, and how its button looks.
struct AdminConfirmation {
    let titleKey: String
    let messageKey: String
    /// True for the actions that cannot be undone from the app: removing content, and cutting a session. Their confirm
    /// button takes the destructive role, so the one tap that matters does not look like the one that does not.
    let danger: Bool
    /// Fills the one placeholder any of these messages has (the assignee's name).
    var argument: String?
}

/// The action waiting behind a confirmation, with the words that describe it.
struct AdminConfirmRequest: Identifiable {
    let id = UUID()
    let confirmation: AdminConfirmation
    let run: () -> Void
}

/// The confirmation every admin write asks for first.
///
/// ADMIN-CONFIRM-01: the console used to run all nine of these from the first tap - a safety removal, a rejected ad, and
/// signing every other device out of the account, with nothing in between. The owner asked for one shared step whose
/// sentence names what is about to happen, so the reviewer reads the consequence rather than a generic "are you sure".
/// The text lives in the ARB with the rest of the strings; this file only says which sentence belongs to which action
/// and which of them are dangerous. It mirrors `AdminConfirmations` in the Android admin app.
enum AdminConfirmations {
    /// Assign a dispute to a colleague: the message names them.
    static func assign(_ name: String) -> AdminConfirmation {
        AdminConfirmation(
            titleKey: "adminConfirmTitle",
            messageKey: "adminConfirmAssign",
            danger: false,
            argument: name
        )
    }

    static let note = AdminConfirmation(titleKey: "adminConfirmTitle", messageKey: "adminConfirmNote", danger: false)
    static let reply = AdminConfirmation(titleKey: "adminConfirmTitle", messageKey: "adminConfirmReply", danger: false)
    static let safetyStart = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmSafetyStart",
        danger: false
    )
    /// Removing content: not undoable from the app.
    static let safetyRemove = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmSafetyRemove",
        danger: true
    )
    static let safetyReject = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmSafetyReject",
        danger: false
    )
    /// SAFE-DEALS: closing a deal report is final, so it takes the destructive role; marking one reviewed is not.
    static let dealReportReview = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmDealReportReview",
        danger: false
    )
    /// A SAFE-DEALS setting moves money on every deal after it, so the sentence says the old and the new value.
    static func safeDealSetting(from: String, to: String) -> AdminConfirmation {
        AdminConfirmation(
            titleKey: "adminConfirmTitle",
            messageKey: "adminConfirmSafeDealSetting",
            danger: true,
            argument: "\(from) → \(to)"
        )
    }

    static let dealReportClose = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmDealReportClose",
        danger: true
    )
    static let classifiedPublish = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmClassifiedPublish",
        danger: false
    )
    static let classifiedReject = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmClassifiedReject",
        danger: false
    )
    /// Cutting a session: the device is signed out and the person has to sign in again.
    static let revokeSession = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmRevokeSession",
        danger: true
    )
    static let revokeOthers = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmRevokeOthers",
        danger: true
    )
    static let revokeUser = AdminConfirmation(
        titleKey: "adminConfirmTitle",
        messageKey: "adminConfirmRevokeUser",
        danger: true
    )
}

extension View {
    /// Asks before the action runs. Dismissing leaves everything as it was - no request was sent yet.
    func adminConfirm(_ request: Binding<AdminConfirmRequest?>) -> some View {
        modifier(AdminConfirmModifier(request: request))
    }
}

private struct AdminConfirmModifier: ViewModifier {
    @Binding var request: AdminConfirmRequest?

    func body(content: Content) -> some View {
        content.confirmationDialog(
            request.map { AdminText(key: $0.confirmation.titleKey).text } ?? Text(verbatim: ""),
            isPresented: Binding(
                get: { request != nil },
                set: { presented in if !presented { request = nil } }
            ),
            titleVisibility: .visible,
            presenting: request
        ) { pending in
            Button(role: pending.confirmation.danger ? ButtonRole.destructive : nil) {
                // The dialog closes first: the action may open the step-up sheet, and two presentations on top of each
                // other would leave the reviewer with a code prompt they cannot see.
                let action = pending.run
                request = nil
                action()
            } label: {
                AdminText(key: "confirm").text
            }
            Button(role: .cancel) {} label: { AdminText(key: "cancel").text }
        } message: { pending in
            message(pending.confirmation)
        }
    }

    @ViewBuilder
    private func message(_ confirmation: AdminConfirmation) -> some View {
        if let argument = confirmation.argument {
            // The one message with a placeholder: the ARB's {name} becomes %@ in the catalog.
            Text(String(format: NSLocalizedString(confirmation.messageKey, comment: ""), argument))
        } else {
            AdminText(key: confirmation.messageKey).text
        }
    }
}
