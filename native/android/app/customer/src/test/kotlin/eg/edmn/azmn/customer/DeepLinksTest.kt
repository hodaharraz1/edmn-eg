package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * LINK-01: the mapping from a link to a screen. The cases are the ones the phone report named - both host spellings, a
 * notification that carries a full URL instead of a path, the account screens a notice points at, and a category link
 * whose slug the shell has to resolve.
 */
class DeepLinksTest {
    @Test
    fun bothHostSpellingsOpenTheApp() {
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("https://www.edmneg.com/product/chair"))
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("https://edmneg.com/product/chair"))
    }

    @Test
    fun aBarePathIsTheSameLink() {
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("/product/chair"))
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("product/chair"))
    }

    @Test
    fun theEdmnSchemeKeepsItsFirstSegmentAsThePath() {
        assertEquals(
            Route.Feature("deals", "invite", mapOf("token" to "abc")),
            DeepLinks.routeForLink("edmn://deal-invite/abc"),
        )
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("edmn://product/chair"))
    }

    @Test
    fun anotherHostOpensNothing() {
        assertNull(DeepLinks.routeForLink("https://evil.example/product/chair"))
        assertNull(DeepLinks.routeForLink("https://edmneg.com.evil.example/product/chair"))
    }

    @Test
    fun anUnknownPathOpensNothing() {
        assertNull(DeepLinks.routeForLink("https://www.edmneg.com/nowhere"))
    }

    @Test
    fun anEmptyLinkIsHome() {
        assertEquals(Route.Home, DeepLinks.routeForLink("https://www.edmneg.com/"))
    }

    @Test
    fun theAccountScreensANotificationLinksTo() {
        assertEquals(Route.Feature("deals", "root"), DeepLinks.routeForLink("/account/deals"))
        assertEquals(Route.Feature("returns", "root"), DeepLinks.routeForLink("/account/returns"))
        assertEquals(
            Route.Feature("returns", "detail", mapOf("returnId" to "r-1")),
            DeepLinks.routeForLink("/account/returns/r-1"),
        )
        assertEquals(Route.Feature("disputes", "root"), DeepLinks.routeForLink("/account/disputes"))
        assertEquals(
            Route.Feature("disputes", "detail", mapOf("disputeId" to "d-1")),
            DeepLinks.routeForLink("/account/disputes/d-1"),
        )
        assertEquals(Route.Feature("support", "tickets"), DeepLinks.routeForLink("/account/support"))
    }

    @Test
    fun theLinksTheServerActuallyPrintsOpenTheirScreen() {
        // deals/service.ts: every deal notice links `/account/deals/{id}`, and `invitationPath` is `/deal/invite/{token}`.
        assertEquals(
            Route.Feature("deals", "detail", mapOf("dealId" to "deal-7")),
            DeepLinks.routeForLink("/account/deals/deal-7"),
        )
        assertEquals(
            Route.Feature("deals", "invite", mapOf("token" to "tok-9")),
            DeepLinks.routeForLink("https://edmneg.com/deal/invite/tok-9"),
        )
    }

    @Test
    fun theTextParserAndThePathParserAgreeOnEveryShape() {
        // 0254d69: two implementations of one rule drifted - the text parser dropped the first segment of `edmn://` links
        // while the Uri one kept it. Every shape is now checked through both, so the two cannot disagree again.
        val shapes = listOf(
            "/product/chair",
            "/account",
            "/account/support/t-1",
            "/account/orders/o-1",
            "/classifieds/listing/9",
            "/notifications",
            "/",
        )
        for (path in shapes) {
            assertEquals(DeepLinks.routeForPath(path), DeepLinks.routeForLink("https://www.edmneg.com" + path))
            assertEquals(DeepLinks.routeForPath(path), DeepLinks.routeForLink("https://edmneg.com" + path))
            assertEquals(DeepLinks.routeForPath(path), DeepLinks.routeForLink(path))
        }
        assertEquals(
            DeepLinks.categorySlugForPath("/category/furniture"),
            DeepLinks.categorySlugForLink("https://edmneg.com/category/furniture"),
        )
        assertEquals(
            DeepLinks.categorySlugForPath("/category/furniture"),
            DeepLinks.categorySlugForLink("edmn://category/furniture"),
        )
    }

    @Test
    fun theSellerLinksTheServerPrints() {
        // `grep "link: " src/server`: /seller, /seller/orders/{id}, /seller/products/{id}, /seller/returns/{id},
        // /seller/questions, /seller/withdrawals, /seller/settings, /seller/reviews, /seller/promotions, /seller/finance.
        assertEquals(Route.Feature("seller", "root"), DeepLinks.routeForLink("/seller"))
        assertEquals(
            Route.Feature("seller", "order", mapOf("sellerOrderId" to "so-1")),
            DeepLinks.routeForLink("/seller/orders/so-1"),
        )
        assertEquals(
            Route.Feature("seller", "product", mapOf("productId" to "p-1")),
            DeepLinks.routeForLink("/seller/products/p-1"),
        )
        assertEquals(
            Route.Feature("seller", "return", mapOf("returnId" to "r-1")),
            DeepLinks.routeForLink("/seller/returns/r-1"),
        )
        assertEquals(Route.Feature("seller", "questions"), DeepLinks.routeForLink("/seller/questions"))
        assertEquals(Route.Feature("seller", "payouts"), DeepLinks.routeForLink("/seller/withdrawals"))
        assertEquals(Route.Feature("seller", "funds"), DeepLinks.routeForLink("/seller/finance"))
        assertEquals(Route.Feature("seller", "promotions"), DeepLinks.routeForLink("/seller/promotions"))
        assertEquals(Route.Feature("seller", "store"), DeepLinks.routeForLink("/seller/settings"))
        // No reviews screen exists yet: the centre is the documented temporary landing.
        assertEquals(Route.Feature("seller", "root"), DeepLinks.routeForLink("/seller/reviews"))
    }

    /**
     * STOREMSG-01: the notice the server sends a seller when a buyer writes carries `/seller/messages/{id}`
     * (`messaging/service.ts` prints it, `notifications.ts` maps the same path to STORE_CONVERSATION). Before this the
     * path fell through to the store centre and the seller landed on a dashboard instead of the message.
     */
    @Test
    fun aStoreConversationNoticeOpensTheThread() {
        assertEquals(
            Route.Feature("seller", "message", mapOf("threadId" to "c-1")),
            DeepLinks.routeForLink("/seller/messages/c-1"),
        )
        assertEquals(Route.Feature("seller", "messages"), DeepLinks.routeForLink("/seller/messages"))
        assertEquals(
            Route.Feature("seller", "message", mapOf("threadId" to "c-1")),
            DeepLinks.routeForLink("https://edmneg.com/seller/messages/c-1"),
        )
    }

    @Test
    fun theWalletAndEarningsLinks() {
        // A wallet link names the tab, so the shell switches to it instead of pushing its root on another tab.
        assertEquals(Route.Wallet, DeepLinks.routeForLink("/wallet"))
        assertEquals(Route.Wallet, DeepLinks.routeForLink("/account/wallet"))
        // LINK-EARNINGS-01: temporary landing until an earnings screen exists.
        assertEquals(Route.Feature("wallet", "payout"), DeepLinks.routeForLink("/account/earnings"))
    }

    @Test
    fun theQuestionsAnchorOpensTheQuestionsSection() {
        // LINK-QA-01: the server prints `/product/{slug}#qa` for a question notice. The anchor used to be read as part of
        // the slug, so the page asked the catalog for a product whose slug ended in `#qa`.
        assertEquals(Route.ProductQA("chair"), DeepLinks.routeForLink("/product/chair#qa"))
        assertEquals(Route.ProductQA("chair"), DeepLinks.routeForLink("https://edmneg.com/product/chair#qa"))
        assertEquals(Route.ProductQA("chair"), DeepLinks.routeForLink("https://www.edmneg.com/product/chair#qa"))
        // The slug itself never carries the anchor.
        assertEquals("chair", (DeepLinks.routeForLink("/product/chair#qa") as Route.ProductQA).slug)
        // Any other anchor is not the questions section, and the plain page opens.
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("/product/chair#reviews"))
        assertEquals(Route.Product("chair"), DeepLinks.routeForLink("/product/chair"))
    }

    @Test
    fun theAccountLinksTheServerPrints() {
        // `grep "link: " src/server`: /account, /account/support/{id}, /account/orders/{id}, /account/returns/{id}.
        assertEquals(Route.Account, DeepLinks.routeForLink("https://www.edmneg.com/account"))
        assertEquals(Route.Account, DeepLinks.routeForLink("/account"))
        assertEquals(Route.Feature("support", "tickets"), DeepLinks.routeForLink("/account/support"))
        assertEquals(
            Route.Feature("support", "ticket", mapOf("ticketId" to "t-1")),
            DeepLinks.routeForLink("/account/support/t-1"),
        )
    }

    @Test
    fun anInvitationLinkCarriesTheClaimToken() {
        assertEquals(
            Route.Feature("deals", "invite", mapOf("token" to "tok-9")),
            DeepLinks.routeForLink("https://www.edmneg.com/deal-invite/tok-9"),
        )
    }

    @Test
    fun aCategoryLinkWaitsForTheShellToResolveTheSlug() {
        // A made-up id used to open the whole catalog, so the route is left to the shell, which asks the catalog for the
        // category the slug names.
        assertNull(DeepLinks.routeForLink("https://www.edmneg.com/category/furniture"))
        assertEquals("furniture", DeepLinks.categorySlugForLink("https://edmneg.com/category/furniture"))
        assertEquals("furniture", DeepLinks.categorySlugForLink("/category/furniture"))
        assertEquals("furniture", DeepLinks.categorySlugForLink("edmn://category/furniture"))
        assertNull(DeepLinks.categorySlugForLink("https://evil.example/category/furniture"))
        assertNull(DeepLinks.categorySlugForLink("/product/chair"))
    }
}
