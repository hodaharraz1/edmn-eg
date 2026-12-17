import XCTest
@testable import AzmnCore

/// The same cases the Android `AzmnReceivingAccountTest` pins: the three shapes, the server's own rules.
final class AzmnReceivingAccountTests: XCTestCase {
    private func bank(holder: String = "محمد احمد علي", bank: String = "بنك مصر", number: String = "", iban: String = "")
        -> AzmnReceivingInput {
        AzmnReceivingInput(type: "BANK_ACCOUNT", holderName: holder, bankName: bank, accountNumber: number, iban: iban)
    }

    func testTheHolderNameIsTheSameRuleForEveryShape() {
        XCTAssertEqual(AzmnReceiving.problem(bank(holder: "علي")), .holderName)
        XCTAssertEqual(AzmnReceiving.problem(bank(holder: "      ")), .holderName)
        XCTAssertEqual(
            AzmnReceiving.problem(AzmnReceivingInput(type: "INSTAPAY", holderName: "a", instapayAddress: "name@instapay")),
            .holderName
        )
    }

    func testABankNeedsANameAndANumberOrAnIban() {
        XCTAssertEqual(AzmnReceiving.problem(bank(bank: "")), .bankName)
        XCTAssertEqual(AzmnReceiving.problem(bank()), .bankAccountMissing)
        XCTAssertNil(AzmnReceiving.problem(bank(number: "123456")))
        XCTAssertNil(AzmnReceiving.problem(bank(iban: "EG380019000500000000263180002")))
        XCTAssertEqual(AzmnReceiving.problem(bank(iban: "EG123")), .iban)
        XCTAssertEqual(AzmnReceiving.problem(bank(number: "12")), .accountNumber)
        XCTAssertEqual(AzmnReceiving.problem(bank(number: "12ab34")), .accountNumber)
    }

    func testAnInstapayAddressIsAHandleOrAnEgyptianMobile() {
        let good = AzmnReceivingInput(type: "INSTAPAY", holderName: "محمد احمد علي", instapayAddress: "name@instapay")
        XCTAssertNil(AzmnReceiving.problem(good))
        XCTAssertNil(AzmnReceiving.problem(AzmnReceivingInput(type: "INSTAPAY", holderName: "محمد احمد علي", instapayAddress: "Name@InstaPay")))
        XCTAssertNil(AzmnReceiving.problem(AzmnReceivingInput(type: "INSTAPAY", holderName: "محمد احمد علي", instapayAddress: "01012345678")))
        XCTAssertNil(AzmnReceiving.problem(AzmnReceivingInput(type: "INSTAPAY", holderName: "محمد احمد علي", instapayAddress: "+201012345678")))
        XCTAssertEqual(
            AzmnReceiving.problem(AzmnReceivingInput(type: "INSTAPAY", holderName: "محمد احمد علي", instapayAddress: "abc")),
            .instapayAddress
        )
    }

    func testAWalletNeedsAProviderAndALongEnoughNumber() {
        let good = AzmnReceivingInput(
            type: "MOBILE_WALLET",
            holderName: "محمد احمد علي",
            walletProvider: "فودافون كاش",
            walletNumber: "01012345678"
        )
        XCTAssertNil(AzmnReceiving.problem(good))
        var noProvider = good
        noProvider.walletProvider = ""
        XCTAssertEqual(AzmnReceiving.problem(noProvider), .walletProvider)
        var short = good
        short.walletNumber = "12345"
        XCTAssertEqual(AzmnReceiving.problem(short), .walletNumber)
        var letters = good
        letters.walletNumber = "0101234567x"
        XCTAssertEqual(AzmnReceiving.problem(letters), .walletNumber)
    }

    func testArabicDigitsAreReadBeforeTheCheck() {
        let good = AzmnReceivingInput(
            type: "MOBILE_WALLET",
            holderName: "محمد احمد علي",
            walletProvider: "فودافون كاش",
            walletNumber: "\u{0660}\u{0661}\u{0660}\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}\u{0667}\u{0668}"
        )
        XCTAssertNil(AzmnReceiving.problem(good))
        XCTAssertNil(AzmnReceiving.problem(bank(number: "\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}")))
    }
}
