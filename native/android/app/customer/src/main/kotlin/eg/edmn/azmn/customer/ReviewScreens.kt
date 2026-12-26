package eg.edmn.azmn.customer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ReviewOptions
import eg.edmn.azmn.core.network.api.models.ReviewOptionsItemsInner
import eg.edmn.azmn.core.network.api.models.ReviewSellerRequest
import eg.edmn.azmn.core.network.reviewOptions
import eg.edmn.azmn.core.network.reviewProduct
import eg.edmn.azmn.core.network.reviewSeller
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * Writing the reviews one order earns: each item on its own, then the store once. The server says whether a review is
 * still allowed and which items already have one, so the screen never offers a second review for the same thing.
 *
 * Photos are not offered here: the picker is not in this package, and a review without photos is a complete review.
 */
@Composable
fun WriteReviewScreen(state: AppState, nav: AzmnNavigator, sellerOrderId: String) {
    var options by remember { mutableStateOf<ReviewOptions?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val orderId = java.util.UUID.fromString(sellerOrderId)

    suspend fun load() {
        failure = null
        try {
            options = state.api.reviewOptions(orderId)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(sellerOrderId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.write_review), help = stringResource(R.string.write_review_help))
        }
        val current = options
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> AzmnLoading()
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                if (!current.eligible) {
                    AzmnNotice(message = stringResource(R.string.review_after_delivery), tone = AzmnTone.Warning)
                } else {
                    AzmnNotice(message = stringResource(R.string.review_verified_note), tone = AzmnTone.Info)
                    AzmnSectionHeader(title = stringResource(R.string.rate_products))
                    current.items.forEach { item ->
                        if (item.reviewed) {
                            ReviewedRow(item)
                        } else {
                            // One key per review: a retry after a lost response must not post it twice.
                            // It lives in the composition beside the form, so every tap reuses the same key.
                            val reviewIntent = remember(item.orderItemId) { MoneyIntent() }
                            ProductReviewForm(item) { rating, title, body ->
                                scope.launch {
                                    try {
                                        options = state.api.reviewProduct(
                                            item.orderItemId,
                                            rating,
                                            title,
                                            body,
                                            reviewIntent.key,
                                        )
                                        reviewIntent.onSuccess()
                                    } catch (refused: AuthFailure) {
                                        reviewIntent.onFailure(refused.code)
                                        failure = refused.code ?: "network"
                                    } catch (_: Exception) {
                                        reviewIntent.onFailure("network")
                                        failure = "network"
                                    }
                                }
                            }
                        }
                    }
                    AzmnSectionHeader(title = stringResource(R.string.rate_store, current.storeName ?: ""))
                    if (current.sellerReviewed) {
                        AzmnCard {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = current.storeName.orEmpty(),
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                    modifier = Modifier.weight(1f),
                                )
                                AzmnStatusChip(label = stringResource(R.string.reviewed), tone = AzmnTone.Success)
                            }
                        }
                    } else {
                        // One key for the store review: a retry after a lost response must not post it twice.
                        val storeReviewIntent = remember { MoneyIntent() }
                        SellerReviewForm { rating, body ->
                            scope.launch {
                                try {
                                    options = state.api.reviewSeller(
                                        ReviewSellerRequest(sellerOrderId = orderId, rating = rating, body = body.ifBlank { null }),
                                        storeReviewIntent.key,
                                    )
                                    storeReviewIntent.onSuccess()
                                } catch (refused: AuthFailure) {
                                    storeReviewIntent.onFailure(refused.code)
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    storeReviewIntent.onFailure("network")
                                    failure = "network"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ReviewedRow(item: ReviewOptionsItemsInner) {
    AzmnCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = item.title,
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
                modifier = Modifier.weight(1f),
            )
            AzmnStatusChip(label = stringResource(R.string.reviewed), tone = AzmnTone.Success)
        }
    }
}

@Composable
private fun ProductReviewForm(
    item: ReviewOptionsItemsInner,
    onSubmit: (rating: Int, title: String?, body: String?) -> Unit,
) {
    var stars by remember { mutableStateOf(0) }
    var title by remember { mutableStateOf("") }
    var body by remember { mutableStateOf("") }
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            Text(item.title, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            StarRow(stars) { stars = it }
            AzmnField(value = title, onValueChange = { title = it }, label = stringResource(R.string.review_title_hint), maxLength = 120)
            AzmnField(
                value = body,
                onValueChange = { body = it },
                label = stringResource(R.string.review_body_hint),
                singleLine = false,
                maxLength = 3000,
            )
            AzmnPrimaryButton(
                label = stringResource(R.string.publish_review),
                enabled = stars > 0,
            ) {
                onSubmit(stars, title.trim().ifBlank { null }, body.trim().ifBlank { null })
            }
        }
    }
}

@Composable
private fun SellerReviewForm(onSubmit: (rating: Int, body: String) -> Unit) {
    var stars by remember { mutableStateOf(0) }
    var body by remember { mutableStateOf("") }
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            StarRow(stars) { stars = it }
            AzmnField(
                value = body,
                onValueChange = { body = it },
                label = stringResource(R.string.review_body_hint),
                singleLine = false,
                maxLength = 3000,
            )
            AzmnPrimaryButton(label = stringResource(R.string.publish_review), enabled = stars > 0) {
                onSubmit(stars, body.trim())
            }
        }
    }
}

/** Five stars, the number spoken for a screen reader: the rating is the only thing the server accepts, so it is picked. */
@Composable
private fun StarRow(stars: Int, onPick: (Int) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
        (1..5).forEach { index ->
            Text(
                text = if (index <= stars) StarFull else StarEmpty,
                style = AzmnType.price.toTextStyle(),
                color = if (index <= stars) AzmnColors.warning else AzmnColors.textSecondary,
                modifier = Modifier
                    .clickable { onPick(index) }
                    .padding(AzmnSpacing.xxs),
            )
        }
    }
}

/** The two star glyphs, built from code points so this file stays plain ASCII. */
private val StarFull = String(Character.toChars(0x2605))
private val StarEmpty = String(Character.toChars(0x2606))
