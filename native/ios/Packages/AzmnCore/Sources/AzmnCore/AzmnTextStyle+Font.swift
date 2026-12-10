import SwiftUI

public extension AzmnTextStyle {
    /// The SwiftUI font for a type token. Size and weight come from tokens.dart.
    var font: Font { AzmnCairo.font(size: size, weight: weight) }

    /// SwiftUI has no line-height property: a view applies this as `.lineSpacing(_:)` so the token's line box holds.
    var lineSpacing: CGFloat { max(0, lineHeight - size) }
}
