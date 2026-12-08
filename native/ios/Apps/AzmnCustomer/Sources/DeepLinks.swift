import Foundation

/// One mapping from a path to a screen, shared by app links and by push taps: the server sends `link` on every
/// notification that has a destination (the same field the Flutter app reads) and the app-link filters carry the same
/// paths, so both arrive here as a string.
///
/// An unknown path returns nil and the app stays where it is: a wrong guess would open the wrong screen, which is worse
/// than not moving.
enum DeepLinks {
    static let host = "www.edmneg.com"

    static func route(for url: URL) -> Route? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "https" || scheme == "http" {
            guard url.host == host else { return nil }
            return route(forPath: url.path)
        }
        if scheme == "edmn" {
            let parts = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" }).joined(separator: "/")
            return route(forPath: "/" + parts)
        }
        return nil
    }

    /// `/product/{slug}`, `/store/{slug}`, `/account/orders/{id}`, `/deals/{id}`, `/deal-invite/{id}`, `/classifieds/{id}`,
    /// `/messages/{id}`, `/notifications`.
    static func route(forPath path: String?) -> Route? {
        let parts = (path ?? "").split(separator: "/").map(String.init)
        // No path is the home tab from its top, the same answer the Android `DeepLinks` gives an empty path and what
        // `context.go('/')` does in the Flutter router. An unknown path is still nil.
        guard let first = parts.first else { return .home }
        func arg(_ index: Int) -> String? { parts.indices.contains(index) ? parts[index] : nil }
        switch first {
        case "product":
            return arg(1).map { .product(slug: $0) }
        case "store":
            return arg(1).map { .store(slug: $0) }
        case "category":
            guard let slug = arg(1) else { return nil }
            return .category(id: UUID(), slug: slug, name: slug)
        case "account" where arg(1) == "orders":
            guard let id = arg(2) else { return .feature(feature: "orders", screen: "root", args: [:]) }
            return .feature(feature: "orders", screen: "detail", args: ["orderId": id])
        case "deals", "deal":
            guard let id = arg(2) ?? arg(1) else { return nil }
            return .feature(feature: "deals", screen: "detail", args: ["dealId": id])
        case "deal-invite":
            return arg(1).map { .feature(feature: "deals", screen: "invite", args: ["dealId": $0]) }
        case "classifieds":
            let screen = arg(1) ?? "root"
            let rest = parts.dropFirst(2)
            return .feature(feature: "classifieds", screen: screen, args: rest.isEmpty ? [:] : ["id": rest[0]])
        case "messages", "chat":
            return .feature(feature: "messaging", screen: "thread", args: arg(1).map { ["threadId": $0] } ?? [:])
        case "notifications":
            return .feature(feature: "notifications", screen: "root", args: [:])
        case "payments":
            return arg(1).map { .feature(feature: "payments", screen: "payment", args: ["paymentId": $0]) }
        default:
            return nil
        }
    }
}
