import Combine
import Foundation

/// The two places the outside world reaches the shell: a tapped notification and an app link.
///
/// Neither push nor links are in this package (NATIVE-06 owns them), so both enter here as a plain route request and the
/// shell opens it on the next frame. The owning package calls `open(link:)` from its push handler and the app calls
/// `open(url:)` from `.onOpenURL`; nothing else is needed from the shell.
///
/// A category link is the one case the shell cannot answer on its own: it carries a slug, and the id behind the slug is
/// the server's, so it waits here as `pendingCategory` until the shell has asked the catalog for the real category
/// (LINK-CATEGORY-01).
@MainActor
final class ShellHooks: ObservableObject {
    static let shared = ShellHooks()

    @Published private(set) var pending: Route?
    /// The slug of a `/category/{slug}` link, waiting for the shell to resolve it.
    @Published private(set) var pendingCategory: String?

    func open(link: String?) {
        if let slug = DeepLinks.categorySlug(inLink: link) {
            pendingCategory = slug
            return
        }
        if let route = DeepLinks.route(forLink: link) { pending = route }
    }

    func open(url: URL) {
        if let slug = DeepLinks.categorySlug(in: url) {
            pendingCategory = slug
            return
        }
        if let route = DeepLinks.route(for: url) { pending = route }
    }

    func open(_ route: Route) {
        pending = route
    }

    func consume() -> Route? {
        defer { pending = nil }
        return pending
    }

    func consumeCategory() -> String? {
        defer { pendingCategory = nil }
        return pendingCategory
    }
}
