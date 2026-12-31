import SwiftUI

/// The range the app lets the reader's text size reach.
///
/// `apps/customer_mobile/lib/src/app.dart:28` wraps the whole app in
/// `MediaQuery(textScaler: MediaQuery.textScalerOf(context).clamp(minScaleFactor: 0.85, maxScaleFactor: 1.35))`, so no
/// screen in the product has ever drawn text outside 85%-135% of its size.
///
/// iOS cannot land on 0.85 exactly. SwiftUI offers Dynamic Type as a fixed set of categories with nothing between them,
/// so the range has to be a bracket of categories, and the HIG body sizes (14/15/16/17/19/21/23 over a 17pt default) put
/// the nearest ones at 14/17 = 0.8235 and 23/17 = 1.3529. The ceiling is Flutter's 1.35 to within 0.003; the floor is
/// 0.8235, so a reader at `.xSmall` draws text three points smaller than the Flutter app draws at the same setting. That
/// gap is an accepted difference recorded on the parity issue. Closing it would mean dropping the category bracket and
/// multiplying every size in `AzmnCairo.font` by a clamped factor instead.
public enum AzmnTextScale {
    /// Flutter's `minScaleFactor`. The app draws down to `dynamicTypeFloor`, because no Dynamic Type category sits on it.
    public static let min: CGFloat = 0.85
    /// Flutter's `maxScaleFactor`.
    public static let max: CGFloat = 1.35

    /// The Dynamic Type sizes the app draws in. Applied once, at the root, by `AzmnCustomerApp`.
    public static let dynamicTypeRange: ClosedRange<DynamicTypeSize> = .xSmall ... .xxxLarge

    /// `14/17`: the HIG body size at `.xSmall` over the 17pt default. The floor the app actually draws at.
    public static let dynamicTypeFloor: CGFloat = 14.0 / 17.0
    /// `23/17`: the HIG body size at `.xxxLarge` over the 17pt default, 1.3529 against Flutter's 1.35.
    public static let dynamicTypeCeiling: CGFloat = 23.0 / 17.0
}
