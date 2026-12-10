import Foundation

/// The language the app speaks, and the only place that decides it.
///
/// Arabic is the default whatever the phone is set to: the Flutter admin app is Arabic-first
/// (`apps/admin_mobile/lib/src/providers.dart:57` builds `EdmnLocales.fallback`), so a phone set to English must not
/// turn the app English by itself. English is reachable only from the button in the home screen's app bar, the place the
/// Flutter app puts it, and the answer is stored under the same key the two native apps already use (`locale`), so all
/// three agree on where the choice lives.
///
/// Two mechanisms, because the app resolves strings two ways: `AppleLanguages` decides what the bundle answers for
/// `String(localized:)`, and the SwiftUI `locale` environment decides what `Text("key")` answers. `AppleLanguages` is
/// read once per launch, so a switch reaches the bundle on the next launch and reaches SwiftUI immediately.
enum AppLanguage {
    /// The stored preference key, the one NATIVE-LANG-1 and NATIVE-LANG-2 write.
    static let storageKey = "locale"
    /// Arabic: the language the app speaks unless the user says otherwise.
    static let fallback = "ar"
    /// The other language the generated catalog carries.
    static let english = "en"

    /// The language in force: the stored answer, or Arabic when nothing usable is stored.
    static var current: String {
        UserDefaults.standard.string(forKey: storageKey) == english ? english : fallback
    }

    /// Records the user's choice and points the bundle at it.
    static func select(_ code: String) {
        let next = code == english ? english : fallback
        UserDefaults.standard.set(next, forKey: storageKey)
        UserDefaults.standard.set([next], forKey: "AppleLanguages")
    }

    /// Called once at launch, before anything reads a string: a phone set to English still starts Arabic.
    static func applyStored() {
        UserDefaults.standard.set([current], forKey: "AppleLanguages")
    }

    /// The language's own name, so the button never carries a hard-coded word.
    static func displayName(_ code: String) -> String {
        Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }
}
