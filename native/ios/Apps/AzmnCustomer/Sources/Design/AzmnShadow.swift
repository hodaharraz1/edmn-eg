import AzmnCore
import SwiftUI

/// `EdmnShadows.card` and `EdmnShadows.floating`, converted from Flutter's `BoxShadow` to SwiftUI's `.shadow`.
///
/// Flutter's blur radius is a CSS-style sigma, so the SwiftUI radius is `blur * 0.57735 + 0.5`: 12 becomes 7.4 and 20
/// becomes 12. The colours are the board's: `0x0F0B1340` (6% navy) for a card, `0x1F0B1340` (12%) for a floating bar.
/// The shadow goes on the filled shape, never on the view that holds it, so a transparent gap does not cast one.
extension View {
    /// `EdmnShadows.card`: 0x0F0B1340, blur 12, offset (0, 4).
    func azmnCardShadow() -> some View {
        shadow(color: AzmnColors.sunburstText.opacity(0.059), radius: 7.4, x: 0, y: 4)
    }

    /// `EdmnShadows.floating`: 0x1F0B1340, blur 20, offset (0, 6). The tab bar and the floating bars use it.
    func azmnFloatingShadow() -> some View {
        shadow(color: AzmnColors.sunburstText.opacity(0.122), radius: 12, x: 0, y: 6)
    }
}
