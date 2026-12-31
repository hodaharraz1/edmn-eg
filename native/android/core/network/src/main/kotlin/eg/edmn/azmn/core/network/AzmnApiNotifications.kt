package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.AccountApi
import eg.edmn.azmn.core.network.api.apis.NotificationsApi
import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.ListNotifications200Response
import eg.edmn.azmn.core.network.api.models.MarkConversationSeen200Response
import eg.edmn.azmn.core.network.api.models.MarkNotificationsReadRequest
import eg.edmn.azmn.core.network.api.models.SaveMyPushTokenRequest
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Collections
import java.util.UUID
import java.util.WeakHashMap

/**
 * Notifications and push registration.
 *
 * The push token is per installation and lives on the account endpoints, not on the notifications ones: the server keeps one
 * token per device, so registering twice is a replace, not a duplicate. Both the notifications client and the account
 * client are built once per [AzmnApi] in a weak map, the same way the other feature clients are, so the OkHttp client,
 * its pinning and its bearer interceptor stay the ones [AzmnApi.create] installed.
 */
private val notificationApis: MutableMap<AzmnApi, NotificationsApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, NotificationsApi>())

private val accountApis: MutableMap<AzmnApi, AccountApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, AccountApi>())

private fun AzmnApi.notificationsApi(): NotificationsApi = synchronized(notificationApis) {
    notificationApis.getOrPut(this) { NotificationsApi(basePath = baseUrl, client = http) }
}

private fun AzmnApi.accountApi(): AccountApi = synchronized(accountApis) {
    accountApis.getOrPut(this) { AccountApi(basePath = baseUrl, client = http) }
}

private fun <T> unwrapNotifications(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/** The notification centre: newest first, unread only when asked, and a cursor for the next page. */
suspend fun AzmnApi.listNotifications(
    unreadOnly: Boolean = false,
    before: UUID? = null,
    limit: Int = 50,
): ListNotifications200Response = withContext(Dispatchers.IO) {
    unwrapNotifications(
        notificationsApi().listNotificationsWithHttpInfo(
            unread = if (unreadOnly) NotificationsApi.UnreadListNotifications._1 else null,
            before = before,
            limit = limit,
        ),
    )
}

/**
 * Mark notifications read. The endpoint takes ids, so "mark all" is the unread ids the caller holds: there is no request
 * without ids, and nothing is marked by accident.
 */
suspend fun AzmnApi.markNotificationsRead(ids: List<UUID>): MarkConversationSeen200Response = withContext(Dispatchers.IO) {
    require(ids.isNotEmpty()) { "no ids to mark" }
    unwrapNotifications(notificationsApi().markNotificationsReadWithHttpInfo(MarkNotificationsReadRequest(ids = ids)))
}

/** The badge count for the whole app. */
suspend fun AzmnApi.unreadNotifications(): MarkConversationSeen200Response = withContext(Dispatchers.IO) {
    unwrapNotifications(notificationsApi().getUnreadNotificationsWithHttpInfo())
}

/**
 * Hand the device token to the server for this installation. [provider] is the server's vocabulary: FCM on Android,
 * APNS on iOS. The idempotency key is the caller's, because a retry of the same registration must not register twice.
 */
suspend fun AzmnApi.savePushToken(token: String, provider: String, idempotencyKey: String) {
    withContext(Dispatchers.IO) {
        unwrapNotifications<Any>(
            accountApi().saveMyPushTokenWithHttpInfo(
                idempotencyKey = idempotencyKey,
                saveMyPushTokenRequest = SaveMyPushTokenRequest(
                    token = token,
                    // The server owns the provider vocabulary: FCM on Android, APNS on iOS. An unknown value is not sent.
                    provider = SaveMyPushTokenRequest.Provider.entries.firstOrNull { it.value == provider },
                ),
            ),
        )
    }
}

/** Drop the token this installation registered, so a signed-out device stops receiving pushes. */
suspend fun AzmnApi.deletePushToken(idempotencyKey: String) {
    withContext(Dispatchers.IO) {
        unwrapNotifications<Any>(accountApi().deleteMyPushTokenWithHttpInfo(idempotencyKey))
    }
}
