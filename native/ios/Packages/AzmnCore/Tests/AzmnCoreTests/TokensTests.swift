import Testing
import SwiftUI
@testable import AzmnCore

/// The generated Swift tokens must carry the same numbers as packages/edmn_design/lib/src/tokens.dart. The generator
/// fails on a missing token; these assertions catch a value that changed without the generator being re-run.
@Test func spacingMatchesTokensDart() {
    #expect(AzmnSpacing.xxs == 4)
    #expect(AzmnSpacing.md == 16)
    #expect(AzmnSpacing.xxl == 32)
}

@Test func radiiAndSizesMatchTokensDart() {
    #expect(AzmnRadii.chip == 999)
    #expect(AzmnRadii.card == 16)
    #expect(AzmnSizes.buttonHeight == 52)
    #expect(AzmnSizes.bottomNavHeight == 68)
}

@Test func typeScaleMatchesTokensDart() {
    #expect(AzmnType.pageTitle.size == 24)
    #expect(abs(AzmnType.pageTitle.lineHeight - 32.4) < 0.01)
    #expect(AzmnType.body.size == 14)
    #expect(AzmnType.balance.size == 30)
}

@Test func motionMatchesTokensDart() {
    #expect(AzmnMotion.fast == 0.15)
    #expect(AzmnMotion.normal == 0.25)
}

@Test func brandColoursMatchTokensDart() {
    // Spot checks against tokens.dart; the full set is generated, so a wrong value here means the parser broke.
    #expect(AzmnColors.primary == AzmnHex(0xFF2B3FE5))
    #expect(AzmnColors.accent == AzmnHex(0xFFD6FF3D))
    #expect(AzmnColors.onAccent == AzmnHex(0xFF0B1340))
}
