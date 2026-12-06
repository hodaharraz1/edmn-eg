package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The generated Kotlin tokens must carry the same numbers as packages/edmn_design/lib/src/tokens.dart. The generator
 * fails on a missing token; these assertions catch a value that changed without the generator being re-run.
 */
class TokensTest {
    @Test
    fun spacingMatchesTokensDart() {
        assertEquals(4f, AzmnSpacing.xxs.value, 0f)
        assertEquals(16f, AzmnSpacing.md.value, 0f)
        assertEquals(32f, AzmnSpacing.xxl.value, 0f)
    }

    @Test
    fun radiiAndSizesMatchTokensDart() {
        assertEquals(999f, AzmnRadii.chip.value, 0f)
        assertEquals(16f, AzmnRadii.card.value, 0f)
        assertEquals(52f, AzmnSizes.buttonHeight.value, 0f)
        assertEquals(68f, AzmnSizes.bottomNavHeight.value, 0f)
    }

    @Test
    fun typeScaleMatchesTokensDart() {
        assertEquals(24f, AzmnType.pageTitle.size, 0f)
        assertEquals(32.4f, AzmnType.pageTitle.lineHeight, 0.01f)
        assertEquals(14f, AzmnType.body.size, 0f)
        assertEquals(30f, AzmnType.balance.size, 0f)
    }

    @Test
    fun motionMatchesTokensDart() {
        assertEquals(150, AzmnMotion.FAST_MS)
        assertEquals(250, AzmnMotion.NORMAL_MS)
    }
}
