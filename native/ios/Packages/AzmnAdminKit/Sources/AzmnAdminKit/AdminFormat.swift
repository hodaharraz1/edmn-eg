import Foundation

/**
 Money, time and dates, formatted exactly as the web's `formatEGP`, Flutter's `formatEgp` and the Android admin app do:
 Western digits, `,` grouping, up to two decimals with trailing zeros dropped, then the Arabic pound suffix (or `EGP `
 in English). Integer arithmetic only - no Double ever touches money - and null prints the dash the app uses.
 */
public enum AdminFormat {
    private static let suffix: String = {
        let scalars = [0x62C, 0x2E, 0x645].map { UnicodeScalar($0)! }
        return String(String.UnicodeScalarView(scalars))
    }()

    private static let dash: String = String(UnicodeScalar(0x2014)!)

    public static func egp(_ piastres: Int?, languageCode: String = "ar", fixed: Bool = false) -> String {
        guard let piastres else { return dash }
        let negative = piastres < 0
        let absolute = abs(piastres)
        let whole = absolute / 100
        let cents = absolute % 100
        var number = group(String(whole))
        if fixed {
            number += "." + pad(cents)
        } else if cents != 0 {
            number += cents % 10 == 0 ? "." + String(cents / 10) : "." + pad(cents)
        }
        if negative { number = "-" + number }
        return languageCode == "en" ? "EGP " + number : number + " " + suffix
    }

    private static func pad(_ cents: Int) -> String { cents < 10 ? "0" + String(cents) : String(cents) }

    private static func group(_ digits: String) -> String {
        var out = ""
        for (offset, character) in digits.enumerated() {
            if offset > 0 && (digits.count - offset) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return out
    }

    private static func formatter(_ pattern: String, _ zone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = pattern
        return formatter
    }

    /// The detail screens' `fmtTime`: local time, `yyyy-MM-dd HH:mm`, empty when there is no value.
    public static func time(_ value: Date?, zone: TimeZone = .current) -> String {
        guard let value else { return "" }
        return formatter("yyyy-MM-dd HH:mm", zone).string(from: value)
    }

    /// The list rows' day only.
    public static func date(_ value: Date?, zone: TimeZone = .current) -> String {
        guard let value else { return "" }
        return formatter("yyyy-MM-dd", zone).string(from: value)
    }
}
