import SwiftUI

/// The range the app lets the reader's text size reach, clamped exactly as the Flutter app clamps it.
///
/// `apps/customer_mobile/lib/src/app.dart:28` wraps the whole app in
/// `MediaQuery(textScaler: MediaQuery.textScalerOf(context).clamp(minScaleFactor: 0.85, maxScaleFactor: 1.35))`, so no
/// screen in the product has ever drawn text outside 85%-135% of its size. The native app keeps that range, expressed
/// as the Dynamic Type sizes that bracket it: `.xSmall` is 82% of the body size and `.xxxLarge` is 135%.
public enum AzmnTextScale {
    /// Flutter's `minScaleFactor`.
    public static let min: CGFloat = 0.85
    /// Flutter's `maxScaleFactor`.
    public static let max: CGFloat = 1.35

    /// The Dynamic Type sizes the app draws in. Applied once, at the root, by `AzmnCustomerApp`.
    public static let dynamicTypeRange: ClosedRange<DynamicTypeSize> = .xSmall ... .xxxLarge
}
