package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.AuthApi
import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.ConfirmVerificationCodeRequest
import eg.edmn.azmn.core.network.api.models.DeviceInfo
import eg.edmn.azmn.core.network.api.models.ForgotPasswordRequest
import eg.edmn.azmn.core.network.api.models.Ok
import eg.edmn.azmn.core.network.api.models.Profile
import eg.edmn.azmn.core.network.api.models.ResetPasswordRequest
import eg.edmn.azmn.core.network.api.models.SendVerificationCodeRequest
import eg.edmn.azmn.core.network.api.models.SetMyPhoneRequest
import eg.edmn.azmn.core.network.api.models.SetMyPhone200Response
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Registration lives on the session module (`SessionManager.register`), because it produces a session. These are the
 * calls that do not: password recovery and phone verification.
 *
 * Sign-in, refresh and sign-out already live in `GeneratedAuthGateway` (NATIVE-01) because they own the stored session.
 * These are the ones that do not create a session here: a registration returns one, and the app then hands it to the
 * session manager, exactly as the Flutter app does.
 */
private fun <T> unwrapAuth(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/**
 * The phone's name for the device block: manufacturer and model, as the account's sessions list shows it. The server
 * takes the name as a string of at most 80 characters or not at all, never null: the apps sent null, and every sign-up
 * and sign-in from Android was refused with validation_failed on `device.deviceName` (the Android purchase tour).
 */
fun androidDeviceName(): String =
    listOf(android.os.Build.MANUFACTURER, android.os.Build.MODEL)
        .filter { !it.isNullOrBlank() }
        .joinToString(" ")
        .ifBlank { "Android" }
        .take(80)

/** The device block every auth call carries: the same installation id the session module already keeps. */
fun deviceInfo(
    installationId: String,
    platform: DeviceInfo.Platform,
    deviceName: String?,
    appVersion: String,
): DeviceInfo = DeviceInfo(
    installationId = installationId,
    platform = platform,
    deviceName = deviceName,
    appVersion = appVersion,
)

/** A recovery link is mailed; the app says so and never claims the message was delivered. */
suspend fun AzmnApi.forgotPassword(identifier: String): Ok = withContext(Dispatchers.IO) {
    unwrapAuth(auth.forgotPasswordWithHttpInfo(ForgotPasswordRequest(identifier = identifier), xEDMNInstallation = null))
}

suspend fun AzmnApi.resetPassword(token: String, newPassword: String): Ok = withContext(Dispatchers.IO) {
    unwrapAuth(
        auth.resetPasswordWithHttpInfo(
            ResetPasswordRequest(token = token, newPassword = newPassword),
            xEDMNInstallation = null,
        ),
    )
}

suspend fun AzmnApi.setMyPhone(phone: String): SetMyPhone200Response = withContext(Dispatchers.IO) {
    unwrapAuth(auth.setMyPhoneWithHttpInfo(SetMyPhoneRequest(phone = phone)))
}

suspend fun AzmnApi.sendVerificationCode(channel: SendVerificationCodeRequest.Channel): Ok =
    withContext(Dispatchers.IO) {
        unwrapAuth(account.sendVerificationCodeWithHttpInfo(SendVerificationCodeRequest(channel = channel)))
    }

suspend fun AzmnApi.confirmVerificationCode(channel: ConfirmVerificationCodeRequest.Channel, code: String): Profile =
    withContext(Dispatchers.IO) {
        unwrapAuth(
            account.confirmVerificationCodeWithHttpInfo(
                ConfirmVerificationCodeRequest(channel = channel, code = code),
            ),
        )
    }
