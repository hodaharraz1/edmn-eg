import Foundation

/// One idempotency key per money action, held by the screen rather than minted inside the network call.
///
/// A key minted per call makes a retry a new request: the server replays only for the same key, so a payout that already
/// reached the ledger is requested again. The key is renewed when the action is done and when the server says the intent
/// itself is dead; a network failure and `idempotency_in_progress` keep it, because the first attempt may still be running.
public struct MoneyIntent: Sendable {
    public private(set) var key: String

    public init(key: String = UUID().uuidString) {
        self.key = key
    }

    /// The action finished, so the next one is a new intent.
    public mutating func onSuccess() {
        key = UUID().uuidString
    }

    public mutating func onFailure(code: String?) {
        if code == "conflict" || code == "invalid_state" {
            key = UUID().uuidString
        }
    }
}
