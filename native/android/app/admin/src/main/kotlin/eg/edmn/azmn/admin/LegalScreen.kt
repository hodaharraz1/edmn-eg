package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType

/**
 * The terms and the privacy policy, read from the public content endpoint when the screen opens.
 *
 * One screen for both documents: each is drawn with the title the server gives it, so the wording and its headings are the
 * server's and a change never needs a release. The endpoint is public, which is why the screen opens from the sign-in
 * screen as well as from Home: the store review asks for the privacy policy inside the app, and a reviewer has no admin
 * account. Nothing is bundled and nothing is translated, because a copy in the app could show wording legal has replaced.
 */
@Composable
fun LegalScreen(model: AdminModel, onBack: () -> Unit) {
    val documents = remember { mutableStateOf<List<AdminLegalDocument>?>(null) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val attempt = remember { mutableStateOf(0) }

    // Both documents in one pass, in the order the customer app lists them: the terms, then the privacy policy.
    LaunchedEffect(attempt.value) {
        failure.value = null
        try {
            documents.value = LEGAL_SLUGS.map { model.gateway.legalDocument(it) }
        } catch (e: AdminFailure) {
            failure.value = e
            documents.value = null
        } catch (e: Exception) {
            failure.value = AdminFailure(null, e.message)
            documents.value = null
        }
    }

    AdminScreen(title = stringResource(R.string.legal), onBack = onBack) {
        val loaded = documents.value
        when {
            failure.value != null -> AdminError(failure.value, onRetry = { attempt.value += 1 })
            loaded == null -> AdminLoading()
            else -> Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState()),
            ) {
                for (document in loaded) {
                    if (document.title.isNotBlank()) {
                        Text(
                            text = document.title,
                            style = AzmnType.cardTitle.textStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Spacer(Modifier.height(AzmnSpacing.xs))
                    }
                    Text(
                        text = document.body,
                        style = AzmnType.body.textStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    Spacer(Modifier.height(AzmnSpacing.lg))
                }
                Spacer(Modifier.height(AzmnSpacing.xl))
            }
        }
    }
}

/** The two documents the content endpoint serves. */
private val LEGAL_SLUGS = listOf("terms", "privacy")
