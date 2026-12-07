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
        Row(id: "wishlist", key: "wishlistTitle"),
        Row(id: "addresses", key: "addressesTitle"),
        Row(id: "blocks", key: "blockedListTitle"),
        Row(id: "sessions", key: "devices"),
        Row(id: "support", key: "myTickets"),
        Row(id: "deletion", key: "accountDeletion"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                ForEach(rows) { row in
                    Button {
                        router.push(.feature(feature: "account", screen: row.id, args: [:]))
                    } label: {
                        HStack {
                            Text(LocalizedStringKey(row.key))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.footnote)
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
        .navigationTitle("accountTitle")
    }
}

/// The saved products. A tap opens the product; the remove button takes it off the list and the server answers with the
/// list as it stands.
struct WishlistView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [WishItemData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busyId: String?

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
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Button {
                                        router.push(.product(slug: item.slug))
                                    } label: {
                                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                            Text(item.titleAr)
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(AzmnColors.textPrimary)
                                            if let price = item.minPricePiastres {
                                                Text(AzmnMoney.egp(price))
                                                    .font(.caption)
                                                    .foregroundStyle(AzmnColors.textSecondary)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    AzmnSecondaryButton(key: "wishlistRemove") {
                                        Task { await remove(item) }
                                    }
                                    .disabled(busyId != nil)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.sm)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("wishlistTitle")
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

    private func remove(_ item: WishItemData) async {
        guard let id = UUID(uuidString: item.id) else { return }
        busyId = item.id
        notice = nil
        do {
            items = try await model.gateway.removeWishlistItem(id)
            notice = "wishlistRemoved"
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
        }
        busyId = nil
    }
}

/// The address book: every saved address with the default marked, and a delete. Editing an address reuses the create
/// form's body, which the checkout package owns, so this page only reads and deletes.
struct AddressBookView: View {
    @ObservedObject var model: AppModel

    @State private var items: [AccountAddressData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false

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
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        if address.isDefault {
                                            AzmnStatusChip(key: "defaultAddress", tone: .success)
                                        }
                                    }
                                    Text(address.line)
                                        .font(.body)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(address.phone)
                                        .font(.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                    AzmnSecondaryButton(key: "delete") {
                                        Task { await remove(address) }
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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("addressesTitle")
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
            try await model.gateway.deleteAddress(id)
            items = try await model.gateway.addresses()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
        }
        busy = false
    }
}

/// The blocked stores and people, each one unblockable. The server's list is the only source.
struct BlocksView: View {
    @ObservedObject var model: AppModel

    @State private var items: [BlockedTargetData]?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false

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
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(LocalizedStringKey(block.kind == "SELLER" ? "blockedKindStore" : "blockedKindUser"))
                                        .font(.caption)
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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("blockedListTitle")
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
            items = try await model.gateway.removeBlock(kind: block.kind, targetId: target)
            notice = "unblockDone"
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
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
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        if session.current {
                                            AzmnStatusChip(key: "thisDevice", tone: .success)
                                        }
                                    }
                                    Text(AzmnDate.dateTime(session.lastSeenAt))
                                        .font(.caption)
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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("devices")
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
            try await model.gateway.revokeSession(session.id)
            items = try await model.gateway.sessions()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
        }
        busy = false
    }

    private func revokeOthers() async {
        busy = true
        notice = nil
        do {
            try await model.gateway.revokeOtherSessions()
            items = try await model.gateway.sessions()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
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
                                            .font(.body)
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        ForEach(request.blockers) { blocker in
                                            Text(blocker.label + " (" + String(blocker.count) + ")")
                                                .font(.caption)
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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("accountDeletion")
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
            try await model.gateway.requestDeletion(reason: trimmed.isEmpty ? nil : trimmed)
            notice = "accountDeletionSent"
            await load()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
        }
        busy = false
    }

    private func cancel() async {
        busy = true
        notice = nil
        do {
            try await model.gateway.cancelDeletion()
            notice = "accountDeletionCancelled"
            await load()
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = "errorNetwork"
        }
        busy = false
    }
}
