package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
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
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.SellerCoupon
import eg.edmn.azmn.core.network.api.models.SellerFlashDeal
import eg.edmn.azmn.core.network.api.models.SetSellerCouponPausedRequest
import eg.edmn.azmn.core.network.setSellerCouponPaused
import eg.edmn.azmn.core.network.sellerCoupons
import eg.edmn.azmn.core.network.sellerFlashDeals
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * The store's promotions: the coupons it has, each one pausable and resumable, and the flash deals it submitted with the
 * server's decision. Creating a coupon or a deal needs a start and an end date, and the date picker is not in this
 * package, so those two forms are not drawn rather than sending a discount with no window.
 */
@Composable
fun SellerPromotionsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var coupons by remember { mutableStateOf<List<SellerCoupon>?>(null) }
    var deals by remember { mutableStateOf<List<SellerFlashDeal>>(emptyList()) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busyId by remember { mutableStateOf<java.util.UUID?>(null) }

    suspend fun load() {
        failure = null
        try {
            coupons = state.api.sellerCoupons().items
            deals = state.api.sellerFlashDeals().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.seller_promotions), help = stringResource(R.string.seller_promotions_help))
        }
        val current = coupons
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                // `seller_promotions_screens.dart:53` passes `Icons.local_offer_outlined`.
                AzmnSectionHeader(stringResource(R.string.my_coupons), icon = AzmnIcons.LocalOfferOutlined)
                if (current.isEmpty()) {
                    Text(
                        stringResource(R.string.no_coupons_yet),
                        style = AzmnType.body.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                current.forEach { coupon ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                coupon.code,
                                style = AzmnType.cardTitle.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(
                                label = couponStatusLabel(coupon.status)?.let { stringResource(it) } ?: coupon.status,
                                tone = AzmnTone.Info,
                            )
                        }
                        AzmnKeyValue(stringResource(R.string.coupon_type), coupon.type.value)
                        coupon.percentBps?.let {
                            AzmnKeyValue(stringResource(R.string.coupon_type), (it / 100).toString() + "%")
                        }
                        coupon.fixedPiastres?.let {
                            AzmnKeyValue(stringResource(R.string.coupon_type), AzmnMoney.egp(it))
                        }
                        Text(
                            stringResource(R.string.payout_minimum, AzmnMoney.egp(coupon.minOrderPiastres)),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        Text(
                            AzmnDate.date(coupon.startsAt.toString()) + " - " + AzmnDate.date(coupon.endsAt.toString()),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        val paused = coupon.status == "PAUSED"
                        AzmnPrimaryButton(
                            label = stringResource(if (paused) R.string.resume_label else R.string.pause_label),
                            modifier = Modifier.fillMaxWidth(),
                            loading = busyId == coupon.id,
                            enabled = busyId == null && (paused || coupon.status == "ACTIVE"),
                            onClick = {
                                busyId = coupon.id
                                notice = null
                                scope.launch {
                                    try {
                                        state.api.setSellerCouponPaused(
                                            coupon.id,
                                            SetSellerCouponPausedRequest(!paused),
                                        )
                                        coupons = state.api.sellerCoupons().items
                                    } catch (refused: AuthFailure) {
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        notice = R.string.error_network
                                    } finally {
                                        busyId = null
                                    }
                                }
                            },
                        )
                    }
                }

                // `seller_promotions_screens.dart:62` passes `Icons.bolt_outlined`.
                AzmnSectionHeader(stringResource(R.string.flash_deal), icon = AzmnIcons.BoltOutlined)
                AzmnNotice(message = stringResource(R.string.flash_review_note), tone = AzmnTone.Info)
                deals.forEach { deal ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                deal.productTitleAr,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(
                                label = flashStatusLabel(deal.status)?.let { stringResource(it) } ?: deal.status,
                                tone = flashStatusTone(deal.status),
                            )
                        }
                        AzmnKeyValue(stringResource(R.string.deal_price), AzmnMoney.egp(deal.dealPricePiastres))
                        Text(
                            stringResource(R.string.flash_sold_of, deal.quantitySold, deal.quantityTotal),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        deal.decisionNote?.let { AzmnNotice(message = it, tone = AzmnTone.Warning) }
                    }
                }
            }
        }
    }
}
