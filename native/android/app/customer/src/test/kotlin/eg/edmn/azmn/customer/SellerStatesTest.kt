package eg.edmn.azmn.customer

import eg.edmn.azmn.core.design.AzmnTone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The store's words: a known code gets its resource, an unknown one keeps the code, and the order steps keep their order. */
class SellerStatesTest {

    @Test
    fun sellerStatusWords() {
        assertEquals(R.string.seller_active, sellerStatusLabel("APPROVED"))
        assertEquals(R.string.seller_pending_review, sellerStatusLabel("PENDING_REVIEW"))
        assertEquals(R.string.seller_more_info, sellerStatusLabel("MORE_INFO_REQUIRED"))
        assertEquals(R.string.seller_suspended, sellerStatusLabel("SUSPENDED"))
        assertEquals(R.string.seller_active, sellerStatusLabel("approved"))
        assertNull(sellerStatusLabel("SOMETHING_NEW"))
    }

    @Test
    fun sellerStatusToneIsGreenOnlyWhenActive() {
        assertEquals(AzmnTone.Success, sellerStatusTone("APPROVED"))
        assertEquals(AzmnTone.Warning, sellerStatusTone("RESTRICTED"))
        assertEquals(AzmnTone.Warning, sellerStatusTone("REJECTED"))
    }

    @Test
    fun productStatusWordsShareOneWordForReview() {
        assertEquals(R.string.product_in_review, productStatusLabel("SUBMITTED"))
        assertEquals(R.string.product_in_review, productStatusLabel("UNDER_REVIEW"))
        assertEquals(R.string.product_live, productStatusLabel("LIVE"))
        assertEquals(R.string.product_archived, productStatusLabel("ARCHIVED"))
        assertNull(productStatusLabel("MYSTERY"))
    }

    @Test
    fun productStatusTone() {
        assertEquals(AzmnTone.Success, productStatusTone("LIVE"))
        assertEquals(AzmnTone.Info, productStatusTone("DRAFT"))
        assertEquals(AzmnTone.Info, productStatusTone("REJECTED"))
    }

    @Test
    fun rolesAndIdentity() {
        assertEquals(R.string.role_owner, sellerRoleLabel("STORE_OWNER"))
        assertEquals(R.string.role_catalog, sellerRoleLabel("CATALOG_MANAGER"))
        assertNull(sellerRoleLabel("UNKNOWN_ROLE"))
        assertEquals(R.string.id_more_info, identityLabel("REVERIFICATION_REQUIRED"))
        assertEquals(R.string.id_incomplete, identityLabel("NOT_STARTED"))
        assertEquals(AzmnTone.Danger, identityTone("REJECTED"))
        assertEquals(AzmnTone.Info, identityTone("NOT_STARTED"))
    }

    @Test
    fun orderStepsFollowTheServerAndKeepTheirOrder() {
        assertEquals(
            listOf("CONFIRM_ORDER", "MARK_SHIPPED"),
            sellerStepsFor(listOf("MARK_SHIPPED", "CONFIRM_ORDER", "SOMETHING_ELSE")),
        )
        assertEquals(emptyList<String>(), sellerStepsFor(emptyList()))
        assertEquals(R.string.step_mark_ready, sellerStepLabel("MARK_READY_TO_SHIP"))
        assertNull(sellerStepLabel("SOMETHING_ELSE"))
    }

    @Test
    fun dashboardPeriods() {
        assertEquals(R.string.dash_today, dashboardPeriodLabel("today"))
        assertEquals(R.string.dash7d, dashboardPeriodLabel("7d"))
        assertEquals(R.string.dash30d, dashboardPeriodLabel("30d"))
        assertEquals(R.string.dash90d, dashboardPeriodLabel("90d"))
        assertEquals(R.string.dash90d, dashboardPeriodLabel("custom"))
    }
}
