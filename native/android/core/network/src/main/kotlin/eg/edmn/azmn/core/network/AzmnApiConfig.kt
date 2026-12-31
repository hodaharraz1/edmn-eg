package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.AppConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * What the server says about this build and the platform: the oldest version it still supports, and whether it is under
 * maintenance. Public and unauthenticated, so it is read on the first frame, before anyone signs in.
 */
suspend fun AzmnApi.appConfig(installationId: String?): AppConfig = withContext(Dispatchers.IO) {
    unwrapCatalog(app.getAppConfigWithHttpInfo(installationId))
}
