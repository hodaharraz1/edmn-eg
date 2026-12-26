import SwiftUI

/// Manual payment. The route carries `paymentId`, which the order detail knows and a protected deal will pass the same
/// way; the screens live in PaymentViews.swift.
struct PaymentsFeature: AzmnFeature {
    let id = "payments"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "payment":
            return AnyView(PaymentView(model: env.model, paymentId: args["paymentId"] ?? ""))
        default:
            return AnyView(AzmnMessageState(titleKey: "unavailable"))
        }
    }
}
