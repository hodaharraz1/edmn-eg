import SwiftUI

/// What a feature screen gets: the router, the app model and nothing else.
struct FeatureEnv {
    let router: AzmnRouter
    let model: AppModel
}

/// A group of screens that a later package owns. A package replaces its own stub file and adds nothing to the shell; the
/// list below already names every feature.
@MainActor
protocol AzmnFeature {
    var id: String { get }
    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView
}

@MainActor
enum FeatureRegistry {
    static let features: [any AzmnFeature] = [
        WalletFeature(),
        CartFeature(),
        OrdersFeature(),
        ClassifiedsFeature(),
        MessagesFeature(),
        NotificationsFeature(),
        DealsFeature(),
        ReturnsFeature(),
        DisputesFeature(),
        SellerFeature(),
        AccountFeature(),
        PaymentsFeature(),
    ]

    static func find(_ id: String) -> (any AzmnFeature)? { features.first { $0.id == id } }
}
