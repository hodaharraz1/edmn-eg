import CoreText
import Foundation
import Testing
@testable import AzmnCore

/// The five Cairo files must ship inside this package and reach CoreText, or every string in both apps silently draws
/// in the system face: `Font.custom` falls back without an error. These assertions are the only place that can prove
/// the faces resolve, so they run on the macOS `swift test` job the same way the token assertions do.
@Test func theBundleShipsFiveFaces() {
    for face in AzmnCairo.faces {
        #expect(AzmnCairo.resourceURL(face) != nil, "missing \(face).ttf in the package")
    }
}

@Test func everyFaceResolvesAfterRegistration() {
    AzmnCairo.register()
    for face in AzmnCairo.faces {
        let font = CTFontCreateWithName(face as CFString, 12, nil)
        let resolved = CTFontCopyPostScriptName(font) as String
        #expect(resolved == face, "CoreText fell back to \(resolved) instead of loading \(face)")
    }
}

@Test func weightMapReachesEveryFace() {
    #expect(AzmnCairo.face(for: .ultraLight) == "Cairo-Regular")
    #expect(AzmnCairo.face(for: .light) == "Cairo-Regular")
    #expect(AzmnCairo.face(for: .regular) == "Cairo-Regular")
    #expect(AzmnCairo.face(for: .medium) == "Cairo-Medium")
    #expect(AzmnCairo.face(for: .semibold) == "Cairo-SemiBold")
    #expect(AzmnCairo.face(for: .bold) == "Cairo-Bold")
    #expect(AzmnCairo.face(for: .heavy) == "Cairo-ExtraBold")
    #expect(AzmnCairo.face(for: .black) == "Cairo-ExtraBold")
}
