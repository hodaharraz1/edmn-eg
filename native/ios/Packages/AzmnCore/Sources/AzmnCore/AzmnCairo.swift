import CoreText
import SwiftUI

/// The brand's text face.
///
/// Flutter draws every string in Cairo: `packages/edmn_design/pubspec.yaml` declares the family, ships the five weight
/// files under `packages/edmn_design/fonts/`, and no screen names a font of its own. The native apps drew every string
/// in the system face, which is the widest visual difference the two have.
///
/// The five files travel with this package as resources, so an app gets the face by linking AzmnCore and never by
/// editing its own project. `register()` hands them to CoreText the first time a font here is asked for, which is why
/// nothing in the app has to call it.
///
/// The names are PostScript names, not family names: the family is split in the files themselves, so
/// `Cairo Medium`, `Cairo SemiBold` and `Cairo ExtraBold` are three separate families and only the PostScript name
/// reaches all five.
public enum AzmnCairo {
    /// The five faces by PostScript name, in ascending weight. The files are byte-identical to
    /// `packages/edmn_design/fonts/*.ttf`.
    public static let faces = ["Cairo-Regular", "Cairo-Medium", "Cairo-SemiBold", "Cairo-Bold", "Cairo-ExtraBold"]

    /// Registers the bundled faces once per process. CoreText keeps the registry, so a later call does nothing.
    public static func register() {
        _ = registered
    }

    private static let registered: Void = {
        for face in faces {
            guard let url = resourceURL(face) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    /// Where a face sits in this package's resource bundle. Internal so the tests can assert the five files are really
    /// shipped: a missing one is invisible at runtime, because `Font.custom` falls back to the system face silently.
    static func resourceURL(_ face: String) -> URL? {
        Bundle.module.url(forResource: face, withExtension: "ttf")
    }

    /// The face a SwiftUI weight maps to. The family ships five files, so the weights it has no file for take the
    /// nearest one instead of falling back to the system face.
    public static func face(for weight: Font.Weight) -> String {
        if weight == .ultraLight || weight == .thin || weight == .light { return "Cairo-Regular" }
        if weight == .medium { return "Cairo-Medium" }
        if weight == .semibold { return "Cairo-SemiBold" }
        if weight == .bold { return "Cairo-Bold" }
        if weight == .heavy || weight == .black { return "Cairo-ExtraBold" }
        return "Cairo-Regular"
    }

    /// A Cairo face at a token's size: what a token's size and weight become.
    ///
    /// The size is the one the token names at the default text size, and it grows and shrinks with the reader's setting
    /// the way Flutter's `textScaler` grows and shrinks it: `relativeTo: .body` is what makes a fixed point size follow
    /// Dynamic Type instead of ignoring it. The range is clamped at the root (see `AzmnTextScale`).
    public static func font(size: CGFloat, weight: Font.Weight) -> Font {
        register()
        return .custom(face(for: weight), size: size, relativeTo: .body)
    }

    /// A Cairo face that grows with the reader's text size, for a place that asked SwiftUI for a text style. `size` is
    /// the style's default (Large) point size, so the string keeps the size it has today and only the face changes.
    public static func style(_ textStyle: Font.TextStyle, _ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        register()
        return .custom(face(for: weight), size: size, relativeTo: textStyle)
    }

    // The SwiftUI text styles the apps use, at their default point sizes and default weights. Computed rather than
    // stored so no font value is shared state.
    public static var largeTitle: Font { style(.largeTitle, 34) }
    public static var title: Font { style(.title, 28) }
    public static var title2: Font { style(.title2, 22) }
    public static var title3: Font { style(.title3, 20) }
    public static var headline: Font { style(.headline, 17, .semibold) }
    public static var body: Font { style(.body, 17) }
    public static var callout: Font { style(.callout, 16) }
    public static var subheadline: Font { style(.subheadline, 15) }
    public static var footnote: Font { style(.footnote, 13) }
    public static var caption: Font { style(.caption, 12) }
    public static var caption2: Font { style(.caption2, 11) }

    // The same styles with a weight the screen chose, for the places that passed `.weight(...)`.
    public static func largeTitle(_ weight: Font.Weight) -> Font { style(.largeTitle, 34, weight) }
    public static func title(_ weight: Font.Weight) -> Font { style(.title, 28, weight) }
    public static func title2(_ weight: Font.Weight) -> Font { style(.title2, 22, weight) }
    public static func title3(_ weight: Font.Weight) -> Font { style(.title3, 20, weight) }
    public static func headline(_ weight: Font.Weight) -> Font { style(.headline, 17, weight) }
    public static func body(_ weight: Font.Weight) -> Font { style(.body, 17, weight) }
    public static func callout(_ weight: Font.Weight) -> Font { style(.callout, 16, weight) }
    public static func subheadline(_ weight: Font.Weight) -> Font { style(.subheadline, 15, weight) }
    public static func footnote(_ weight: Font.Weight) -> Font { style(.footnote, 13, weight) }
    public static func caption(_ weight: Font.Weight) -> Font { style(.caption, 12, weight) }
    public static func caption2(_ weight: Font.Weight) -> Font { style(.caption2, 11, weight) }
}
