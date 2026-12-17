package eg.edmn.azmn.core.design

/**
 * What is wrong with a receiving account before it is sent, or null when the server will accept it. The rules are the
 * server's own (`src/server/modules/identity/receiving.ts:33-70`), copied here so the seller is told before the request
 * leaves the phone; the server still decides, and its refusal is shown as it came.
 */
enum class AzmnReceivingProblem {
    HolderName,
    BankName,
    BankAccountMissing,
    Iban,
    AccountNumber,
    InstapayAddress,
    WalletProvider,
    WalletNumber,
}

/** One of the three shapes the endpoint takes (`BANK_ACCOUNT`, `INSTAPAY`, `MOBILE_WALLET`) and the fields it reads. */
data class AzmnReceivingInput(
    val type: String,
    val holderName: String,
    val bankName: String = "",
    val accountNumber: String = "",
    val iban: String = "",
    val instapayAddress: String = "",
    val walletProvider: String = "",
    val walletNumber: String = "",
)

private val INSTAPAY_ADDRESS = Regex("^[a-z0-9._-]+@[a-z0-9.-]+$")
private val EGYPT_MOBILE = Regex("^(\\+20|0)?1[0125]\\d{8}$")
private val EGYPT_IBAN = Regex("^EG\\d{27}$")
private val ACCOUNT_NUMBER = Regex("^\\d{6,30}$")

fun azmnReceivingProblem(input: AzmnReceivingInput): AzmnReceivingProblem? {
    // Every shape asks for the holder's name, 6 to 120 characters after trimming.
    if (input.holderName.trim().length !in 6..120) return AzmnReceivingProblem.HolderName
    return when (input.type) {
        "BANK_ACCOUNT" -> {
            if (input.bankName.trim().length !in 2..80) return AzmnReceivingProblem.BankName
            val iban = azmnLatinDigits(input.iban).replace(" ", "").uppercase()
            val number = azmnLatinDigits(input.accountNumber).replace(" ", "")
            if (iban.isEmpty() && number.isEmpty()) return AzmnReceivingProblem.BankAccountMissing
            if (iban.isNotEmpty() && !EGYPT_IBAN.matches(iban)) return AzmnReceivingProblem.Iban
            if (number.isNotEmpty() && !ACCOUNT_NUMBER.matches(number)) return AzmnReceivingProblem.AccountNumber
            null
        }
        "INSTAPAY" -> {
            val address = azmnLatinDigits(input.instapayAddress).trim().lowercase()
            if (address.length !in 5..80) return AzmnReceivingProblem.InstapayAddress
            if (!INSTAPAY_ADDRESS.matches(address) && !EGYPT_MOBILE.matches(address)) {
                return AzmnReceivingProblem.InstapayAddress
            }
            null
        }
        "MOBILE_WALLET" -> {
            if (input.walletProvider.trim().length !in 2..40) return AzmnReceivingProblem.WalletProvider
            val number = azmnLatinDigits(input.walletNumber).replace(" ", "")
            if (number.length !in 10..20) return AzmnReceivingProblem.WalletNumber
            if (!number.all { it.isDigit() || it == '+' }) return AzmnReceivingProblem.WalletNumber
            null
        }
        // An unknown shape is the server's to refuse; the form never invents one.
        else -> null
    }
}

/**
 * The body's `account` object for the chosen shape: only that shape's fields, read the way the check above reads them
 * (Western digits, no spaces in numbers, the IBAN upper-cased, the InstaPay address lower-cased), so what is sent is what
 * was checked. A bank account sends whichever of the number and the IBAN it has; the server takes either on its own.
 */
fun AzmnReceivingInput.accountFields(): Map<String, String> = buildMap {
    put("type", type)
    put("holderName", holderName.trim())
    when (type) {
        "BANK_ACCOUNT" -> {
            put("bankName", bankName.trim())
            val ibanText = azmnLatinDigits(iban).replace(" ", "").uppercase()
            val number = azmnLatinDigits(accountNumber).replace(" ", "")
            if (ibanText.isNotEmpty()) put("iban", ibanText)
            if (number.isNotEmpty()) put("accountNumber", number)
        }
        "INSTAPAY" -> put("instapayAddress", azmnLatinDigits(instapayAddress).trim().lowercase())
        "MOBILE_WALLET" -> {
            put("walletProvider", walletProvider.trim())
            put("walletNumber", azmnLatinDigits(walletNumber).replace(" ", ""))
        }
    }
}
