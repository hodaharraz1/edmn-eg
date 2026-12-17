import Foundation

/// What a number field reads when the phone is set to Arabic or Persian. An Arabic number pad types ٠١٢٣, and `Int("٥٠٠")`
/// is nil, so a seller who typed ٤٥ got 0 or a default with no message. One table, used by every number field.
///
/// It lives here rather than in the app because `AzmnCore` is the only iOS target the workflow runs `swift test` for:
/// a rule that must hold on both platforms is worth a test on both platforms.
public enum AzmnDigits {
    /// Arabic-Indic (U+0660..) and Persian (U+06F0..) digits to Western ones, the Arabic decimal mark (U+066B) to a
    /// point, and the Arabic thousands mark (U+066C) dropped. Everything else is left as typed, letters included.
    public static func latin(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0660...0x0669: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0x0660 + 0x30)!)
            case 0x06F0...0x06F9: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0x06F0 + 0x30)!)
            case 0x066B: out.append(".")
            case 0x066C: break
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
