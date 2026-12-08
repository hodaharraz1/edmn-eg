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
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListReceivingAccounts200ResponseItemsInner
import eg.edmn.azmn.core.network.archiveReceivingAccount
import eg.edmn.azmn.core.network.receivingAccounts
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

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
            ScreenTitle(stringResource(R.string.receiving_accounts))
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
