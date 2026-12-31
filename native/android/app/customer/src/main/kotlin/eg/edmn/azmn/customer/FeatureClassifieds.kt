package eg.edmn.azmn.customer

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.feature.classifieds.ClassifiedsBrowse
import eg.edmn.azmn.feature.classifieds.ClassifiedsEnv
import eg.edmn.azmn.feature.classifieds.ClassifiedsFavorites
import eg.edmn.azmn.feature.classifieds.ClassifiedsHub
import eg.edmn.azmn.feature.classifieds.ClassifiedsListing
import eg.edmn.azmn.feature.classifieds.ClassifiedsMine
import eg.edmn.azmn.feature.classifieds.ClassifiedsNav
import eg.edmn.azmn.feature.classifieds.ClassifiedsPhoneRequests
import eg.edmn.azmn.feature.classifieds.ClassifiedsWizard
import java.io.File
import java.util.UUID

/**
 * The classifieds screens, wired to the shell. The module owns everything the user sees; this file is the seam: it maps a
 * route to a screen, gives the module the app's navigator, the app's image loader and the app's photo pipeline, and
 * nothing else. The photo pipeline is not duplicated here: [rememberPhotoPicker] is the same 1600px JPEG path the rest of
 * the app uses.
 */
object ClassifiedsFeature : AzmnFeature {
    override val id: String = "classifieds"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        val context = LocalContext.current
        val resources = LocalResources.current
        var sink by remember { mutableStateOf<((ByteArray, String) -> Unit)?>(null) }
        var choosing by remember { mutableStateOf(false) }
        val picker = rememberPhotoPicker(onPicked = { picked -> sink?.invoke(picked.bytes, picked.name) })

        val nav = remember(env.navigator) {
            object : ClassifiedsNav {
                override fun back() {
                    env.navigator.pop()
                }

                override fun section(slug: String) {
                    env.navigator.push(Route.Feature("classifieds", slug))
                }

                override fun listing(id: String) {
                    env.navigator.push(Route.Feature("classifieds", "listing", mapOf("id" to id)))
                }

                override fun mine() {
                    env.navigator.push(Route.Feature("classifieds", "mine"))
                }

                override fun favorites() {
                    env.navigator.push(Route.Feature("classifieds", "favorites"))
                }

                override fun phoneRequests() {
                    env.navigator.push(Route.Feature("classifieds", "phone-requests"))
                }

                override fun newAd() {
                    env.navigator.push(Route.Feature("classifieds", "new"))
                }

                override fun conversation(id: String) {
                    env.navigator.push(Route.Feature("messaging", "thread", mapOf("threadId" to id)))
                }
            }
        }

        val moduleEnv = remember(env.state, nav, resources) {
            ClassifiedsEnv(
                api = env.state.api,
                installationId = env.state.installationId(),
                nav = nav,
                image = { url, modifier -> RemoteImage(url, modifier) },
                requestPhoto = { onPicked ->
                    sink = onPicked
                    choosing = true
                },
                photoFile = { bytes, name ->
                    File(context.cacheDir, "listing-" + UUID.randomUUID().toString() + "-" + name).apply { writeBytes(bytes) }
                },
                text = { id -> resources.getString(id) },
            )
        }

        when (route.screen) {
            "root", "" -> ClassifiedsHub(moduleEnv)
            "vehicles", "real-estate" -> ClassifiedsBrowse(moduleEnv, route.screen)
            "listing" -> {
                val id = route.args["id"]
                if (id == null) {
                    AzmnMessageState(title = stringResource(R.string.classifieds_empty_title))
                } else {
                    ClassifiedsListing(moduleEnv, id)
                }
            }
            "mine" -> ClassifiedsMine(moduleEnv)
            "favorites" -> ClassifiedsFavorites(moduleEnv)
            "phone-requests" -> ClassifiedsPhoneRequests(moduleEnv)
            "new" -> ClassifiedsWizard(moduleEnv)
            else -> ClassifiedsHub(moduleEnv)
        }

        if (choosing) {
            AlertDialog(
                onDismissRequest = {
                    choosing = false
                    sink = null
                },
                title = { Text(stringResource(R.string.classifieds_add_photo)) },
                text = null,
                confirmButton = {
                    TextButton(onClick = {
                        choosing = false
                        picker.capture()
                    }) { Text(stringResource(R.string.photo_capture_now)) }
                },
                dismissButton = {
                    TextButton(onClick = {
                        choosing = false
                        picker.gallery()
                    }) { Text(stringResource(R.string.photo_pick_from_gallery)) }
                },
            )
        }
    }
}
