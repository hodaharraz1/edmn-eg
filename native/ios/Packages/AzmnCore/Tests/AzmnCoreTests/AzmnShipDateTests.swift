import Foundation
import Testing
@testable import AzmnCore

/// The ship date the seller picks: today by default, never more than two days ahead (the server's own limit), and no lower
/// bound because a shipment is often marked after it went out.

private let calendar = Calendar(identifier: .gregorian)
private func day(_ offset: Int) -> Date {
    let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10))!
    return calendar.date(byAdding: .day, value: offset, to: base)!
}

@Test func todayAndTheTwoDaysAheadAreAccepted() {
    let today = day(0)
    #expect(AzmnShipDate.allows(day(0), today: today, calendar: calendar))
    #expect(AzmnShipDate.allows(day(1), today: today, calendar: calendar))
    #expect(AzmnShipDate.allows(day(2), today: today, calendar: calendar))
}

@Test func theThirdDayAheadIsRefusedBecauseTheServerRefusesIt() {
    #expect(!AzmnShipDate.allows(day(3), today: day(0), calendar: calendar))
}

@Test func aDayInThePastIsAccepted() {
    #expect(AzmnShipDate.allows(day(-30), today: day(0), calendar: calendar))
}

@Test func theLatestIsTheEndOfTheSecondDayAhead() {
    let latest = AzmnShipDate.latest(today: day(0), calendar: calendar)
    #expect(calendar.startOfDay(for: latest) == calendar.startOfDay(for: day(2)))
}

@Test func theWireValueIsISO8601() {
    let value = AzmnShipDate.iso(day(0), timeZone: TimeZone(identifier: "Africa/Cairo")!)
    #expect(value.hasPrefix("2026-12-12T"))
    #expect(value.hasSuffix("+02:00"))
}
