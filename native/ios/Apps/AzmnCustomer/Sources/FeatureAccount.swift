import SwiftUI

/// The account's own pages. The tab's card keeps one entry that opens this list, and each page below is a screen of its
/// own so a deep link can reach it by name.
struct AccountFeature: AzmnFeature {
    let id = "account"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "profile":
            return AnyView(ProfileEditView(model: env.model))
        case "wishlist":
            return AnyView(WishlistView(model: env.model, router: env.router))
        case "addresses":
            return AnyView(AddressBookView(model: env.model, router: env.router))
        case "addressEdit":
            return AnyView(AddressEditView(model: env.model))
        case "identity":
            return AnyView(IdentityView(model: env.model))
        case "blocks":
            return AnyView(BlocksView(model: env.model))
        case "sessions":
            return AnyView(SessionsView(model: env.model))
        case "deletion":
            return AnyView(AccountDeletionView(model: env.model))
        case "legal":
            return AnyView(LegalView(model: env.model, slug: args["slug"] ?? "terms"))
        case "support":
            return AnyView(SupportTicketsView(model: env.model, router: env.router))
        case "ticket":
            return AnyView(SupportTicketView(model: env.model, ticketId: args["ticketId"] ?? ""))
        default:
            return AnyView(AccountBookView(model: env.model, router: env.router))
        }
    }
}
