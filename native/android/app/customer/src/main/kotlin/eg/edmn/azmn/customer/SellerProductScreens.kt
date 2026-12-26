package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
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
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.apis.SellerApi
import eg.edmn.azmn.core.network.api.models.ListSellerProducts200ResponseItemsInner
import eg.edmn.azmn.core.network.sellerProducts
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * The catalogue as the server holds it: every product with its status word, its cheapest variant price and how much is
 * left on hand. The status filter is the server's own list of statuses, not a set this screen made up.
 */
@Composable
fun SellerProductsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var status by remember { mutableStateOf<SellerApi.StatusListSellerProducts?>(null) }
    var page by remember { mutableStateOf(1) }
    var items by remember { mutableStateOf<List<ListSellerProducts200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(true) }

    suspend fun load(next: Int) {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again. The duplicate rows
        // then collided with the list's keys and Compose threw, closing the app.
        if (loading && next > 1) return
        loading = true
        failure = null
        try {
            val result = state.api.sellerProducts(status, next)
            items = if (next == 1) result.items else (items + result.items).distinctBy { it.id }
            page = next
            more = result.items.size >= result.pageSize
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

    LaunchedEffect(status) { load(1) }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.manage_products), help = stringResource(R.string.manage_products_help))
        }
        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        ) {
            AzmnStatusChip(
                label = stringResource(R.string.product_title),
                tone = if (status == null) eg.edmn.azmn.core.design.AzmnTone.Success else eg.edmn.azmn.core.design.AzmnTone.Info,
                modifier = Modifier.clickable { status = null },
            )
            listOf(
                SellerApi.StatusListSellerProducts.LIVE,
                SellerApi.StatusListSellerProducts.DRAFT,
                SellerApi.StatusListSellerProducts.UNDER_REVIEW,
            ).forEach { option ->
                val label = productStatusLabel(option.value)?.let { stringResource(it) } ?: option.value
                AzmnStatusChip(
                    label = label,
                    tone = if (status == option) {
                        eg.edmn.azmn.core.design.AzmnTone.Success
                    } else {
                        eg.edmn.azmn.core.design.AzmnTone.Info
                    },
                    modifier = Modifier.clickable { status = option },
                )
            }
        }
        when {
            loading && items.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                AzmnLoading()
            }
            failure != null && items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load(1) } },
            )
            items.isEmpty() -> AzmnMessageState(title = stringResource(R.string.product_title))
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { product ->
                    SellerProductRow(product) {
                        nav.push(Route.Feature("seller", "product", mapOf("productId" to product.id.toString())))
                    }
                }
                if (more) {
                    item {
                        AzmnSecondaryButton(
                            label = stringResource(R.string.load_more),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = { scope.launch { load(page + 1) } },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SellerProductRow(product: ListSellerProducts200ResponseItemsInner, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(AzmnSpacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(product.titleAr, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            val onHand = product.variants.sumOf { it.stockOnHand }
            Text(
                onHand.toString(),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            val cheapest = product.variants.minOfOrNull { it.pricePiastres }
            Text(
                AzmnMoney.egp(cheapest),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
            AzmnStatusChip(
                label = productStatusLabel(product.status)?.let { stringResource(it) } ?: product.status,
                tone = productStatusTone(product.status),
            )
        }
    }
}
