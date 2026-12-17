import Foundation

/// What is wrong with a number a person typed, or nil when the form may send it. A field never decides this on its own:
/// the form asks, draws the message under the field and keeps the button off. No screen may turn an unusable value into
/// a default, because 0 days or 0 pounds is a value the seller never chose.
public enum AzmnNumberProblem: Equatable {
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

    /// The two ends of a day range: each end must be usable, and the low end must not pass the high one.
    public static func daysRangeProblem(min minText: String, max maxText: String) -> AzmnNumberProblem? {
        if let problem = wholeNumberProblem(minText) { return problem }
        if let problem = wholeNumberProblem(maxText) { return problem }
        let low = Int(AzmnDigits.latin(minText).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let high = Int(AzmnDigits.latin(maxText).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        return low > high ? .rangeInverted : nil
    }
}
