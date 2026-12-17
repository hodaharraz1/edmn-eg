package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The three shapes the endpoint takes, checked against the server's own rules before the request leaves the phone. */
class AzmnReceivingAccountTest {
    private fun bank(
        holder: String = "محمد احمد علي",
        bank: String = "بنك مصر",
        number: String = "",
        iban: String = "",
    ) = AzmnReceivingInput("BANK_ACCOUNT", holder, bankName = bank, accountNumber = number, iban = iban)

    @Test
    fun `the holder name is the same rule for every shape`() {
        assertEquals(AzmnReceivingProblem.HolderName, azmnReceivingProblem(bank(holder = "علي")))
        assertEquals(AzmnReceivingProblem.HolderName, azmnReceivingProblem(bank(holder = "      ")))
        assertEquals(
            AzmnReceivingProblem.HolderName,
            azmnReceivingProblem(AzmnReceivingInput("INSTAPAY", "a", instapayAddress = "name@instapay")),
        )
    }

    @Test
    fun `a bank needs a name and a number or an iban`() {
        assertEquals(AzmnReceivingProblem.BankName, azmnReceivingProblem(bank(bank = "")))
        assertEquals(AzmnReceivingProblem.BankAccountMissing, azmnReceivingProblem(bank()))
        assertNull(azmnReceivingProblem(bank(number = "123456")))
        assertNull(azmnReceivingProblem(bank(iban = "EG380019000500000000263180002")))
        assertEquals(AzmnReceivingProblem.Iban, azmnReceivingProblem(bank(iban = "EG123")))
        assertEquals(AzmnReceivingProblem.AccountNumber, azmnReceivingProblem(bank(number = "12")))
        assertEquals(AzmnReceivingProblem.AccountNumber, azmnReceivingProblem(bank(number = "12ab34")))
    }

    @Test
    fun `an instapay address is a handle or an egyptian mobile`() {
        val good = AzmnReceivingInput("INSTAPAY", "محمد احمد علي", instapayAddress = "name@instapay")
        assertNull(azmnReceivingProblem(good))
        assertNull(azmnReceivingProblem(good.copy(instapayAddress = "Name@InstaPay")))
        assertNull(azmnReceivingProblem(good.copy(instapayAddress = "01012345678")))
        assertNull(azmnReceivingProblem(good.copy(instapayAddress = "+201012345678")))
        assertEquals(AzmnReceivingProblem.InstapayAddress, azmnReceivingProblem(good.copy(instapayAddress = "abc")))
        assertEquals(AzmnReceivingProblem.InstapayAddress, azmnReceivingProblem(good.copy(instapayAddress = "03012345678")))
    }

    @Test
    fun `a wallet needs a provider and a long enough number`() {
        val good = AzmnReceivingInput(
            "MOBILE_WALLET",
            "محمد احمد علي",
            walletProvider = "فودافون كاش",
            walletNumber = "01012345678",
        )
        assertNull(azmnReceivingProblem(good))
        assertEquals(AzmnReceivingProblem.WalletProvider, azmnReceivingProblem(good.copy(walletProvider = "")))
        assertEquals(AzmnReceivingProblem.WalletNumber, azmnReceivingProblem(good.copy(walletNumber = "12345")))
        assertEquals(AzmnReceivingProblem.WalletNumber, azmnReceivingProblem(good.copy(walletNumber = "0101234567x")))
    }

    @Test
    fun `arabic digits are read before the check`() {
        val good = AzmnReceivingInput(
            "MOBILE_WALLET",
            "محمد احمد علي",
            walletProvider = "فودافون كاش",
            walletNumber = "\u0660\u0661\u0660\u0661\u0662\u0663\u0664\u0665\u0666\u0667\u0668",
        )
        assertNull(azmnReceivingProblem(good))
        assertNull(azmnReceivingProblem(bank(number = "\u0661\u0662\u0663\u0664\u0665\u0666")))
    }
}
