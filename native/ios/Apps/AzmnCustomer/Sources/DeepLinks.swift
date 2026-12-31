import Foundation

/// One mapping from a path to a screen, shared by app links and by push taps: the server sends `link` on every
/// notification that has a destination (the same field the Flutter app reads) and the app-link filters carry the same
/// paths, so both arrive here as a string.
///
/// An unknown path returns nil and the app stays where it is: a wrong guess would open the wrong screen, which is worse
/// than not moving.
enum DeepLinks {
    /// The hosts an app link may name. Both spellings, because the server prints the bare domain in some places and the
    /// `www` one in others, and a link that the app itself generated must open the app (LINK-HOST-01).
    static let hosts: Set<String> = ["edmneg.com", "www.edmneg.com"]
    /// The host the app prints in a link it shares (the product share sheet), unchanged from before LINK-HOST-01.
    static let shareHost = "www.edmneg.com"

    static func route(for url: URL) -> Route? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "https" || scheme == "http" {
            guard let host = url.host?.lowercased(), hosts.contains(host) else { return nil }
            return route(forPath: url.path, fragment: url.fragment)
        }
        if scheme == "edmn" {
            let parts = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" }).joined(separator: "/")
            return route(forPath: "/" + parts, fragment: url.fragment)
        }
        return nil
    }

    /// A notification's `link`. The server sends a full URL on some notices and a bare path on others, and both name the
    /// same screen; a push tap used to open nothing because only the path form was read (LINK-PUSH-01).
    static func route(forLink link: String?) -> Route? {
        guard let link = link?.trimmingCharacters(in: .whitespacesAndNewlines), !link.isEmpty else { return nil }
        if let url = URL(string: link), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" || scheme == "edmn" {
            return route(for: url)
        }
        // A bare path can still carry the anchor: `/product/chair#qa`.
        let path = link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
        let anchor = link.contains("#") ? String(link.split(separator: "#", maxSplits: 1).last ?? "") : nil
        return route(forPath: path, fragment: anchor)
    }

    /// `/product/{slug}`, `/store/{slug}`, `/account/orders/{id}`, `/account/deals`, `/account/returns`,
    /// `/account/disputes`, `/account/support`, `/deals/{id}`, `/deal-invite/{token}`, `/classifieds/{id}`,
    /// `/messages/{id}`, `/notifications`. `/category/{slug}` is resolved by the shell (see `categorySlug`).
    static func route(forPath path: String?, fragment: String? = nil) -> Route? {
        let parts = (path ?? "").split(separator: "/").map(String.init)
        // No path is the home tab from its top, the same answer the Android `DeepLinks` gives an empty path and what
        // `context.go('/')` does in the Flutter router. An unknown path is still nil.
        guard let first = parts.first else { return .home }
        func arg(_ index: Int) -> String? { parts.indices.contains(index) ? parts[index] : nil }
        switch first {
        case "product":
            // LINK-QA-01: the server prints `/product/{slug}#qa` for a question notice; the anchor opens the questions
            // section of the same page instead of the top of it. Any other anchor keeps the plain page.
            guard let slug = arg(1) else { return nil }
            return fragment == "qa" ? .productQuestions(slug: slug) : .product(slug: slug)
        case "store":
            return arg(1).map { .store(slug: $0) }
        case "category":
            // LINK-CATEGORY-01: a slug is all the link carries, and the id it stands for is the server's. A made-up id
            // opened a product list filtered by nothing; the shell asks the catalog for the real category instead.
            return nil
        case "account" where arg(1) == nil:
            // LINK-ACCOUNT-01: the server's account notices (`/account`, four of them) opened nothing.
            return .account
        case "account" where arg(1) == "orders":
            guard let id = arg(2) else { return .feature(feature: "orders", screen: "root", args: [:]) }
            return .feature(feature: "orders", screen: "detail", args: ["orderId": id])
        case "account" where arg(1) == "deals":
            // The server's deal notices link `/account/deals/{id}` (deals/service.ts): the number is the deal to open.
            guard let id = arg(2) else { return .feature(feature: "deals", screen: "root", args: [:]) }
            return .feature(feature: "deals", screen: "detail", args: ["dealId": id])
        case "account" where arg(1) == "returns":
            guard let id = arg(2) else { return .feature(feature: "returns", screen: "root", args: [:]) }
            return .feature(feature: "returns", screen: "detail", args: ["returnId": id])
        case "account" where arg(1) == "disputes":
            guard let id = arg(2) else { return .feature(feature: "disputes", screen: "root", args: [:]) }
            return .feature(feature: "disputes", screen: "detail", args: ["disputeId": id])
        case "account" where arg(1) == "wallet":
            // The server's top-up notices name `/account/wallet` (`finance/wallet-topups.ts`).
            return .wallet
        case "account" where arg(1) == "earnings":
            // LINK-EARNINGS-01: temporary landing - there is no earnings screen; the payout screen is the closest one.
            // Recorded as an open point in the package meta.
            return .feature(feature: "wallet", screen: "payout", args: [:])
        case "account" where arg(1) == "support":
            // LINK-ACCOUNT-01: a support notice names the ticket (`/account/support/{id}`); it opened the list and
            // dropped the id.
            guard let id = arg(2) else { return .feature(feature: "account", screen: "support", args: [:]) }
            return .feature(feature: "account", screen: "ticket", args: ["ticketId": id])
        case "deal" where arg(1) == "invite":
            // The invitation link the server prints is `/deal/invite/{token}` (`invitationPath`, deals/service.ts). Read
            // as a deal, the token was taken for a deal id and the invite never opened.
            return arg(2).map { .feature(feature: "deals", screen: "invite", args: ["token": $0]) }
        case "deals", "deal":
            guard let id = arg(2) ?? arg(1) else { return nil }
            return .feature(feature: "deals", screen: "detail", args: ["dealId": id])
        case "deal-invite":
            // The invitation link carries the token the claim call takes, not a deal id: the join screen prefills it and
            // claims it once (LINK-INVITE-01).
            return arg(1).map { .feature(feature: "deals", screen: "invite", args: ["token": $0]) }
        case "classifieds":
            let screen = arg(1) ?? "root"
            let rest = parts.dropFirst(2)
            return .feature(feature: "classifieds", screen: screen, args: rest.isEmpty ? [:] : ["id": rest[0]])
        case "messages", "chat":
            return .feature(feature: "messaging", screen: "thread", args: arg(1).map { ["threadId": $0] } ?? [:])
        case "seller":
            // LINK-SELLER-01: the nine paths the server prints for the store side (`grep "link: " src/server`).
            switch arg(1) {
            case nil, "":
                return .feature(feature: "seller", screen: "root", args: [:])
            case "orders":
                guard let id = arg(2) else { return .feature(feature: "seller", screen: "orders", args: [:]) }
                return .feature(feature: "seller", screen: "order", args: ["sellerOrderId": id])
            case "products":
                guard let id = arg(2) else { return .feature(feature: "seller", screen: "products", args: [:]) }
                return .feature(feature: "seller", screen: "product", args: ["productId": id])
            case "returns":
                guard let id = arg(2) else { return .feature(feature: "seller", screen: "returns", args: [:]) }
                return .feature(feature: "seller", screen: "return", args: ["returnId": id])
            case "questions":
                return .feature(feature: "seller", screen: "questions", args: [:])
            case "withdrawals":
                return .feature(feature: "seller", screen: "payouts", args: [:])
            case "finance":
                return .feature(feature: "seller", screen: "funds", args: [:])
            case "promotions":
                return .feature(feature: "seller", screen: "promotions", args: [:])
            case "settings":
                return .feature(feature: "seller", screen: "store", args: [:])
            case "messages":
                // STOREMSG-01: the notice the server sends a seller when a buyer writes carries
                // `/seller/messages/{id}` (messaging/service.ts prints it, notifications.ts maps the same path to
                // STORE_CONVERSATION). Before this it fell through to the store centre.
                guard let id = arg(2) else { return .feature(feature: "seller", screen: "messages", args: [:]) }
                return .feature(feature: "seller", screen: "message", args: ["threadId": id])
            default:
                // `reviews` and anything else the store side prints without a screen of its own lands on the centre.
                return .feature(feature: "seller", screen: "root", args: [:])
            }
        case "wallet":
            // LINK-WALLET-01: a top-up notice names the wallet tab, so the tab bar follows the screen.
            return .wallet
        case "notifications":
            return .feature(feature: "notifications", screen: "root", args: [:])
        case "payments":
            return arg(1).map { .feature(feature: "payments", screen: "payment", args: ["paymentId": $0]) }
        default:
            return nil
        }
    }

    /// The slug a `/category/{slug}` link names, or nil for every other link.
    static func categorySlug(inPath path: String?) -> String? {
        let parts = (path ?? "").split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0] == "category" else { return nil }
        return parts[1]
    }

    static func categorySlug(in url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "edmn" {
            let parts = ([url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" }).joined(separator: "/")
            return categorySlug(inPath: "/" + parts)
        }
        guard let host = url.host?.lowercased(), hosts.contains(host) else { return nil }
        return categorySlug(inPath: url.path)
    }

    static func categorySlug(inLink link: String?) -> String? {
        guard let link = link?.trimmingCharacters(in: .whitespacesAndNewlines), !link.isEmpty else { return nil }
        if let url = URL(string: link), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" || scheme == "edmn" {
            return categorySlug(in: url)
        }
        return categorySlug(inPath: link)
    }
}
