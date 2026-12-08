import Foundation

/// One idempotency key per money action, held by the screen rather than minted inside the network call.
///
/// A key minted per call makes a retry a new request: the server replays only for the same key, so a payout that already
/// reached the ledger is requested again. The key is renewed when the action is done and when the server says the intent
/// itself is dead; a network failure and `idempotency_in_progress` keep it, because the first attempt may still be running.
/// A reference type on purpose: a SwiftUI `@State` holding a struct would hand the action a copy, and the key the copy
/// renewed would be thrown away while the screen kept the old one. Kotlin's version is a class for the same reason.
public final class MoneyIntent {
    public private(set) var key: String

    public init(key: String = UUID().uuidString) {
        self.key = key
    }

    /// The action finished, so the next one is a new intent.
    public func onSuccess() {
        key = UUID().uuidString
    }

    public func onFailure(code: String?) {
        if code == "conflict" || code == "invalid_state" {
            key = UUID().uuidString
        }
    }
}

/// The same rule under a name that does not say money: every write that carries an `Idempotency-Key` needs one key per
/// intent, renewed only when the action is done or the server says the intent is dead. Support replies, seller answers
/// and disputes follow it exactly as a payout does, so they hold one of these rather than minting a key per call.
public typealias IdempotencyIntent = MoneyIntent
