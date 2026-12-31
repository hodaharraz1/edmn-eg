import Foundation
import UIKit

/// The language the app speaks, and the only place that decides it.
///
/// Arabic is the default whatever the phone is set to: the Flutter app is Arabic-first and the generated catalog's
/// source language is Arabic, so a phone set to English must not turn the app English by itself. English is reachable
/// only from the row on the account screen, and the answer is stored under the same key the Flutter app used
/// (`locale`), so an upgrade keeps the user's choice.
///
/// Two mechanisms, because the app resolves strings two ways: `AppleLanguages` decides what the bundle answers for
/// `String(localized:)`, and the SwiftUI `locale` environment decides what `Text("key")` answers. `AppleLanguages` is
/// read once per launch, so a switch reaches the bundle on the next launch and reaches SwiftUI immediately.
enum AppLanguage {
    /// The stored preference key, the one the Flutter app wrote.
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
        applyLayoutDirection(next)
    }

    /// Called once at launch, before anything reads a string: a phone set to English still starts Arabic.
    static func applyStored() {
        UserDefaults.standard.set([current], forKey: "AppleLanguages")
        applyLayoutDirection(current)
    }

    /// APP-04: the SwiftUI `layoutDirection` environment flips SwiftUI content only. The UIKit chrome under it (the
    /// navigation bar and its back button, the push transition and the swipe-back edge, text fields) follows the
    /// bundle's language, which `AppleLanguages` only reaches on the next launch, so on a phone set to English the
    /// first launch drew an Arabic screen inside left-to-right navigation. Forcing the semantic direction on every
    /// UIKit view makes the chrome agree with the content from the first frame.
    static func applyLayoutDirection(_ code: String) {
        let attribute: UISemanticContentAttribute = code == english ? .forceLeftToRight : .forceRightToLeft
        UIView.appearance().semanticContentAttribute = attribute
        UINavigationBar.appearance().semanticContentAttribute = attribute
    }

    /// A name the server sends in both languages (a governorate, a category): the English one when the app speaks
    /// English and the server has one, the Arabic one otherwise.
    static func pick(_ arabic: String, _ english: String?) -> String {
        if current == AppLanguage.english, let english, !english.isEmpty { return english }
        return arabic
    }

    /// The language's own name, so the row never carries a hard-coded word.
    static func displayName(_ code: String) -> String {
        Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }
}
