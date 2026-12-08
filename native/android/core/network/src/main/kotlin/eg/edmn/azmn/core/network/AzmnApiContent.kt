package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.LegalDocument
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * The legal documents the content API approves: the terms and the privacy policy.
 *
 * The words are the server's and arrive as they are approved, so a wording change never needs a release. The app shows
 * the document and nothing else; it does not summarise or shorten it.
 */
suspend fun AzmnApi.legalDocument(slug: String, installationId: String?): LegalDocument =
    withContext(Dispatchers.IO) {
        unwrapCatalog(content.getLegalDocumentWithHttpInfo(slug, installationId))
    }
