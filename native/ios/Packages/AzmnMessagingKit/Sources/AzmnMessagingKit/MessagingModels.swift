import Foundation

/// One row of the inbox. The preview is the server's, already trimmed; the app does not build it from the last message.
public struct MessagingConversation: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let otherParty: String
    public let preview: String
    public let lastMessageAt: Date?
    public let unread: Int

    public init(
        id: String,
        title: String,
        otherParty: String,
        preview: String,
        lastMessageAt: Date?,
        unread: Int
    ) {
        self.id = id
        self.title = title
        self.otherParty = otherParty
        self.preview = preview
        self.lastMessageAt = lastMessageAt
        self.unread = unread
    }
}

/// One message in a thread. `hidden` is a message the server has taken out of the conversation (a report that was upheld);
/// it is shown as hidden rather than dropped, so the thread never has a silent gap.
public struct MessagingMessage: Identifiable, Hashable, Sendable {
    public let id: String
    public let body: String
    public let mine: Bool
    public let hidden: Bool
    public let createdAt: Date?
    public let attachments: [String]

    public init(
        id: String,
        body: String,
        mine: Bool,
        hidden: Bool,
        createdAt: Date?,
        attachments: [String]
    ) {
        self.id = id
        self.body = body
        self.mine = mine
        self.hidden = hidden
        self.createdAt = createdAt
        self.attachments = attachments
    }
}

/// One thread: the conversation, its messages, and whether the server lets this side write. A read-only thread keeps its
/// messages and hides the composer.
/// Who a conversation is with, when the server says that party can be blocked: a store or a person. A block hides that
/// party's listings and stops messages in both directions; orders, deals and money in flight are untouched.
public struct MessagingBlockTarget: Hashable, Sendable {
    public let type: String
    public let id: String

    public init(type: String, id: String) {
        self.type = type
        self.id = id
    }
}

public struct MessagingThread: Hashable, Sendable {
    public let id: String
    public let title: String
    public let messages: [MessagingMessage]
    public let canWrite: Bool
    public let readOnlyReason: String?
    /// Nil when the server says this conversation has no party the customer may block (support, system threads).
    public let blockTarget: MessagingBlockTarget?

    public init(
        id: String,
        title: String,
        messages: [MessagingMessage],
        canWrite: Bool,
        readOnlyReason: String?,
        blockTarget: MessagingBlockTarget?
    ) {
        self.id = id
        self.title = title
        self.messages = messages
        self.canWrite = canWrite
        self.readOnlyReason = readOnlyReason
        self.blockTarget = blockTarget
    }
}

/// The inbox tabs the server knows. "all" is the whole list; the others narrow it.
public enum MessagingTab: String, CaseIterable, Sendable {
    case all
    case unread
    case orders
    case deals
    case listings

    /// The ARB key of the tab label, so the view holds no copy.
    public var labelKey: String {
        switch self {
        case .all: return "messages"
        case .unread: return "unread"
        case .orders: return "ordersToHandle"
        case .deals: return "dealsActive"
        case .listings: return "classifieds"
        }
    }
}

/// Which side of the same inbox a screen shows. A conversation is bound to a store order, a protected deal or a listing,
/// and both people in it read the same thread: the buyer under `/conversations`, the store under `/seller/conversations`.
/// The views do not care which side they are drawing, so the side only decides the tabs.
public enum MessagingSide: Sendable {
    case buyer
    case store

    /// The buyer shows all five tabs; the store shows three, the same three the Flutter store inbox shows. The server
    /// accepts all five on both routes.
    public var tabs: [MessagingTab] {
        switch self {
        case .buyer: return MessagingTab.allCases
        case .store: return [.all, .unread, .orders]
        }
    }
}

/// The retry key of one send. The server deduplicates on it, so the same key must survive every retry of the same message
/// and a new key must follow a success; otherwise a retry posts a duplicate or a new message replays the old one.
public struct MessagingOutbox: Sendable {
    public private(set) var key: String

    public init(key: String = UUID().uuidString) {
        self.key = key
    }

    /// The send landed: the next message is a new message.
    public mutating func succeeded() {
        key = UUID().uuidString
    }

    /// A failed send keeps its key, so the retry is the same logical message and cannot post twice.
    public mutating func failed() {}
}

/// When a thread may move its seen cursor. Flutter marks a thread read only for the newest message actually on screen,
/// only while the thread is the route the user is on and the app is in the foreground.
public enum MessagingSeen {
    public static func next(
        routeActive: Bool,
        foreground: Bool,
        newestVisible: String?,
        alreadyMarked: String?
    ) -> String? {
        guard routeActive, foreground, let target = newestVisible, target != alreadyMarked else { return nil }
        return target
    }
}

/// The call surface the app implements, so no generated payload type reaches a view.
public protocol MessagingCalling: Sendable {
    func conversations(_ tab: MessagingTab) async throws -> [MessagingConversation]
    func thread(id: String) async throws -> MessagingThread
    func send(conversationId: String, clientKey: String, body: String) async throws
    func markSeen(conversationId: String, upToMessageId: String?) async throws
    func unreadCount() async throws -> Int
}
