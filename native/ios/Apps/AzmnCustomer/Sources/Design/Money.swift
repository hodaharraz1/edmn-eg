import Foundation

/// EGP amounts from piastres, the same rules as Flutter's `formatEgp` (`packages/edmn_core/lib/src/money/money.dart:20-39`)
/// and the Android `AzmnMoney`: whole pounds grouped in threes, a fraction only when there are piastres (one digit on a
/// ten-piastre step, two otherwise, and `fixed` always two), the currency word after the number in Arabic and `EGP`
/// before it in English, a minus in front for a negative amount, and a dash for an unknown one so a missing figure never
/// reads as zero.
///
/// The currency word and the dash are built from code points, not typed, so this file stays plain ASCII.
enum AzmnMoney {
    private static let currency = String(String.UnicodeScalarView(
        [0x062C, 0x002E, 0x0645].compactMap { UnicodeScalar($0) }
    ))
    private static let dash = String(UnicodeScalar(0x2014)!)

    static func egp(_ piastres: Int?, fixed: Bool = false) -> String {
        guard let piastres else { return dash }
        let absolute = abs(piastres)
        let whole = absolute / 100
        let cents = absolute % 100
        let fraction: String
        if fixed {
            fraction = "." + String(format: "%02d", locale: appNumberLocale, cents)
        } else if cents == 0 {
            fraction = ""
        } else if cents % 10 == 0 {
            fraction = "." + String(cents / 10)
        } else {
            fraction = "." + String(format: "%02d", locale: appNumberLocale, cents)
        }
        let sign = piastres < 0 ? "-" : ""
        let number = "\(sign)\(group(whole))\(fraction)"
        return AppLanguage.current == AppLanguage.english ? "EGP \(number)" : "\(number) \(currency)"
    }

    private static func group(_ value: Int) -> String {
        let digits = Array(String(value))
        if digits.count <= 3 { return String(digits) }
        var out: [Character] = []
        for (offset, digit) in digits.reversed().enumerated() {
            if offset > 0, offset % 3 == 0 { out.append(",") }
            out.append(digit)
        }
        return String(out.reversed())
    }
}
