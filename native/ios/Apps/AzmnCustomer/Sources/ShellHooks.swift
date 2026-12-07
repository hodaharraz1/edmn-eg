import Combine
import Foundation

/// The two places the outside world reaches the shell: a tapped notification and an app link.
///
/// Neither push nor links are in this package (NATIVE-06 owns them), so both enter here as a plain route request and the
/// shell opens it on the next frame. The owning package calls `open(link:)` from its push handler and the app calls
/// `open(url:)` from `.onOpenURL`; nothing else is needed from the shell.
@MainActor
final class ShellHooks: ObservableObject {
    static let shared = ShellHooks()

    @Published private(set) var pending: Route?

    func open(link: String?) {
        if let route = DeepLinks.route(forPath: link) { pending = route }
    }

    func open(url: URL) {
        if let route = DeepLinks.route(for: url) { pending = route }
    }

    func open(_ route: Route) {
        pending = route
    }

    func consume() -> Route? {
        defer { pending = nil }
        return pending
    }
}
