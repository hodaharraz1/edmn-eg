import Foundation

/// The money the buyer approves at checkout, and the one key that covers the attempt.
///
/// Both rules lived inside the checkout view, where no test could reach them. They are here because a wrong total is a
/// wrong charge and a fresh key on a retry is a second order.
public enum CheckoutMoney {
    /// The server's own total: the cart's grand total plus the cash-on-delivery collection fee when that is the chosen
    /// method. This is the number the screen prints and the number the order carries as its expected total.
    public static func totalPiastres(grandTotalPiastres: Int, codFeePiastres: Int, method: String?) -> Int {
        grandTotalPiastres + (method == "COD" ? codFeePiastres : 0)
    }

    /// Real money is off on this environment, so the checkout says so before the buyer pays, as Flutter does.
    public static func showsTestMoneyNotice(realMoneyEnabled: Bool) -> Bool {
        !realMoneyEnabled
    }

    /// Cash on delivery carries a collection fee the buyer pays the courier, so it is drawn as its own line above the
    /// total, exactly as the Flutter checkout draws it.
    public static func showsCodFee(method: String?, codFeePiastres: Int) -> Bool {
        method == "COD" && codFeePiastres > 0
    }
}

/// One key per checkout intent, not per tap. A retry after a lost response has to reuse the key, or the server cannot tell
/// the second attempt from a second order.
public struct CheckoutIntent: Sendable {
    public private(set) var key: String

    public init(key: String = UUID().uuidString) {
        self.key = key
    }

    public mutating func renew() {
        key = UUID().uuidString
    }

    /// Only a moved quote renews the key, exactly as Flutter does: the server's own `conflict` and `invalid_state`.
    /// Every other code keeps it, and so does a network failure. The status alone cannot decide: one 409 carries both
    /// `conflict` and `idempotency_in_progress`, and renewing on the second lets a still-running attempt become a second
    /// order.
    public mutating func onFailure(code: String?) {
        if code == "conflict" || code == "invalid_state" {
            renew()
        }
    }
}
