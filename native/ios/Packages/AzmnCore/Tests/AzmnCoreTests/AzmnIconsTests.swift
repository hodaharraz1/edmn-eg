import CoreText
import Foundation
import Testing
@testable import AzmnCore

/// The Material face must ship inside the package and reach CoreText, or `Text` falls back to the system face and draws
/// nothing for a private-use codepoint. The tab bar depends on this, so it is asserted on the macOS `swift test` job.
@Test func theBundleShipsTheIconFace() {
    #expect(AzmnIcons.resourceURL() != nil, "missing MaterialIcons-Regular.otf in the package")
}

@Test func theIconFaceResolvesAfterRegistration() {
    AzmnIcons.register()
    let font = CTFontCreateWithName(AzmnIcons.fontName as CFString, 22, nil)
    let resolved = CTFontCopyPostScriptName(font) as String
    #expect(resolved == AzmnIcons.fontName, "CoreText fell back to \(resolved)")
}

/// The codepoints are read from the artifact's own `codepoints` file; this catches a typo in one of them by checking
/// the face really has a glyph there.
@Test func everyTabCodepointHasAGlyph() {
    AzmnIcons.register()
    let font = CTFontCreateWithName(AzmnIcons.fontName as CFString, 22, nil)
    let codepoints: [UInt32] = [
        AzmnIcons.homeOutlined, AzmnIcons.homeRounded,
        AzmnIcons.gridViewOutlined, AzmnIcons.gridViewRounded,
        AzmnIcons.walletOutlined, AzmnIcons.walletRounded,
        AzmnIcons.cartOutlined, AzmnIcons.cartRounded,
        AzmnIcons.bagOutlined, AzmnIcons.bagRounded,
    ]
    for codepoint in codepoints {
        // A codepoint above U+FFFF is a surrogate pair, so the UTF-16 units of the character are what CoreText takes.
        guard let scalar = UnicodeScalar(codepoint) else {
            Issue.record("U+\(String(codepoint, radix: 16)) is not a scalar")
            continue
        }
        let units = Array(String(Character(scalar)).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        let found = CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count)
        // A codepoint above U+FFFF arrives as two UTF-16 units, and CoreText answers one glyph for the scalar in the
        // first slot and leaves the second at 0. So the glyph to check is glyphs[0]: requiring every slot to be
        // non-zero can never pass for a supplementary codepoint, which is what the tab bar's icons are.
        #expect(found && glyphs[0] != 0, "no glyph at U+\(String(codepoint, radix: 16))")
    }
}
