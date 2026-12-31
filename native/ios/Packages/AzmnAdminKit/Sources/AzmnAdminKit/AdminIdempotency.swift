import Foundation

/**
 One key per intent, kept until the server has answered for good.

 Every admin write carries an `Idempotency-Key`. The rule the screens follow: a key belongs to an intent - "remove safety
 report r1 with this note" - not to a tap. A retry after a dropped connection must send the same key so the server
 replays its first answer instead of acting twice, so a network failure keeps the key. The key is retired only when the
 server has given a final answer: success, or one of the two refusals that mean the state the request assumed has moved
 on (`conflict`, `invalid_state`), because the next attempt is then a new intent.

 The intent string carries the parameters that make it that intent - the ids and the text - so a second note on the same
 dispute is a new intent with its own key, never a replay of the first one.

 State for the main actor, like the model that owns it: the screens are the only writers and they are all main-actor, so
 no locking is needed here.
 */
public struct AdminIdempotency: Sendable {
    private var keys: [String: String] = [:]

    public init() {}

    /// The key for `intent`: minted once, then the same string until the intent is settled.
    public mutating func key(for intent: String) -> String {
        if let existing = keys[intent] { return existing }
        let minted = newIdempotencyKey()
        keys[intent] = minted
        return minted
    }

    /// The server answered for good: the next attempt at this intent is a new intent.
    public mutating func settle(_ intent: String) {
        keys.removeValue(forKey: intent)
    }

    /// What the key does after `failure`: success (`nil`) settles it, a final refusal settles it, anything else keeps it.
    public mutating func settle(_ intent: String, failure: AdminFailure?) {
        if failure == nil || failure?.retiresIdempotencyKey == true { settle(intent) }
    }

    /// How many intents are still holding a key. The tests read it; nothing in the app needs it.
    public var pendingIntents: Int { keys.count }
}

public extension AdminFailure {
    /// The answers that end an intent: the state the request assumed has moved on, so the next attempt is a new intent.
    var retiresIdempotencyKey: Bool { code == "conflict" || code == "invalid_state" }
}
