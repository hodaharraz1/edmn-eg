package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnReceivingInput
import eg.edmn.azmn.core.design.accountFields
import eg.edmn.azmn.core.design.AzmnReceivingProblem
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.azmnReceivingProblem
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnRadii
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListReceivingAccounts200ResponseItemsInner
import eg.edmn.azmn.core.network.archiveReceivingAccount
import eg.edmn.azmn.core.network.addReceivingAccount
import eg.edmn.azmn.core.network.receivingAccounts
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** The line under a receiving-account field. One message per problem, so the form never invents its own wording. */
@androidx.annotation.StringRes
fun receivingProblemLabel(problem: AzmnReceivingProblem): Int = when (problem) {
    AzmnReceivingProblem.HolderName -> R.string.holder_name_invalid
    AzmnReceivingProblem.BankName -> R.string.bank_name_required
    AzmnReceivingProblem.BankAccountMissing -> R.string.bank_account_missing
    AzmnReceivingProblem.Iban -> R.string.iban_invalid
    AzmnReceivingProblem.AccountNumber -> R.string.account_number_invalid
    AzmnReceivingProblem.InstapayAddress -> R.string.instapay_invalid
    AzmnReceivingProblem.WalletProvider -> R.string.wallet_provider_required
    AzmnReceivingProblem.WalletNumber -> R.string.wallet_number_invalid
}

/**
 * The accounts EDMN can transfer Protected Deal earnings to. They are encrypted on the server, verified by staff, and only
 * a verified one can receive money; the screen shows the state the server reports and never the stored numbers.
 *
 * Adding an account is not in this screen yet: the request body is a oneOf of three shapes (bank, InstaPay, mobile wallet)
 * and the generated Kotlin model collapses it into one class with every field required, which would send fields the
 * chosen shape does not have. It lands with the seller package, which owns the payout account too.
 */
