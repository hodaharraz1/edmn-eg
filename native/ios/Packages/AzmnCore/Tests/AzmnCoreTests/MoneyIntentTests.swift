import Testing
@testable import AzmnCore

/// The key a money write carries. A fresh key on a retry is a second payout, so this rule is the whole safety of the retry
/// path and nothing catches it at compile time.
@Suite("The money intent key")
struct MoneyIntentTests {
    @Test("a retry after a network failure reuses the key")
    func networkFailureKeepsTheKey() {
        var intent = MoneyIntent(key: "k1")
        intent.onFailure(code: nil)
        #expect(intent.key == "k1")
        intent.onFailure(code: "network")
        #expect(intent.key == "k1")
    }

    @Test("an attempt still running on the server keeps the key")
    func runningAttemptKeepsTheKey() {
        var intent = MoneyIntent(key: "k1")
        intent.onFailure(code: "idempotency_in_progress")
        #expect(intent.key == "k1")
    }

    @Test("a dead intent renews the key")
    func deadIntentRenews() {
        var intent = MoneyIntent(key: "k1")
        intent.onFailure(code: "conflict")
        #expect(intent.key != "k1")
        let second = intent.key
        intent.onFailure(code: "invalid_state")
        #expect(intent.key != second)
    }

    @Test("a finished action renews the key so the next one is a new intent")
    func successRenews() {
        var intent = MoneyIntent(key: "k1")
        intent.onSuccess()
        #expect(intent.key != "k1")
    }

    @Test("every other code keeps the key")
    func otherCodesKeepTheKey() {
        var intent = MoneyIntent(key: "k1")
        for code in ["validation_failed", "insufficient_balance", "insufficient_stock", "forbidden", "http_409"] {
            intent.onFailure(code: code)
            #expect(intent.key == "k1", "\(code)")
        }
    }
}
