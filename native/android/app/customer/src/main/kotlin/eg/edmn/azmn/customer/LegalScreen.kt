package eg.edmn.azmn.customer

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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.LegalDocument
import eg.edmn.azmn.core.network.legalDocument
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException

/**
 * The terms and the privacy policy, as the content API approves them. The server owns the words: the screen shows the
 * document it receives and never a bundled copy, so the app cannot show wording legal has already replaced.
 */
@Composable
fun LegalScreen(state: AppState, nav: AzmnNavigator, slug: String) {
    var document by remember { mutableStateOf<LegalDocument?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }

    LaunchedEffect(slug) {
        loading = true
        failure = null
        try {
            document = state.api.legalDocument(slug, state.installationId())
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

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(document?.title ?: stringResource(R.string.legal), help = stringResource(R.string.legal_help))
        }
        when {
            loading -> AzmnLoading()
            failure != null -> Text(
                text = stringResource(errorText(failure)),
                modifier = Modifier.padding(AzmnSpacing.screen),
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.error,
            )
            else -> document?.let { doc ->
                Column(
                    Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState())
                        .padding(AzmnSpacing.screen),
                ) {
                    Text(text = doc.body, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                }
            }
        }
    }
}
