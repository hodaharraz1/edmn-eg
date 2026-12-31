import Foundation

/// FIX-SPEED-01: one in-memory copy of the catalog reads the app shows again and again.
///
/// Two things this buys. A screen that is reopened (back navigation, tab switch) draws what it already had instead of a
/// spinner, and a read younger than `freshSeconds` is served without touching the network at all, so the two category
/// loads on Home become one. The cache holds what the server returned, never a computed value, and it is emptied on
/// sign-out so one account never sees another's catalog.
@MainActor
final class CatalogCache {
    static let shared = CatalogCache()

    /// How long a stored read is served without asking the server again.
    static let freshSeconds: TimeInterval = 60

    private struct Entry {
        let value: Any
        let storedAt: Date
    }

    private var entries: [String: Entry] = [:]

    func value<T>(_ key: String) -> T? { entries[key]?.value as? T }

    func isFresh(_ key: String, now: Date = Date()) -> Bool {
        guard let entry = entries[key] else { return false }
        return now.timeIntervalSince(entry.storedAt) < Self.freshSeconds
    }

    func store<T>(_ value: T, for key: String, now: Date = Date()) {
        entries[key] = Entry(value: value, storedAt: now)
    }

    func clear() { entries.removeAll() }
}