@Composable
fun ReceivingAccountsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var accounts by remember { mutableStateOf<List<ListReceivingAccounts200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            accounts = state.api.receivingAccounts().items
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loading = false
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.receiving_accounts), help = stringResource(R.string.receiving_accounts_help))
        }
        when {
            loading && accounts.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            failure != null && accounts.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item { AzmnNotice(message = stringResource(R.string.receiving_accounts_note), tone = AzmnTone.Info) }
                item { AddReceivingAccountCard(state = state, onAdded = { scope.launch { load() } }) }
                if (accounts.isEmpty()) {
                    item { AzmnNotice(message = stringResource(R.string.no_receiving_accounts), tone = AzmnTone.Warning) }
                } else {
                    items(accounts, key = { it.id.toString() }) { account ->
                        // One key per account: a retry after a lost response must not archive it twice.
                        val archiveIntent = remember(account.id) { MoneyIntent() }
                        AccountCard(account) {
                            scope.launch {
                                try {
                                    state.api.archiveReceivingAccount(account.id, archiveIntent.key)
                                    archiveIntent.onSuccess()
                                    load()
                                } catch (refused: AuthFailure) {
                                    archiveIntent.onFailure(refused.code)
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    archiveIntent.onFailure("network")
                                    failure = "network"
                                }
                            }
                        }
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

/**
 * The add form. Three shapes, and only the fields of the chosen one are drawn and sent: the server's schema is a `oneOf`
 * (`receiving.ts:33-70`), so a bank account must not carry a wallet number. The checks are the server's own, run here so
 * the seller is told before the request leaves the phone; a refusal still comes back as the server's problem code.
 */
@Composable
private fun AddReceivingAccountCard(state: AppState, onAdded: () -> Unit) {
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    var type by remember { mutableStateOf("INSTAPAY") }
    var holderName by remember { mutableStateOf("") }
    var bankName by remember { mutableStateOf("") }
    var accountNumber by remember { mutableStateOf("") }
    var iban by remember { mutableStateOf("") }
    var instapayAddress by remember { mutableStateOf("") }
    var walletProvider by remember { mutableStateOf("") }
    var walletNumber by remember { mutableStateOf("") }
    var saving by remember { mutableStateOf(false) }
    var notice by remember { mutableStateOf<Int?>(null) }
    // One key per attempt: a retry after a lost response must not add the account twice.
    var intent by remember { mutableStateOf(MoneyIntent()) }

    val input = AzmnReceivingInput(
        type = type,
        holderName = holderName,
        bankName = bankName,
        accountNumber = accountNumber,
        iban = iban,
        instapayAddress = instapayAddress,
        walletProvider = walletProvider,
        walletNumber = walletNumber,
    )
    val problem = azmnReceivingProblem(input)

    if (!open) {
        AzmnSecondaryButton(
            label = stringResource(R.string.add_receiving_account),
            modifier = Modifier.fillMaxWidth(),
            onClick = { open = true },
        )
        return
    }

    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.add_receiving_account))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            listOf(
                "INSTAPAY" to R.string.instapay_address_hint,
                "MOBILE_WALLET" to R.string.wallet_number_hint,
                "BANK_ACCOUNT" to R.string.bank_account_number,
            ).forEach { (value, label) ->
                AzmnSecondaryButton(
                    label = stringResource(label),
                    modifier = Modifier.weight(1f),
                    onClick = { type = value },
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = holderName,
            onValueChange = { holderName = it },
            label = stringResource(R.string.account_holder_name),
            isError = problem == AzmnReceivingProblem.HolderName,
            supporting = if (problem == AzmnReceivingProblem.HolderName) {
                stringResource(receivingProblemLabel(AzmnReceivingProblem.HolderName))
            } else {
                null
            },
        )
        when (type) {
            "BANK_ACCOUNT" -> {
                AzmnField(
                    value = bankName,
                    onValueChange = { bankName = it },
                    label = stringResource(R.string.bank_name_required),
                    isError = problem == AzmnReceivingProblem.BankName,
                    supporting = if (problem == AzmnReceivingProblem.BankName) {
                        stringResource(receivingProblemLabel(AzmnReceivingProblem.BankName))
                    } else {
                        null
                    },
                )
                AzmnField(
                    value = accountNumber,
                    onValueChange = { accountNumber = azmnLatinDigits(it).filter { c -> c.isDigit() } },
                    label = stringResource(R.string.bank_account_number),
                    keyboardType = KeyboardType.Number,
                    isError = problem == AzmnReceivingProblem.AccountNumber ||
                        problem == AzmnReceivingProblem.BankAccountMissing,
                    supporting = when (problem) {
                        AzmnReceivingProblem.AccountNumber ->
                            stringResource(receivingProblemLabel(AzmnReceivingProblem.AccountNumber))
                        AzmnReceivingProblem.BankAccountMissing ->
                            stringResource(receivingProblemLabel(AzmnReceivingProblem.BankAccountMissing))
                        else -> null
                    },
                )
                AzmnField(
                    value = iban,
                    onValueChange = { iban = azmnLatinDigits(it).uppercase() },
                    label = stringResource(R.string.bank_iban),
                    isError = problem == AzmnReceivingProblem.Iban,
                    supporting = if (problem == AzmnReceivingProblem.Iban) {
                        stringResource(receivingProblemLabel(AzmnReceivingProblem.Iban))
                    } else {
                        null
                    },
                )
            }
            "MOBILE_WALLET" -> {
                AzmnField(
                    value = walletProvider,
                    onValueChange = { walletProvider = it },
                    label = stringResource(R.string.wallet_provider_hint),
                    isError = problem == AzmnReceivingProblem.WalletProvider,
                    supporting = if (problem == AzmnReceivingProblem.WalletProvider) {
                        stringResource(receivingProblemLabel(AzmnReceivingProblem.WalletProvider))
                    } else {
                        null
                    },
                )
                AzmnField(
                    value = walletNumber,
                    onValueChange = { walletNumber = azmnLatinDigits(it).filter { c -> c.isDigit() || c == '+' } },
                    label = stringResource(R.string.wallet_number_hint),
                    keyboardType = KeyboardType.Phone,
                    isError = problem == AzmnReceivingProblem.WalletNumber,
                    supporting = if (problem == AzmnReceivingProblem.WalletNumber) {
                        stringResource(receivingProblemLabel(AzmnReceivingProblem.WalletNumber))
                    } else {
                        null
                    },
                )
            }
            else -> {
                AzmnField(
                    value = instapayAddress,
                    onValueChange = { instapayAddress = it },
                    label = stringResource(R.string.instapay_address_hint),
                    isError = problem == AzmnReceivingProblem.InstapayAddress,
                    supporting = if (problem == AzmnReceivingProblem.InstapayAddress) {
                        stringResource(receivingProblemLabel(AzmnReceivingProblem.InstapayAddress))
                    } else {
                        null
                    },
                )
            }
        }
        notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
        Spacer(Modifier.height(AzmnSpacing.xs))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AzmnSecondaryButton(
                label = stringResource(R.string.cancel),
                modifier = Modifier.weight(1f),
                onClick = { open = false },
            )
            AzmnPrimaryButton(
                label = stringResource(R.string.save),
                modifier = Modifier.weight(1f),
                loading = saving,
                enabled = problem == null,
                onClick = {
                    if (problem != null || saving) return@AzmnPrimaryButton
                    saving = true
                    notice = null
                    scope.launch {
                        try {
                            state.api.addReceivingAccount(input.accountFields(), intent.key)
                            intent.onSuccess()
                            intent = MoneyIntent()
                            open = false
                            onAdded()
                        } catch (refused: AuthFailure) {
                            intent.onFailure(refused.code)
                            notice = errorText(refused.code)
                        } catch (_: Exception) {
                            intent.onFailure("network")
                            notice = R.string.error_network
                        } finally {
                            saving = false
                        }
                    }
                },
            )
        }
    }
}

@Composable
private fun AccountCard(account: ListReceivingAccounts200ResponseItemsInner, onArchive: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .padding(AzmnSpacing.md),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(account.label, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                Text(account.holderName, style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
                Text(AzmnDate.dateTime(account.createdAt?.toString()), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
            AzmnStatusChip(label = stringResource(accountStatusText(account.status)), tone = accountStatusTone(account.status))
        }
        account.reviewNote?.let {
            Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.error)
        }
        if (account.status.uppercase() != "ARCHIVED") {
            AzmnSecondaryButton(
                label = stringResource(R.string.remove_account),
                modifier = Modifier.fillMaxWidth(),
                onClick = onArchive,
            )
        }
    }
}

internal fun accountStatusText(status: String): Int = when (status.uppercase()) {
    "VERIFIED" -> R.string.account_verified
    "PENDING", "SUBMITTED" -> R.string.account_under_review
    "REJECTED" -> R.string.account_rejected
    "NEEDS_INFO" -> R.string.account_needs_info
    else -> R.string.status_cancelled
}

internal fun accountStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "VERIFIED" -> AzmnTone.Success
    "REJECTED" -> AzmnTone.Danger
    "PENDING", "SUBMITTED", "NEEDS_INFO" -> AzmnTone.Warning
    else -> AzmnTone.Info
}
