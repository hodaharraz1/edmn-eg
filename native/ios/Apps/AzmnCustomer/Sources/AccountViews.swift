import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The account's own pages. One list, because the tab's card has no room for six entries, and every page below is the
/// server's answer rather than a local copy.
struct AccountBookView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    private struct Row: Identifiable {
        let id: String
        let key: String
    }

    private let rows = [
        Row(id: "profile", key: "personalInfo"),
        Row(id: "wishlist", key: "wishlistTitle"),
        Row(id: "addresses", key: "addressesTitle"),
        // Flutter's `menu-identity` (`account_screens.dart:84`): every order, payment and withdrawal needs it approved.
        Row(id: "identity", key: "identityTitle"),
        Row(id: "blocks", key: "blockedListTitle"),
        Row(id: "sessions", key: "devices"),
        Row(id: "support", key: "myTickets"),
        Row(id: "deletion", key: "accountDeletion"),
    ]

    /// The stored language: Arabic unless the user picked English here.
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.fallback

    /// The language row, first in the list and the same shape as the rest. It does not navigate: it flips the app's
    /// language, and the stored answer is what the next launch starts with.
    private var languageRow: some View {
        Button {
            AppLanguage.select(languageCode == AppLanguage.english ? AppLanguage.fallback : AppLanguage.english)
        } label: {
            HStack {
                Text("language")
                    .font(AzmnCairo.body(.semibold))
                    .foregroundStyle(AzmnColors.textPrimary)
                Spacer()
                Text(verbatim: AppLanguage.displayName(languageCode))
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.textSecondary)
                Image(systemName: "chevron.forward")
                    .font(AzmnCairo.footnote)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
            .padding(AzmnSpacing.md)
            .frame(maxWidth: .infinity)
            .background(AzmnColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                languageRow
                ForEach(rows) { row in
                    Button {
                        router.push(.feature(feature: "account", screen: row.id, args: [:]))
                    } label: {
                        HStack {
                            Text(LocalizedStringKey(row.key))
                                .font(AzmnCairo.body(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(AzmnCairo.footnote)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        .padding(AzmnSpacing.md)
                        .frame(maxWidth: .infinity)
                        .background(AzmnColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.sm)
        }
        .background(AzmnColors.background)
        .azmnScreen("accountTitle")
    }
}

/// The saved products. A tap opens the product; the remove button takes it off the list and the server answers with the
/// list as it stands.
struct WishlistView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    /// Inside the cart page (CART-TOP-01) the cart draws the title, so the screen title is left off.
    var embedded = false

    @State private var items: [WishItemData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busyId: String?
    /// CART-WISHLIST-02: the row whose add is in flight, so one tap adds one product.
    @State private var addingId: String?
    // One key per removal, so a retry after a lost response removes the same item instead of failing as already gone.
    @State private var removeIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, items == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let items, items.isEmpty {
                AzmnMessageState(titleKey: "wishlistEmpty", bodyKey: "wishlistEmptyHint")
            } else if let items {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        ForEach(items) { item in
                            AzmnCard {
                                HStack(alignment: .top, spacing: AzmnSpacing.sm) {
                                    // CART-WISHLIST-02: the saved product shows what it is, like every other list.
                                    RemoteImage(url: item.imageUrl)
                                        .frame(width: 64, height: 64)
                                        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                        Button {
                                            router.push(.product(slug: item.slug))
                                        } label: {
                                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                                Text(item.titleAr)
                                                    .font(AzmnCairo.body(.semibold))
                                                    .foregroundStyle(AzmnColors.textPrimary)
                                                if let price = item.minPricePiastres {
                                                    Text(AzmnMoney.egp(price))
                                                        .font(AzmnCairo.caption)
                                                        .foregroundStyle(AzmnColors.textSecondary)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        HStack(spacing: AzmnSpacing.xs) {
                                            AzmnSecondaryButton(key: "addToCartFromWishlist") {
                                                addToCart(item)
                                            }
                                            .disabled(busyId != nil || addingId != nil)
                                            AzmnSecondaryButton(key: "wishlistRemove") {
                                                Task { await remove(item) }
                                            }
                                            .disabled(busyId != nil)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .modifier(WishlistTitle(embedded: embedded))
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            items = try await model.gateway.wishlist()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    /// CART-WISHLIST-02: one variant in stock goes straight to the cart, exactly as the product card's add does; a
    /// product with choices opens its page so the buyer picks, and a sold-out one does the same so the page can say so.
    private func addToCart(_ item: WishItemData) {
        guard item.inStock, let variant = item.defaultVariantId, item.variantCount <= 1 else {
            router.push(.product(slug: item.slug))
            return
        }
        guard model.session != nil else {
            router.openLogin()
            return
        }
        guard addingId == nil else { return }
        addingId = item.id
        notice = nil
        Task {
            let added = await model.cart.add(variantId: variant)
            notice = added ? "wishlistAddedToCart" : problemKey(model.cart.errorCode ?? "network")
            addingId = nil
        }
    }

    private func remove(_ item: WishItemData) async {
        guard let id = UUID(uuidString: item.id) else { return }
        busyId = item.id
        notice = nil
        do {
            items = try await model.gateway.removeWishlistItem(id, idempotencyKey: removeIntent.key)
            removeIntent.onSuccess()
            notice = "wishlistRemoved"
        } catch let refused as AuthFailure {
            removeIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            removeIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busyId = nil
    }
}

/// The address the book asked to edit. The route's args are strings, so the address itself is handed over here rather
/// than rebuilt from an id the API cannot resolve on its own (there is no single-address read).
@MainActor
enum AddressEditHandoff {
    static var address: AccountAddressData?
}

/// The address book: every saved address with the default marked, an edit and a delete. Editing reuses the create form
/// that checkout owns, in its edit mode, so the two can never drift apart.
struct AddressBookView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [AccountAddressData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var deleteIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, items == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let items {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        ForEach(items) { address in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    HStack {
                                        Text(address.label)
                                            .font(AzmnCairo.body(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        if address.isDefault {
                                            AzmnStatusChip(key: "defaultAddress", tone: .success)
                                        }
                                    }
                                    Text(address.line)
                                        .font(AzmnCairo.body)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(address.phone)
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                    HStack(spacing: AzmnSpacing.xs) {
                                        AzmnSecondaryButton(key: "edit") {
                                            AddressEditHandoff.address = address
                                            router.push(.feature(feature: "account", screen: "addressEdit", args: [:]))
                                        }
                                        AzmnSecondaryButton(key: "delete") {
                                            Task { await remove(address) }
                                        }
                                    }
                                    .disabled(busy)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("addressesTitle")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            items = try await model.gateway.addresses()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func remove(_ address: AccountAddressData) async {
        guard let id = UUID(uuidString: address.id) else { return }
        busy = true
        notice = nil
        do {
            try await model.gateway.deleteAddress(id, idempotencyKey: deleteIntent.key)
            deleteIntent.onSuccess()
            items = try await model.gateway.addresses()
        } catch let refused as AuthFailure {
            deleteIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            deleteIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// One saved address in the form's edit mode. Reached without a handoff (a link naming the screen), it says the address
/// is not there instead of drawing an empty form that would save a second address.
struct AddressEditView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if let address = AddressEditHandoff.address {
                AddressFormView(model: model, editing: address)
            } else {
                AzmnMessageState(titleKey: "stateNotFoundTitle", bodyKey: "errorNotFound")
            }
        }
        .background(AzmnColors.background)
    }
}

/// The blocked stores and people, each one unblockable. The server's list is the only source.
struct BlocksView: View {
    @ObservedObject var model: AppModel

    @State private var items: [BlockedTargetData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var unblockIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, items == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let items, items.isEmpty {
                AzmnMessageState(titleKey: "blockedListEmpty", bodyKey: "blockedListEmptyBody")
            } else if let items {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        ForEach(items) { block in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(block.name)
                                        .font(AzmnCairo.body(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(LocalizedStringKey(block.kind == "SELLER" ? "blockedKindStore" : "blockedKindUser"))
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                    AzmnSecondaryButton(key: "unblock") {
                                        Task { await unblock(block) }
                                    }
                                    .disabled(busy)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("blockedListTitle")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            items = try await model.gateway.blocks()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func unblock(_ block: BlockedTargetData) async {
        guard let target = UUID(uuidString: block.targetId) else { return }
        busy = true
        notice = nil
        do {
            items = try await model.gateway.removeBlock(kind: block.kind, targetId: target, idempotencyKey: unblockIntent.key)
            unblockIntent.onSuccess()
            notice = "unblockDone"
        } catch let refused as AuthFailure {
            unblockIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            unblockIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The devices signed in to this account, with a sign-out for each and one for all the others.
struct SessionsView: View {
    @ObservedObject var model: AppModel

    @State private var items: [DeviceSessionData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    // One key per session action: revoking twice is harmless, but a retry of the same revoke must stay the same intent.
    @State private var revokeIntent = IdempotencyIntent()
    @State private var revokeOthersIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, items == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let items {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        ForEach(items) { session in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    HStack {
                                        Text(session.name)
                                            .font(AzmnCairo.body(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        if session.current {
                                            AzmnStatusChip(key: "thisDevice", tone: .success)
                                        }
                                    }
                                    Text(AzmnDate.dateTime(session.lastSeenAt))
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                    if !session.current {
                                        AzmnSecondaryButton(key: "signOutDevice") {
                                            Task { await revoke(session) }
                                        }
                                        .disabled(busy)
                                    }
                                }
                            }
                        }
                        AzmnPrimaryButton(key: "signOutOtherDevices", loading: busy) {
                            Task { await revokeOthers() }
                        }
                        .disabled(busy)
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("devices")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            items = try await model.gateway.sessions()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func revoke(_ session: DeviceSessionData) async {
        busy = true
        notice = nil
        do {
            try await model.gateway.revokeSession(session.id, idempotencyKey: revokeIntent.key)
            revokeIntent.onSuccess()
            items = try await model.gateway.sessions()
        } catch let refused as AuthFailure {
            revokeIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            revokeIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }

    private func revokeOthers() async {
        busy = true
        notice = nil
        do {
            try await model.gateway.revokeOtherSessions(idempotencyKey: revokeOthersIntent.key)
            revokeOthersIntent.onSuccess()
            items = try await model.gateway.sessions()
        } catch let refused as AuthFailure {
            revokeOthersIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            revokeOthersIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The deletion request: the state the server has, the blockers that stop it, and the two actions. Nothing is deleted
/// from the app; the request is recorded and a person finishes it.
struct AccountDeletionView: View {
    @ObservedObject var model: AppModel

    @State private var request: DeletionRequestData?
    @State private var loaded = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var reason = ""
    @State private var busy = false
    @State private var requestIntent = IdempotencyIntent()
    @State private var cancelIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if loaded {
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        if let notice {
                            AzmnNotice(key: notice, tone: .info)
                        }
                        AzmnNotice(key: "accountDeletionBody", tone: .info)
                        if let request {
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    AzmnKeyValue(name: String(localized: "accountDeletionPending"), value: request.status)
                                    if let created = request.createdAt {
                                        AzmnKeyValue(
                                            name: String(localized: "accountDeletionRequestedAt"),
                                            value: AzmnDate.date(created)
                                        )
                                    }
                                    if !request.blockers.isEmpty {
                                        AzmnSectionHeader(key: "accountDeletionBlockedTitle")
                                        Text("accountDeletionBlockedBody")
                                            .font(AzmnCairo.body)
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        ForEach(request.blockers) { blocker in
                                            Text(blocker.label + " (" + String(blocker.count) + ")")
                                                .font(AzmnCairo.caption)
                                                .foregroundStyle(AzmnColors.textSecondary)
                                        }
                                    }
                                }
                            }
                            AzmnSecondaryButton(key: "accountDeletionCancel") {
                                Task { await cancel() }
                            }
                            .disabled(busy)
                        } else {
                            AzmnField(key: "accountDeletionReasonHint", text: $reason)
                            AzmnPrimaryButton(key: "accountDeletionSubmit", loading: busy) {
                                Task { await submit() }
                            }
                            .disabled(busy)
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("accountDeletion")
        .task { await load() }
    }

    private func load() async {
        failure = nil
        do {
            request = try await model.gateway.deletionRequest()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loaded = true
    }

    private func submit() async {
        busy = true
        notice = nil
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await model.gateway.requestDeletion(reason: trimmed.isEmpty ? nil : trimmed, idempotencyKey: requestIntent.key)
            requestIntent.onSuccess()
            notice = "accountDeletionSent"
            await load()
        } catch let refused as AuthFailure {
            requestIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            requestIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }

    private func cancel() async {
        busy = true
        notice = nil
        do {
            try await model.gateway.cancelDeletion(idempotencyKey: cancelIntent.key)
            cancelIntent.onSuccess()
            notice = "accountDeletionCancelled"
            await load()
        } catch let refused as AuthFailure {
            cancelIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            cancelIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The wishlist's own title and «؟», left off when the cart page hosts the list.
private struct WishlistTitle: ViewModifier {
    let embedded: Bool

    func body(content: Content) -> some View {
        if embedded {
            content
        } else {
            content.azmnScreen("wishlistTitle")
        }
    }
}
