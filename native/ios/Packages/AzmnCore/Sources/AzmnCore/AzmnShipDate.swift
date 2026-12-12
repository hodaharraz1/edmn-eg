import Foundation

/// The day a shipment went out, chosen by the seller instead of read off the device clock.
///
/// The app sent `Date()` (`SellerCalls.saveSellerShipment`), so a phone whose clock was wrong wrote a wrong ship date into
/// the order, and that date is what the delivery window and the late-delivery count are measured against. The server
/// refuses a date more than two days ahead (`src/server/modules/mobile/seller.ts`), so the app offers nothing later than
/// that and can never send one the server would reject. There is no lower bound: a shipment can be marked after the fact.
public enum AzmnShipDate {
    public static let maximumDaysAhead = 2

    /// The last instant the server accepts: the end of today plus two days.
    public static func latest(today: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: today)
        let lastDay = calendar.date(byAdding: .day, value: maximumDaysAhead, to: start) ?? start
        return calendar.date(byAdding: .day, value: 1, to: lastDay)?.addingTimeInterval(-1) ?? lastDay
    }

    /// Whether the server would accept this day. Compared by calendar day, because the field carries a date.
    public static func allows(_ date: Date, today: Date, calendar: Calendar = .current) -> Bool {
        calendar.startOfDay(for: date) <= calendar.startOfDay(for: latest(today: today, calendar: calendar))
    }

    /// The wire value: an ISO 8601 instant in the phone's own zone, the shape this field always carried.
    public static func iso(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        return formatter.string(from: date)
    }
}
