import Foundation
import SwiftUI

/// The language the app speaks, and the only place that decides it.
///
/// Arabic is the default whatever the phone is set to: the Flutter admin app is Arabic-first
/// (`apps/admin_mobile/lib/src/providers.dart:57` builds `EdmnLocales.fallback`), so a phone set to English must not turn
/// the app English by itself. English is reachable only from the button in the home screen's app bar, the place the
/// Flutter app puts it, and it lasts until the app closes.
///
/// It is NOT stored. The Flutter admin app never stored a language: `SecureAppPrefs` exists only in the customer app
/// (`apps/customer_mobile/lib/src/providers.dart:128-142`) and the admin providers build the fallback locale directly, so
/// a choice made in the admin app is gone on the next launch there too. NATIVE-ADMIN-LANG-1 wrote it to UserDefaults;
/// this replaces that, because a native app that keeps a choice Flutter drops is a visible difference.
///
/// The SwiftUI `locale` environment is what resolves every `AdminText` key, so publishing the code is enough to turn the
/// whole tree: no bundle-level `AppleLanguages` override and nothing on disk.
@MainActor
final class AppLanguage: ObservableObject {
    /// One instance for the app: the root view observes it, so a switch redraws everything at once.
    static let shared = AppLanguage()

    /// Arabic: the language the app speaks unless the user says otherwise.
    static let fallback = "ar"
    /// The other language the generated catalog carries.
    static let english = "en"

    /// The language in force in this process.
    @Published private(set) var code: String = AppLanguage.fallback

    /// Puts the choice in force for this session only: the next launch starts Arabic again.
    func select(_ next: String) {
        code = next == AppLanguage.english ? AppLanguage.english : AppLanguage.fallback
    }

    /// The other language, which is what the home screen's button asks for.
    func toggle() {
        select(code == AppLanguage.english ? AppLanguage.fallback : AppLanguage.english)
    }

    /// The language's own name, so the button never carries a hard-coded word.
    static func displayName(_ code: String) -> String {
        Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }
}
