import Testing
@testable import AzmnCore

/// The checkout's money rules: the total the buyer approves (cash-on-delivery fee included), the fee's own line, and the
/// key that keeps a retry from becoming a second order. The Flutter client does the same (`checkout_screen.dart`,
/// `common/ui.dart`); a wrong branch here charges the wrong number or places the order twice.

@Test func theCashOnDeliveryFeeIsInTheTotalOnlyForCashOnDelivery() {
    #expect(CheckoutMoney.totalPiastres(grandTotalPiastres: 245_500, codFeePiastres: 5_000, method: "COD") == 250_500)
    #expect(CheckoutMoney.totalPiastres(grandTotalPiastres: 245_500, codFeePiastres: 5_000, method: "INSTAPAY") == 245_500)
    #expect(CheckoutMoney.totalPiastres(grandTotalPiastres: 245_500, codFeePiastres: 5_000, method: nil) == 245_500)
    #expect(CheckoutMoney.totalPiastres(grandTotalPiastres: 245_500, codFeePiastres: 0, method: "COD") == 245_500)
}

@Test func theFeeLineIsDrawnOnlyForCashOnDeliveryAndOnlyWhenItIsNotZero() {
    #expect(CheckoutMoney.showsCodFee(method: "COD", codFeePiastres: 5_000))
    #expect(!CheckoutMoney.showsCodFee(method: "COD", codFeePiastres: 0))
    #expect(!CheckoutMoney.showsCodFee(method: "INSTAPAY", codFeePiastres: 5_000))
    #expect(!CheckoutMoney.showsCodFee(method: nil, codFeePiastres: 5_000))
}

@Test func anIntentKeepsItsKeyForEveryRetry() {
    let intent = CheckoutIntent(key: "key-1")
    #expect(intent.key == "key-1")
    #expect(intent.key == "key-1")
}

@Test func aNetworkFailureKeepsTheKeyAndAMovedQuoteRenewsIt() {
    var intent = CheckoutIntent(key: "key-1")
    intent.onFailure(code: "network")
    #expect(intent.key == "key-1")
    intent.onFailure(code: nil)
    #expect(intent.key == "key-1")
    intent.onFailure(code: "rate_limited")
    #expect(intent.key == "key-1")
    intent.onFailure(code: "http_409")
    #expect(intent.key != "key-1")
    let afterConflict = intent.key
    intent.onFailure(code: "validation")
    #expect(intent.key != afterConflict)
}

@Test func twoIntentsNeverShareAKey() {
    #expect(CheckoutIntent().key != CheckoutIntent().key)
}
