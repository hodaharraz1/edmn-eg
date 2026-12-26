import Foundation

/// The one date formatter in the app, so a later package never writes a second one.
///
/// Same output as the Flutter `formatDateTime`: the long Arabic date, then the time after a hyphen, in the device's own
/// zone and with Arabic-Indic digits, which is what the Flutter screen shows. A missing or unparsable value gives the
/// same dash as `AzmnMoney`, so a missing figure never reads as today.
enum AzmnDate {
    private static let locale = Locale(identifier: "ar_EG")
    private static let dash = String(UnicodeScalar(0x2014)!)

    nonisolated(unsafe) private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    nonisolated(unsafe) private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter
    }()

    nonisolated(unsafe) private static let withFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    nonisolated(unsafe) private static let plain: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func date(_ iso: String?) -> String {
        guard let at = parse(iso) else { return dash }
        return dateOnlyFormatter.string(from: at)
    }

    static func dateTime(_ iso: String?) -> String {
        guard let at = parse(iso) else { return dash }
        return dateTimeFormatter.string(from: at)
    }

    static func date(_ at: Date?) -> String {
        guard let at else { return dash }
        return dateOnlyFormatter.string(from: at)
    }

    static func dateTime(_ at: Date?) -> String {
        guard let at else { return dash }
        return dateTimeFormatter.string(from: at)
    }

    private static func parse(_ iso: String?) -> Date? {
        guard let iso, !iso.isEmpty else { return nil }
        return withFraction.date(from: iso) ?? plain.date(from: iso)
    }
}
