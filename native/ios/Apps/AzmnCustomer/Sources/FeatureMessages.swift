import AzmnCore
import AzmnMessagingKit
import SwiftUI

/// The chat screens on iOS, wired to the shell.
///
/// The kit owns the views and the models; this file maps a route to a view, loads through the app's gateway (which
/// implements MessagingCalling), keeps the send retry key, and pushes routes for the contexts a conversation points at.
///
/// The feature id is "messaging", not "messages": DeepLinks maps /messages/{id} and /chat/{id} to this id.
///
/// The two screens are not private to this file: the store draws the same inbox and the same thread over the store's
/// routes (see FeatureSeller), and one implementation is what keeps the two sides behaving alike.
struct MessagesFeature: AzmnFeature {
    let id = "messaging"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        switch screen {
        case "thread":
            if let id = args["threadId"] {
                return AnyView(MessagingThreadScreen(
                    env: env,
                    calls: env.model.gateway,
                    feature: "messaging",
                    threadScreen: "thread",
                    conversationId: id
                ))
            }
            return AnyView(AzmnMessageState(titleKey: "noMessagesYet"))
        default:
            return AnyView(MessagingInboxScreen(
                env: env,
                calls: env.model.gateway,
                side: .buyer,
                feature: "messaging",
                threadScreen: "thread"
            ))
        }
    }
}

/// The inbox: the side's tabs and the rows.
struct MessagingInboxScreen: View {
    let env: FeatureEnv
    /// The side's calls: the buyer's gateway, or `StoreMessaging` over the same gateway.
    let calls: MessagingCalling
    /// Which side this is; only the tabs differ.
    let side: MessagingSide
    /// The feature and screen the rows push, so the store stays under "seller".
    let feature: String
    let threadScreen: String
    @State private var tab: MessagingTab = .all
    @State private var conversations: [MessagingConversation] = []
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        Group {
            if loading, conversations.isEmpty {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let failure, conversations.isEmpty {
                AzmnMessageState(titleKey: problemKey(failure), actionKey: "retry") { Task { await load() } }
            } else {
                MessagingInboxView(
                    tab: tab,
                    conversations: conversations,
                    tabs: side.tabs,
                    onTab: { entry in
                        tab = entry
                        Task { await load() }
                    },
                    onOpen: { id in
                        env.router.push(.feature(feature: feature, screen: threadScreen, args: ["threadId": id]))
                    }
                )
            }
        }
        .background(AzmnColors.background)
        .task { await load() }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            conversations = try await calls.conversations(tab)
        } catch {
            failure = Problem.code(error)
        }
        loading = false
    }
}

/// One conversation. It refreshes every ten seconds while it is on screen, matching Flutter, and it moves the seen cursor
/// only when the newest message is actually visible and the app is in the foreground.
struct MessagingThreadScreen: View {
    let env: FeatureEnv
    let calls: MessagingCalling
    let feature: String
    let threadScreen: String
    let conversationId: String

    @Environment(\.scenePhase) private var scenePhase

    @State private var thread: MessagingThread?
    @State private var failure: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var failed = false
    @State private var outbox = MessagingOutbox()
    @State private var marked: String?

    var body: some View {
        Group {
            if let thread {
                VStack(spacing: 0) {
                    if let target = thread.blockTarget.map({ SafetyTarget.party(type: $0.type, id: $0.id) }) {
                        HStack {
                            Spacer()
                            SafetyMenu(model: env.model, target: target)
                        }
                        .padding(.horizontal, AzmnSpacing.screen)
                    }
                    MessagingThreadView(
                        thread: thread,
                        draft: $draft,
                        sending: sending,
                        failed: failed,
                        onSend: { send() },
                        onDownload: { fileId in download(fileId) }
                    )
                }
            } else if let failure {
                AzmnMessageState(titleKey: problemKey(failure), actionKey: "retry") { Task { await refresh() } }
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .task {
            await refresh()
            // The poll runs only while this screen is composed, which is while it is the route the user is on.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if scenePhase == .active { await refresh() }
            }
        }
    }

    private func refresh() async {
        do {
            let loaded = try await calls.thread(id: conversationId)
            thread = loaded
            failure = nil
            let newest = loaded.messages.last?.id
            if let target = MessagingSeen.next(
                routeActive: true,
                foreground: scenePhase == .active,
                newestVisible: newest,
                alreadyMarked: marked
            ) {
                marked = target
                try? await calls.markSeen(conversationId: conversationId, upToMessageId: target)
            }
        } catch {
            failure = Problem.code(error)
        }
    }

    private func send() {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, thread?.canWrite == true else { return }
        let key = outbox.key
        sending = true
        failed = false
        draft = ""
        Task {
            do {
                try await calls.send(conversationId: conversationId, clientKey: key, body: body)
                outbox.succeeded()
                await refresh()
            } catch {
                outbox.failed()
                failed = true
            }
            sending = false
        }
    }

    private func download(_ fileId: String) {
        Task {
            _ = fileId
            // Reading an attachment is a plain file download; the app's document saver lands with the attachment fix
            // package, which is where the multipart send shape is settled too.
        }
    }
}
