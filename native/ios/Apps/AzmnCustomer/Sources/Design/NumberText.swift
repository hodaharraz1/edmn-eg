import Foundation

/// The one locale the app prints numbers with. A device set to Arabic-Indic digits would otherwise render a rate as
/// 16,7 in other numerals, while the server, the tests and the other platforms all read Latin digits with a dot.
/// Pinning `en_US_POSIX` makes the same figure read the same everywhere, on both apps.
let appNumberLocale = Locale(identifier: "en_US_POSIX")
