package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import kotlinx.coroutines.launch

/**
 * What 0.2 proves end to end: the signed-in surface is the server's answer to `/me`, not a local guess. The name comes
 * from the profile the server returned; when it has not arrived yet the stored session's name is shown, so the screen is
 * never blank while the request is in flight.
 */
@Composable
fun MeScreen(state: AppState, navigator: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    val name = state.profile?.fullName ?: state.session?.fullName.orEmpty()
    val email = state.profile?.email

    Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xl),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Text(text = name, style = MaterialTheme.typography.titleLarge, color = AzmnColors.textPrimary)
            if (!email.isNullOrBlank()) {
                Spacer(Modifier.height(AzmnSpacing.xs))
                Text(text = email, style = MaterialTheme.typography.bodyMedium, color = AzmnColors.textSecondary)
            }
            Spacer(Modifier.height(AzmnSpacing.xl))
            // First in the list, the same shape as the rest: the app speaks Arabic whatever the phone is set to, and
            // this row is the only way to English. The stored answer is what the next launch starts with.
            val context = LocalContext.current
            val language = AppLanguage.stored(context)
            OutlinedButton(
                onClick = {
                    AppLanguage.save(
                        context,
                        if (language == AppLanguage.ENGLISH) AppLanguage.FALLBACK else AppLanguage.ENGLISH,
                    )
                    context.findActivity()?.recreate()
                },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(
                    text = stringResource(R.string.language) + " \u00b7 " + AppLanguage.displayName(language),
                    style = MaterialTheme.typography.labelLarge,
                )
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("deals", "root")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.protected_deal), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("support", "tickets")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.support_contact), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "wishlist")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.wishlist_title), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "addresses")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.addresses_title), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            // Flutter's `menu-identity` (`account_screens.dart:84`): every order, payment and withdrawal needs it approved.
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "identity")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.identity_title), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "sessions")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.devices), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "blocks")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.blocked_list_title), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "deletion")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.account_deletion), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "legal", mapOf("slug" to "terms"))) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.legal), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("account", "legal", mapOf("slug" to "privacy"))) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.privacy_policy), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { navigator.push(Route.Feature("seller", "root")) },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.seller_center), style = MaterialTheme.typography.labelLarge)
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedButton(
                onClick = { scope.launch { state.signOut() } },
                shape = RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.secondaryButtonHeight),
            ) {
                Text(stringResource(R.string.sign_out), style = MaterialTheme.typography.labelLarge)
            }
        }
    }
}
