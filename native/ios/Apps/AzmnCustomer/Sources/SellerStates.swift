import AzmnCore
import SwiftUI

/// The words the store surface uses. Every one of them is the server's code turned into a generated key, and a code this
/// build does not know keeps the code itself on screen instead of a label nobody wrote (the Flutter screens do the same).
///
/// The steps an order offers come from the server's `allowedActions`; this list is only the order they are drawn in.
enum SellerSteps {
    static let order: [String] = [
        "CONFIRM_ORDER",
        "START_PROCESSING",
        "MARK_READY_TO_SHIP",
        "MARK_SHIPPED",
        "ACCEPT_CANCELLATION",
    ]

    /// The steps of `order` the server currently offers, in drawing order.
    static func offered(_ allowedActions: [String]) -> [String] {
        order.filter { allowedActions.contains($0) }
    }
}

func sellerStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "APPROVED": return "sellerActive"
    case "RESTRICTED": return "sellerRestricted"
    case "DRAFT": return "sellerDraft"
    case "PENDING_REVIEW": return "sellerPendingReview"
    case "MORE_INFO_REQUIRED": return "sellerMoreInfo"
    case "SUSPENDED": return "sellerSuspended"
    case "REJECTED": return "sellerRejected"
    default: return nil
    }
}

func sellerStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    status.uppercased() == "APPROVED" ? .success : .warning
}

/// The key when the build knows the code, the code itself when it does not.
func sellerStatusText(_ status: String) -> LocalizedStringKey {
    sellerStatusKey(status) ?? LocalizedStringKey(status)
}

func sellerRoleKey(_ role: String) -> LocalizedStringKey? {
    switch role.uppercased() {
    case "STORE_OWNER": return "roleOwner"
    case "STORE_MANAGER": return "roleManager"
    case "CATALOG_MANAGER": return "roleCatalog"
    case "ORDER_MANAGER": return "roleOrders"
    case "FINANCE": return "roleFinance"
    case "SUPPORT": return "roleSupport"
    default: return nil
    }
}

func sellerRoleText(_ role: String) -> LocalizedStringKey {
    sellerRoleKey(role) ?? LocalizedStringKey(role)
}

func sellerStepKey(_ step: String) -> LocalizedStringKey? {
    switch step {
    case "CONFIRM_ORDER": return "stepConfirmOrder"
    case "START_PROCESSING": return "stepStartProcessing"
    case "MARK_READY_TO_SHIP": return "stepMarkReady"
    case "MARK_SHIPPED": return "stepMarkShipped"
    case "ACCEPT_CANCELLATION": return "stepAcceptCancellation"
    default: return nil
    }
}

func sellerStepText(_ step: String) -> LocalizedStringKey {
    sellerStepKey(step) ?? LocalizedStringKey(step)
}

func productStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "LIVE": return "productLive"
    case "DRAFT": return "productDraft"
    case "SUBMITTED", "UNDER_REVIEW": return "productInReview"
    case "REJECTED": return "productRejected"
    case "SUSPENDED": return "productSuspended"
    case "ARCHIVED": return "productArchived"
    default: return nil
    }
}

func productStatusText(_ status: String) -> LocalizedStringKey {
    productStatusKey(status) ?? LocalizedStringKey(status)
}

func productStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    status.uppercased() == "LIVE" ? .success : .info
}

func identityStatusKey(_ status: String) -> LocalizedStringKey {
    switch status.uppercased() {
    case "APPROVED": return "idApproved"
    case "PENDING_REVIEW": return "idPending"
    case "MORE_INFO_REQUIRED", "REVERIFICATION_REQUIRED": return "idMoreInfo"
    case "REJECTED": return "idRejected"
    default: return "idIncomplete"
    }
}

func identityTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "APPROVED": return .success
    case "PENDING_REVIEW": return .warning
    case "REJECTED": return .danger
    default: return .info
    }
}

/// A payout request's state, in the words the wallet uses for the same states.
func payoutStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "PENDING", "UNDER_REVIEW": return "payoutUnderReview"
    case "PROCESSING": return "payoutProcessing"
    case "PAID": return "payoutPaid"
    case "REJECTED": return "payoutRejected"
    case "TRANSFER_UNCERTAIN", "UNCERTAIN": return "payoutUncertain"
    case "NOT_TRANSFERRED": return "payoutNotTransferred"
    default: return nil
    }
}

func payoutStatusText(_ status: String) -> LocalizedStringKey {
    payoutStatusKey(status) ?? LocalizedStringKey(status)
}

func payoutStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "PAID": return .success
    case "REJECTED": return .danger
    case "TRANSFER_UNCERTAIN", "UNCERTAIN", "NOT_TRANSFERRED": return .warning
    default: return .info
    }
}

func couponStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "DRAFT": return "couponStatusDraft"
    case "PENDING": return "couponStatusPending"
    case "ACTIVE": return "couponStatusActive"
    case "PAUSED": return "couponStatusPaused"
    case "EXPIRED": return "couponStatusExpired"
    default: return nil
    }
}

func couponStatusText(_ status: String) -> LocalizedStringKey {
    couponStatusKey(status) ?? LocalizedStringKey(status)
}

func flashStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "PENDING": return "flashStatusPending"
    case "ACTIVE": return "flashStatusActive"
    case "REJECTED": return "flashStatusRejected"
    case "ENDED": return "flashStatusEnded"
    case "CANCELLED": return "flashStatusCancelled"
    default: return nil
    }
}

func flashStatusText(_ status: String) -> LocalizedStringKey {
    flashStatusKey(status) ?? LocalizedStringKey(status)
}

func flashStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "ACTIVE": return .success
    case "REJECTED": return .danger
    default: return .warning
    }
}

/// A rating is shown to one decimal, and a store nobody rated shows the same dash as a missing figure.
func sellerRating(_ average: Double, count: Int) -> String {
    guard count > 0 else { return AzmnMoney.egp(nil) }
    return String(format: "%.1f", locale: appNumberLocale, average)
}
