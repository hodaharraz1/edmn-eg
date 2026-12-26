package eg.edmn.azmn.feature.classifieds

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.*
import eg.edmn.azmn.core.network.*
import eg.edmn.azmn.core.network.api.models.GetClassifiedListing200Response
import eg.edmn.azmn.core.network.api.models.MyClassifiedListings200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.MyClassifiedPhoneRequests200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.SetClassifiedListingStatusRequest
import eg.edmn.azmn.core.network.api.models.DecideClassifiedPhoneRequestRequest
import eg.edmn.azmn.core.strings.R
import kotlinx.coroutines.launch
import java.util.UUID

/* -------------------------------------------------------------- listing ------------------------------------------------------------- */

/** One ad. Everything the Flutter screen shows, in the same order, with the safety warning kept above the actions. */
@Composable
fun ClassifiedsListing(env: ClassifiedsEnv, listingId: String) {
    val id = remember(listingId) { runCatching { UUID.fromString(listingId) }.getOrNull() }
    if (id == null) {
        AzmnMessageState(title = stringResource(R.string.classifieds_empty_title), body = null)
        return
    }
    val (state, retry) = rememberLoad(id) { env.api.classifiedListing(id, env.installationId) }
    var listing by remember(id) { mutableStateOf<GetClassifiedListing200Response?>(null) }
    var notice by remember(id) { mutableStateOf<String?>(null) }
    var noticeTone by remember(id) { mutableStateOf(AzmnTone.Success) }
    var busy by remember(id) { mutableStateOf(false) }
    var showReport by remember(id) { mutableStateOf(false) }
    // The reasons come from the server (code + label): the report body takes one of its seven codes, not display text.
    var reportReasons by remember(id) { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var reasonsLoading by remember(id) { mutableStateOf(false) }
    var reasonsFailed by remember(id) { mutableStateOf(false) }
    var favoriteKey by remember(id) { mutableStateOf(UUID.randomUUID().toString()) }
    var phoneKey by remember(id) { mutableStateOf(UUID.randomUUID().toString()) }
    var messageKey by remember(id) { mutableStateOf(UUID.randomUUID().toString()) }
    val scope = rememberCoroutineScope()
    val loadReportReasons: () -> Unit = {
        if (!reasonsLoading) {
            reasonsLoading = true
            reasonsFailed = false
            scope.launch {
                try {
                    reportReasons = env.api.reportReasons().items.map { it.code.value to it.label }
                } catch (failed: Exception) {
                    reasonsFailed = true
                }
                reasonsLoading = false
            }
        }
    }

    LaunchedEffect(state.value) {
        val ready = state.value
        if (ready is Load.Ready) listing = ready.value
    }

    val shown = listing
    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(
            title = shown?.categoryLabel ?: stringResource(R.string.classifieds),
            onBack = env.nav::back,
            actions = listOf(
                Icons.Filled.MoreVert to {
                    showReport = true
                    loadReportReasons()
                },
            ),
        )
        TransientNotice(notice, noticeTone) { notice = null }
        when {
            shown != null -> {
                Column(Modifier.weight(1f)) {
                    LazyColumn(
                        contentPadding = PaddingValues(AzmnSpacing.screen),
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                    ) {
                        item {
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .height(220.dp)
                                    .clip(RoundedCornerShape(AzmnRadii.card))
                                    .background(AzmnColors.subtle),
                            ) {
                                env.image(shown.images.firstOrNull() ?: shown.imageUrl, Modifier.fillMaxSize())
                            }
                        }
                        item {
                            Text(shown.title, style = AzmnType.section.toTextStyle(), color = AzmnColors.textPrimary)
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(AzmnMoney.egp(shown.pricePiasters), style = AzmnType.priceLarge.toTextStyle(), color = AzmnColors.primary)
                                if (shown.negotiable) {
                                    Spacer(Modifier.width(AzmnSpacing.xs))
                                    Text(stringResource(R.string.classifieds_negotiable), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                                }
                                Spacer(Modifier.weight(1f))
                                StatusChip(shown.status)
                            }
                            if (shown.specLine.isNotEmpty()) {
                                Text(shown.specLine, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                            }
                        }
                        item {
                            AzmnCard(padding = AzmnSpacing.md) {
                                Column {
                                    Text(stringResource(R.string.classifieds_location), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                                    Text(
                                        listOf(shown.area, shown.governorateName).filter { it.isNotEmpty() }.joinToString(" - "),
                                        style = AzmnType.body.toTextStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    val expires = shown.expiresAt
                                    if (expires != null) {
                                        Text(
                                            stringResource(R.string.classifieds_expires_at) + " " + (dayOf(expires) ?: ""),
                                            style = AzmnType.caption.toTextStyle(),
                                            color = AzmnColors.textSecondary,
                                        )
                                    }
                                }
                            }
                        }
                        if (shown.specs.isNotEmpty()) {
                            item {
                                AzmnCard(padding = AzmnSpacing.md) {
                                    Column {
                                        Text(stringResource(R.string.classifieds_specs), style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary)
                                        for (spec in shown.specs) {
                                            Row(Modifier.padding(top = AzmnSpacing.xxs)) {
                                                Text(spec.label, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary, modifier = Modifier.weight(1f))
                                                Text(spec.value, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        item {
                            Column {
                                Text(stringResource(R.string.classifieds_description), style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary)
                                Text(shown.description, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                            }
                        }
                        item {
                            AzmnCard(padding = AzmnSpacing.md) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) {
                                        Text(stringResource(R.string.classifieds_advertiser), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                                        Text(shown.advertiser.name, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                        val since = shown.advertiser.memberSince
                                        if (since != null) {
                                            Text(
                                                stringResource(R.string.classifieds_member_since) + " " + (dayOf(since) ?: ""),
                                                style = AzmnType.caption.toTextStyle(),
                                                color = AzmnColors.textSecondary,
                                            )
                                        }
                                    }
                                    // Copied to a local first: `phone` is a public property from another module, so the
                                    // compiler will not smart cast it across the null check.
                                    val phone = shown.phone
                                    if (phone != null) {
                                        Text(phone, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.primary)
                                    }
                                }
                            }
                        }
                        item {
                            AzmnNotice(message = shown.safetyWarning, tone = AzmnTone.Warning, title = stringResource(R.string.classifieds_safety_title))
                        }
                    }
                }
                ListingActions(
                    env = env,
                    listing = shown,
                    busy = busy,
                    onFavorite = {
                        busy = true
                        scope.launch {
                            try {
                                env.api.favoriteClassifiedListing(shown.id, !shown.saved, favoriteKey)
                                favoriteKey = UUID.randomUUID().toString()
                                listing = shown.copy(saved = !shown.saved)
                                notice = env.text(R.string.classifieds_saved_toast)
                                noticeTone = AzmnTone.Success
                                retry()
                            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                notice = env.text(errorStringId(refused.code))
                                noticeTone = AzmnTone.Danger
                            } finally {
                                busy = false
                            }
                        }
                    },
                    onRequestPhone = {
                        busy = true
                        scope.launch {
                            try {
                                env.api.requestClassifiedPhone(shown.id, phoneKey)
                                phoneKey = UUID.randomUUID().toString()
                                notice = env.text(R.string.classifieds_phone_request_sent)
                                noticeTone = AzmnTone.Success
                                retry()
                            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                notice = env.text(errorStringId(refused.code))
                                noticeTone = AzmnTone.Danger
                            } finally {
                                busy = false
                            }
                        }
                    },
                    onMessage = {
                        busy = true
                        scope.launch {
                            try {
                                val answer = env.api.messageClassifiedAdvertiser(shown.id, messageKey)
                                messageKey = UUID.randomUUID().toString()
                                env.nav.conversation(answer.conversationId.toString())
                            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                notice = env.text(errorStringId(refused.code))
                                noticeTone = AzmnTone.Danger
                            } finally {
                                busy = false
                            }
                        }
                    },
                )
            }
            state.value is Load.Failed -> LoadFailure((state.value as Load.Failed).code, retry)
            else -> AzmnLoading()
        }
    }
    if (showReport && shown != null) {
        ReportDialog(
            reasons = reportReasons,
            loading = reasonsLoading,
            failed = reasonsFailed,
            onRetry = loadReportReasons,
            onDismiss = { showReport = false },
            onReport = { reason, note ->
                showReport = false
                scope.launch {
                    try {
                        env.api.reportClassifiedListing(shown.id, reason, note, UUID.randomUUID().toString())
                        notice = env.text(R.string.classifieds_report_done)
                        noticeTone = AzmnTone.Success
                    } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                        notice = env.text(errorStringId(refused.code))
                        noticeTone = AzmnTone.Danger
                    }
                }
            },
        )
    }
}

@Composable
private fun ListingActions(
    env: ClassifiedsEnv,
    listing: GetClassifiedListing200Response,
    busy: Boolean,
    onFavorite: () -> Unit,
    onRequestPhone: () -> Unit,
    onMessage: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(AzmnColors.surface)
            .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        IconButton(onClick = onFavorite, enabled = !busy, modifier = Modifier.size(AzmnSizes.minTouch)) {
            Icon(
                imageVector = if (listing.saved) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = stringResource(R.string.classifieds_saved_ad),
                tint = if (listing.saved) AzmnColors.brandRed else AzmnColors.primary,
                modifier = Modifier.size(AzmnSizes.icon),
            )
        }
        if (!listing.mine) {
            Box(Modifier.weight(1f)) {
                AzmnSecondaryButton(label = stringResource(R.string.classifieds_message_advertiser), enabled = !busy, onClick = onMessage)
            }
            Box(Modifier.weight(1f)) {
                when (listing.phoneRequest) {
                    GetClassifiedListing200Response.PhoneRequest.APPROVED ->
                        AzmnPrimaryButton(label = listing.phone ?: stringResource(R.string.classifieds_request_phone), enabled = false, onClick = {})
                    GetClassifiedListing200Response.PhoneRequest.PENDING ->
                        AzmnPrimaryButton(label = stringResource(R.string.classifieds_phone_pending), enabled = false, onClick = {})
                    GetClassifiedListing200Response.PhoneRequest.DECLINED ->
                        AzmnPrimaryButton(label = stringResource(R.string.classifieds_phone_declined), enabled = false, onClick = {})
                    else ->
                        AzmnPrimaryButton(label = stringResource(R.string.classifieds_request_phone), loading = busy, onClick = onRequestPhone)
                }
            }
        }
    }
}

@Composable
private fun ReportDialog(
    reasons: List<Pair<String, String>>,
    loading: Boolean,
    failed: Boolean,
    onRetry: () -> Unit,
    onDismiss: () -> Unit,
    onReport: (reason: String, note: String?) -> Unit,
) {
    var picked by remember { mutableStateOf<String?>(null) }
    var note by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.classifieds_report), style = AzmnType.section.toTextStyle()) },
        text = {
            Column {
                when {
                    loading -> AzmnLoading()
                    failed -> {
                        Text(
                            stringResource(R.string.report_reason_load_failed),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        AzmnSecondaryButton(label = stringResource(R.string.retry), enabled = true, onClick = onRetry)
                    }
                    else -> {
                        Text(stringResource(R.string.classifieds_report_pick_reason), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                        for (reason in reasons) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { picked = reason.first }
                                    .padding(vertical = AzmnSpacing.xs),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(reason.second, style = AzmnType.body.toTextStyle(), color = if (picked == reason.first) AzmnColors.primary else AzmnColors.textPrimary, modifier = Modifier.weight(1f))
                                if (picked == reason.first) {
                                    Icon(Icons.Filled.Check, contentDescription = null, tint = AzmnColors.primary, modifier = Modifier.size(AzmnSizes.iconSm))
                                }
                            }
                        }
                        AzmnField(value = note, onValueChange = { if (it.length <= 500) note = it }, label = stringResource(R.string.classifieds_report_note))
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { picked?.let { onReport(it, note.trim().ifEmpty { null }) } }, enabled = picked != null && !loading && !failed) {
                Text(stringResource(R.string.classifieds_report))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

/* ---------------------------------------------------------------- mine --------------------------------------------------------------- */

/** My ads: the active count against the cap, a new-ad button, and each ad's five actions. */
@Composable
fun ClassifiedsMine(env: ClassifiedsEnv) {
    val (state, retry) = rememberLoad(Unit) { env.api.myClassifiedListings() }
    var notice by remember { mutableStateOf<String?>(null) }
    var noticeTone by remember { mutableStateOf(AzmnTone.Success) }
    var busy by remember { mutableStateOf(false) }
    var removeTarget by remember { mutableStateOf<MyClassifiedListings200ResponseItemsInner?>(null) }
    val scope = rememberCoroutineScope()
    val keys = remember { mutableStateMapOf<String, String>() }

    fun key(action: String, id: UUID): String = keys.getOrPut("$action:$id") { UUID.randomUUID().toString() }

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(title = stringResource(R.string.classifieds_my_ads), onBack = env.nav::back)
        TransientNotice(notice, noticeTone) { notice = null }
        when (val loaded = state.value) {
            Load.Loading -> AzmnLoading()
            is Load.Failed -> LoadFailure(loaded.code, retry)
            is Load.Ready -> LazyColumn(
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item {
                    Text(
                        stringResource(R.string.classifieds_my_ads_count, loaded.value.activeCount, loaded.value.max),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                item { AzmnPrimaryButton(label = stringResource(R.string.classifieds_new_ad), onClick = env.nav::newAd) }
                if (loaded.value.items.isEmpty()) {
                    item {
                        AzmnMessageState(
                            title = stringResource(R.string.classifieds_empty_mine_title),
                            body = stringResource(R.string.classifieds_empty_mine_message),
                        )
                    }
                }
                items(loaded.value.items, key = { it.id.toString() }) { ad ->
                    Column {
                        ListingCard(
                            title = ad.title,
                            pricePiasters = ad.pricePiasters,
                            negotiable = ad.negotiable,
                            specLine = ad.specLine,
                            place = listOf(ad.area, ad.governorateName).filter { it.isNotEmpty() }.joinToString(" - "),
                            publishedAt = dayOf(ad.publishedAt),
                            status = ad.status,
                            onClick = { env.nav.listing(ad.id.toString()) },
                        ) { modifier -> env.image(ad.imageUrl, modifier) }
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(top = AzmnSpacing.xxs),
                            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                        ) {
                            if (ad.status == ClassifiedStatus.DRAFT || ad.status == ClassifiedStatus.REJECTED) {
                                ActionChip(stringResource(R.string.classifieds_action_publish), busy) {
                                    busy = true
                                    scope.launch {
                                        try {
                                            val answer = env.api.publishClassifiedListing(ad.id, key("publish", ad.id))
                                            keys.remove("publish:${ad.id}")
                                            notice = env.text(if (answer.reviewRequired) R.string.classifieds_published_review else R.string.classifieds_published_live)
                                            noticeTone = AzmnTone.Success
                                            retry()
                                        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                            notice = env.text(errorStringId(refused.code))
                                            noticeTone = AzmnTone.Danger
                                        } finally {
                                            busy = false
                                        }
                                    }
                                }
                            }
                            if (ad.status == ClassifiedStatus.ACTIVE || ad.status == ClassifiedStatus.EXPIRED) {
                                ActionChip(stringResource(R.string.classifieds_action_renew), busy) {
                                    busy = true
                                    scope.launch {
                                        try {
                                            env.api.renewClassifiedListing(ad.id, key("renew", ad.id))
                                            keys.remove("renew:${ad.id}")
                                            notice = env.text(R.string.classifieds_renewed)
                                            noticeTone = AzmnTone.Success
                                            retry()
                                        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                            notice = env.text(errorStringId(refused.code))
                                            noticeTone = AzmnTone.Danger
                                        } finally {
                                            busy = false
                                        }
                                    }
                                }
                            }
                            if (ad.status == ClassifiedStatus.ACTIVE) {
                                val sold = if (ad.section == MyClassifiedListings200ResponseItemsInner.Section.realMinusEstate) {
                                    R.string.classifieds_action_rented to SetClassifiedListingStatusRequest.Status.RENTED
                                } else {
                                    R.string.classifieds_action_sold to SetClassifiedListingStatusRequest.Status.SOLD
                                }
                                ActionChip(stringResource(sold.first), busy) {
                                    busy = true
                                    scope.launch {
                                        try {
                                            env.api.setClassifiedListingStatus(ad.id, sold.second, key("status", ad.id))
                                            keys.remove("status:${ad.id}")
                                            notice = env.text(R.string.classifieds_status_updated)
                                            noticeTone = AzmnTone.Success
                                            retry()
                                        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                            notice = env.text(errorStringId(refused.code))
                                            noticeTone = AzmnTone.Danger
                                        } finally {
                                            busy = false
                                        }
                                    }
                                }
                            }
                            ActionChip(stringResource(R.string.classifieds_action_remove), busy) { removeTarget = ad }
                        }
                    }
                }
            }
        }
    }
    val target = removeTarget
    if (target != null) {
        AlertDialog(
            onDismissRequest = { removeTarget = null },
            title = { Text(stringResource(R.string.classifieds_remove_confirm), style = AzmnType.section.toTextStyle()) },
            confirmButton = {
                TextButton(onClick = {
                    removeTarget = null
                    busy = true
                    scope.launch {
                        try {
                            env.api.setClassifiedListingStatus(target.id, SetClassifiedListingStatusRequest.Status.REMOVED, key("remove", target.id))
                            keys.remove("remove:${target.id}")
                            notice = env.text(R.string.classifieds_status_updated)
                            noticeTone = AzmnTone.Success
                            retry()
                        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                            notice = env.text(errorStringId(refused.code))
                            noticeTone = AzmnTone.Danger
                        } finally {
                            busy = false
                        }
                    }
                }) { Text(stringResource(R.string.classifieds_action_remove)) }
            },
            dismissButton = { TextButton(onClick = { removeTarget = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ActionChip(label: String, busy: Boolean, onClick: () -> Unit) {
    Text(
        text = label,
        modifier = Modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(if (busy) AzmnColors.subtle else AzmnColors.primaryLight)
            .clickable(enabled = !busy, onClick = onClick)
            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
        style = AzmnType.caption.toTextStyle(),
        color = AzmnColors.primary,
        maxLines = 1,
    )
}

/* ------------------------------------------------------------- favorites ------------------------------------------------------------- */

/** My saved ads. Tapping one opens it; nothing here mutates, so a failed load is the only failure. */
@Composable
fun ClassifiedsFavorites(env: ClassifiedsEnv) {
    val (state, retry) = rememberLoad(Unit) { env.api.myClassifiedFavorites() }
    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(title = stringResource(R.string.classifieds_favorites), onBack = env.nav::back)
        when (val loaded = state.value) {
            Load.Loading -> AzmnLoading()
            is Load.Failed -> LoadFailure(loaded.code, retry)
            is Load.Ready -> if (loaded.value.items.isEmpty()) {
                AzmnMessageState(
                    title = stringResource(R.string.classifieds_empty_favorites_title),
                    body = stringResource(R.string.classifieds_empty_favorites_message),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                ) {
                    items(loaded.value.items, key = { it.id.toString() }) { ad ->
                        ListingCard(
                            title = ad.title,
                            pricePiasters = ad.pricePiasters,
                            negotiable = ad.negotiable,
                            specLine = ad.specLine,
                            place = listOf(ad.area, ad.governorateName).filter { it.isNotEmpty() }.joinToString(" - "),
                            publishedAt = dayOf(ad.publishedAt),
                            status = null,
                            onClick = { env.nav.listing(ad.id.toString()) },
                        ) { modifier -> env.image(ad.imageUrl, modifier) }
                    }
                }
            }
        }
    }
}

/* ---------------------------------------------------------- phone requests ----------------------------------------------------------- */

/** The buyers who asked for my number: approve reveals it to that one buyer, decline closes the request. */
@Composable
fun ClassifiedsPhoneRequests(env: ClassifiedsEnv) {
    val (state, retry) = rememberLoad(Unit) { env.api.myClassifiedPhoneRequests() }
    var notice by remember { mutableStateOf<String?>(null) }
    var noticeTone by remember { mutableStateOf(AzmnTone.Success) }
    var busy by remember { mutableStateOf(false) }
    val keys = remember { mutableStateMapOf<String, String>() }
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        ClassifiedsHeader(title = stringResource(R.string.classifieds_phone_requests), onBack = env.nav::back)
        TransientNotice(notice, noticeTone) { notice = null }
        when (val loaded = state.value) {
            Load.Loading -> AzmnLoading()
            is Load.Failed -> LoadFailure(loaded.code, retry)
            is Load.Ready -> if (loaded.value.items.isEmpty()) {
                AzmnMessageState(
                    title = stringResource(R.string.classifieds_empty_phone_requests_title),
                    body = stringResource(R.string.classifieds_empty_phone_requests_message),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                ) {
                    items(loaded.value.items, key = { it.id.toString() }) { request -> PhoneRequestRow(env, request, busy) { decision ->
                        busy = true
                        scope.launch {
                            try {
                                val key = keys.getOrPut("${decision.value}:${request.id}") { UUID.randomUUID().toString() }
                                env.api.decideClassifiedPhoneRequest(request.id, decision, key)
                                keys.remove("${decision.value}:${request.id}")
                                notice = env.text(
                                    if (decision == DecideClassifiedPhoneRequestRequest.Decision.APPROVED) R.string.classifieds_phone_approved else R.string.classifieds_phone_declined,
                                )
                                noticeTone = AzmnTone.Success
                                retry()
                            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                notice = env.text(errorStringId(refused.code))
                                noticeTone = AzmnTone.Danger
                            } finally {
                                busy = false
                            }
                        }
                    } }
                }
            }
        }
    }
}

@Composable
private fun PhoneRequestRow(
    env: ClassifiedsEnv,
    request: MyClassifiedPhoneRequests200ResponseItemsInner,
    busy: Boolean,
    onDecide: (DecideClassifiedPhoneRequestRequest.Decision) -> Unit,
) {
    var confirming by remember(request.id) { mutableStateOf(false) }
    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text(stringResource(R.string.classifieds_phone_requests)) },
            text = { Text(stringResource(R.string.classifieds_phone_approve_confirm)) },
            confirmButton = {
                TextButton(onClick = {
                    confirming = false
                    onDecide(DecideClassifiedPhoneRequestRequest.Decision.APPROVED)
                }) { Text(stringResource(R.string.classifieds_approve)) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    AzmnCard(padding = AzmnSpacing.md) {
        Column {
            Text(request.listingTitle, style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(request.requesterName, style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
            val created = request.createdAt
            if (created != null) {
                Text(dayOf(created) ?: "", style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
            Row(
                modifier = Modifier.fillMaxWidth().padding(top = AzmnSpacing.xs),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                Box(Modifier.weight(1f)) {
                    AzmnSecondaryButton(
                        label = stringResource(R.string.classifieds_decline),
                        enabled = !busy,
                        onClick = { onDecide(DecideClassifiedPhoneRequestRequest.Decision.DECLINED) },
                    )
                }
                Box(Modifier.weight(1f)) {
                    // FIX-PHONEREQ-CONFIRM-01: approving hands the seller's own number to a stranger and cannot be
                    // undone, so it asks first instead of acting on one tap. Declining stays one tap: nothing is
                    // disclosed and the buyer can ask again.
                    AzmnPrimaryButton(
                        label = stringResource(R.string.classifieds_approve),
                        enabled = !busy,
                        onClick = { confirming = true },
                    )
                }
            }
            Text(
                text = request.listingTitle,
                modifier = Modifier.clickable { env.nav.listing(request.listingId.toString()) },
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.primary,
            )
        }
    }
}
