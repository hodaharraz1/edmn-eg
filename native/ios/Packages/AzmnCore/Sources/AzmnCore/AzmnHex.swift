import SwiftUI

/// A token colour as written in tokens.dart: `Color(0xAARRGGBB)`. Same byte order as Flutter, so a value copied from
/// tokens.dart is the same colour on both platforms without a second table to keep in sync.
public func AzmnHex(_ argb: UInt32) -> Color {
    let a = Double((argb >> 24) & 0xFF) / 255
    let r = Double((argb >> 16) & 0xFF) / 255
    let g = Double((argb >> 8) & 0xFF) / 255
    let b = Double(argb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
}
