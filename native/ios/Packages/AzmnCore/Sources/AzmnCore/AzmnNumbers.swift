import Foundation

/// What is wrong with a number a person typed, or nil when the form may send it. A field never decides this on its own:
/// the form asks, draws the message under the field and keeps the button off. No screen may turn an unusable value into
/// a default, because 0 days or 0 pounds is a value the seller never chose.
public enum AzmnNumberProblem: Equatable, Sendable {
    case empty
    case notANumber
    case tooSmall
    case rangeInverted
}

public enum AzmnNumbers {
    /// A whole number the form needs, at least `minimum`. Days and quantities are this.
    public static func wholeNumberProblem(_ text: String, minimum: Int = 1) -> AzmnNumberProblem? {
        let trimmed = AzmnDigits.latin(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        guard let value = Int(trimmed) else { return .notANumber }
        if value < minimum { return .tooSmall }
        return nil
    }

    /// An amount of money, which may carry two decimals. `allowZero` is false where zero is not a real answer.
    public static func amountProblem(_ text: String, allowZero: Bool = true) -> AzmnNumberProblem? {
        let trimmed = AzmnDigits.latin(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        guard let value = Double(trimmed) else { return .notANumber }
        if value < 0 { return .tooSmall }
        if !allowZero && value == 0 { return .tooSmall }
        return nil
    }

    /// The amount problem for a field that has not been touched yet: a form nobody has typed in is not an error, so the
    /// message waits for the first keystroke while the button stays off because the value is still unusable.
    public static func touchedAmountProblem(
        _ text: String,
        touched: Bool,
        allowZero: Bool = false
    ) -> AzmnNumberProblem? {
        if !touched && text.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        return amountProblem(text, allowZero: allowZero)
    }

    /// One governorate's shipping numbers as the form holds them, before they are written to the row.
    public struct ShippingNumbers: Equatable {
        public let enabled: Bool
        public let fee: String
        public let minDays: String
        public let maxDays: String

        public init(enabled: Bool, fee: String, minDays: String, maxDays: String) {
            self.enabled = enabled
            self.fee = fee
            self.minDays = minDays
            self.maxDays = maxDays
        }
    }

    /// The first problem among the rows that are switched on. A switched-off row is not sent, so a half-typed number in
    /// it must not block the save; a switched-on row must be complete.
    public static func shippingProblem(_ rows: [ShippingNumbers]) -> AzmnNumberProblem? {
        for row in rows where row.enabled {
            if let problem = amountProblem(row.fee) { return problem }
            if let problem = daysRangeProblem(min: row.minDays, max: row.maxDays) { return problem }
        }
        return nil
    }

    /// The two ends of a day range: each end must be usable, and the low end must not pass the high one.
    public static func daysRangeProblem(min minText: String, max maxText: String) -> AzmnNumberProblem? {
        if let problem = wholeNumberProblem(minText) { return problem }
        if let problem = wholeNumberProblem(maxText) { return problem }
        let low = Int(AzmnDigits.latin(minText).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let high = Int(AzmnDigits.latin(maxText).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        return low > high ? .rangeInverted : nil
    }
}
