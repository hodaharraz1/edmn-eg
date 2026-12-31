import Foundation

/// What is wrong with a receiving account before it is sent, or nil when the server will accept it. The rules are the
/// server's own (`src/server/modules/identity/receiving.ts:33-70`), copied here so the seller is told before the request
/// leaves the phone; the server still decides, and its refusal is shown as it came.
public enum AzmnReceivingProblem: Equatable, Sendable {
    case holderName
    case bankName
    case bankAccountMissing
    case iban
    case accountNumber
    case instapayAddress
    case walletProvider
    case walletNumber
}

/// One of the three shapes the endpoint takes (`BANK_ACCOUNT`, `INSTAPAY`, `MOBILE_WALLET`) and the fields it reads.
public struct AzmnReceivingInput: Equatable, Sendable {
    public var type: String
    public var holderName: String
    public var bankName: String
    public var accountNumber: String
    public var iban: String
    public var instapayAddress: String
    public var walletProvider: String
    public var walletNumber: String

    public init(
        type: String,
        holderName: String,
        bankName: String = "",
        accountNumber: String = "",
        iban: String = "",
        instapayAddress: String = "",
        walletProvider: String = "",
        walletNumber: String = ""
    ) {
        self.type = type
        self.holderName = holderName
        self.bankName = bankName
        self.accountNumber = accountNumber
        self.iban = iban
        self.instapayAddress = instapayAddress
        self.walletProvider = walletProvider
        self.walletNumber = walletNumber
    }
}

public enum AzmnReceiving {
    private static let instapayAddress = try! NSRegularExpression(pattern: "^[a-z0-9._-]+@[a-z0-9.-]+$")
    private static let egyptMobile = try! NSRegularExpression(pattern: "^(\\+20|0)?1[0125]\\d{8}$")
    private static let egyptIban = try! NSRegularExpression(pattern: "^EG\\d{27}$")
    private static let accountNumber = try! NSRegularExpression(pattern: "^\\d{6,30}$")

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    public static func problem(_ input: AzmnReceivingInput) -> AzmnReceivingProblem? {
        // Every shape asks for the holder's name, 6 to 120 characters after trimming.
        let holder = input.holderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if holder.count < 6 || holder.count > 120 { return .holderName }
        switch input.type {
        case "BANK_ACCOUNT":
            let bank = input.bankName.trimmingCharacters(in: .whitespacesAndNewlines)
            if bank.count < 2 || bank.count > 80 { return .bankName }
            let iban = AzmnDigits.latin(input.iban).replacingOccurrences(of: " ", with: "").uppercased()
            let number = AzmnDigits.latin(input.accountNumber).replacingOccurrences(of: " ", with: "")
            if iban.isEmpty && number.isEmpty { return .bankAccountMissing }
            if !iban.isEmpty && !matches(egyptIban, iban) { return .iban }
            if !number.isEmpty && !matches(accountNumber, number) { return .accountNumber }
            return nil
        case "INSTAPAY":
            let address = AzmnDigits.latin(input.instapayAddress)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if address.count < 5 || address.count > 80 { return .instapayAddress }
            if !matches(instapayAddress, address) && !matches(egyptMobile, address) { return .instapayAddress }
            return nil
        case "MOBILE_WALLET":
            let provider = input.walletProvider.trimmingCharacters(in: .whitespacesAndNewlines)
            if provider.count < 2 || provider.count > 40 { return .walletProvider }
            let number = AzmnDigits.latin(input.walletNumber).replacingOccurrences(of: " ", with: "")
            if number.count < 10 || number.count > 20 { return .walletNumber }
            if !number.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "+") }) { return .walletNumber }
            return nil
        // An unknown shape is the server's to refuse; the form never invents one.
        default:
            return nil
        }
    }
}
