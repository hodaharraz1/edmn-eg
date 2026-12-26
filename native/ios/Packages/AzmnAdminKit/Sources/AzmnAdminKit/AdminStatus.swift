import Foundation

/// The colour family a status is drawn in; the screens map it to the design system's tokens.
public enum AdminTone: String, Sendable {
    case neutral, info, success, warning, danger
}

/// A label the app ships: the l10n key, so the sentence comes from the ARB resources and not from the code.
public struct AdminLabel: Equatable, Sendable {
    public let key: String
    public init(_ key: String) { self.key = key }
}

/**
 Server status code -> the sentence the app already ships and a tone, exactly like the Flutter `adminStatus` and the
 Android `adminStatus`: an unknown code is shown as it is, neutrally, instead of disappearing from the list.
 */
public func adminStatus(_ code: String) -> (label: AdminLabel?, tone: AdminTone) {
    switch code {
    case "PENDING_REVIEW": return (AdminLabel("adminStatusPendingReview"), .warning)
    case "MORE_INFO_REQUIRED": return (AdminLabel("adminStatusMoreInfo"), .warning)
    case "REVERIFICATION_REQUIRED": return (AdminLabel("adminStatusReverify"), .warning)
    case "APPROVED": return (AdminLabel("adminStatusApproved"), .success)
    case "REJECTED": return (AdminLabel("adminStatusRejected"), .danger)
    case "OPEN": return (AdminLabel("adminStatusOpen"), .danger)
    case "UNDER_REVIEW": return (AdminLabel("adminStatusUnderReview"), .warning)
    case "AWAITING_INFORMATION": return (AdminLabel("adminStatusAwaitingInfo"), .warning)
    case "RESOLVED": return (AdminLabel("adminStatusResolved"), .success)
    case "CLOSED": return (AdminLabel("adminStatusClosed"), .neutral)
    case "ACTIVE": return (AdminLabel("adminStatusActive"), .info)
    case "DISPUTED": return (AdminLabel("adminStatusDisputed"), .danger)
    case "REFUNDED": return (AdminLabel("adminStatusRefunded"), .neutral)
    case "SHIPPED": return (AdminLabel("adminStatusShipped"), .info)
    case "PENDING_PAYMENT": return (AdminLabel("statusPendingPayment"), .warning)
    case "PAYMENT_UNDER_REVIEW": return (AdminLabel("statusPaymentUnderReview"), .warning)
    case "PAID": return (AdminLabel("statusPaid"), .info)
    case "COMPLETED": return (AdminLabel("statusCompleted"), .success)
    case "PARTIALLY_COMPLETED": return (AdminLabel("statusPartiallyCompleted"), .success)
    case "CLOSED_UNFULFILLED": return (AdminLabel("statusClosedUnfulfilled"), .danger)
    case "CANCELLED": return (AdminLabel("statusCancelled"), .danger)
    case "COD_COLLECTED": return (AdminLabel("adminStatusCodCollected"), .warning)
    case "REQUESTED": return (AdminLabel("adminStatusReturnRequested"), .warning)
    case "RETURN_IN_TRANSIT": return (AdminLabel("adminStatusReturnInTransit"), .info)
    case "RECEIVED": return (AdminLabel("adminStatusReturnReceived"), .info)
    case "INSPECTION": return (AdminLabel("adminStatusReturnInspection"), .info)
    case "REFUND_PENDING": return (AdminLabel("adminStatusRefundPending"), .warning)
    case "IN_PROGRESS": return (AdminLabel("adminStatusInProgress"), .info)
    case "WAITING_CUSTOMER": return (AdminLabel("adminStatusWaitingCustomer"), .warning)
    case "WAITING_SELLER": return (AdminLabel("adminStatusWaitingSeller"), .warning)
    case "ESCALATED": return (AdminLabel("adminStatusEscalated"), .danger)
    case "SUSPENDED": return (AdminLabel("adminStatusSuspended"), .danger)
    case "PRE_DEADLINE": return (AdminLabel("adminStagePre"), .info)
    case "DUE": return (AdminLabel("adminStageDue"), .warning)
    case "OVERDUE": return (AdminLabel("adminStageOverdue"), .danger)
    default: return (nil, .neutral)
    }
}

/// What happens next on a return, from its server status (the server's own text is English and is not shown).
public func adminReturnNextStep(_ status: String) -> AdminLabel {
    switch status {
    case "REQUESTED", "UNDER_REVIEW": return AdminLabel("adminRetNextRequested")
    case "APPROVED": return AdminLabel("adminRetNextApproved")
    case "RETURN_IN_TRANSIT": return AdminLabel("adminRetNextInTransit")
    case "RECEIVED": return AdminLabel("adminRetNextReceived")
    case "INSPECTION": return AdminLabel("adminRetNextInspection")
    case "REFUND_PENDING": return AdminLabel("adminRetNextRefundPending")
    case "DISPUTED": return AdminLabel("adminRetNextDisputed")
    default: return AdminLabel("adminRetNextClosed")
    }
}

/// Safety queue statuses have their own sentences (`NEW` is not an order status here).
public func safetyStatusLabel(_ status: String) -> AdminLabel? {
    switch status {
    case "NEW": return AdminLabel("adminSafetyStatusNew")
    case "UNDER_REVIEW": return AdminLabel("adminSafetyStatusReview")
    case "REMOVED": return AdminLabel("adminSafetyStatusRemoved")
    case "REJECTED": return AdminLabel("adminSafetyStatusRejected")
    default: return nil
    }
}

public func safetyReasonLabel(_ reason: String) -> AdminLabel? {
    switch reason {
    case "SCAM": return AdminLabel("adminSafetyReasonSCAM")
    case "PROHIBITED_ITEM": return AdminLabel("adminSafetyReasonPROHIBITED")
    case "COUNTERFEIT": return AdminLabel("adminSafetyReasonCOUNTERFEIT")
    case "INAPPROPRIATE": return AdminLabel("adminSafetyReasonINAPPROPRIATE")
    case "HARASSMENT": return AdminLabel("adminSafetyReasonHARASSMENT")
    case "WRONG_INFO": return AdminLabel("adminSafetyReasonWRONG")
    case "OTHER": return AdminLabel("adminSafetyReasonOTHER")
    default: return nil
    }
}

/// Classifieds statuses reuse the customer app's own sentences for the same states.
public func classifiedStatusLabel(_ status: String) -> AdminLabel? {
    switch status {
    case "PENDING": return AdminLabel("classifiedsStatusPENDING")
    case "ACTIVE": return AdminLabel("classifiedsStatusACTIVE")
    case "REJECTED": return AdminLabel("classifiedsStatusREJECTED")
    default: return nil
    }
}
