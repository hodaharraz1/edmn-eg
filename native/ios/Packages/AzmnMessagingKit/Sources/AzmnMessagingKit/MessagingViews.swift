import AzmnCore
import SwiftUI

/// The inbox: the side's tabs, the rows with their unread badge, and an honest empty state.
///
/// The view takes data and closures, never a client. Copy comes from the ARB keys the app ships, through
/// `LocalizedStringKey`.
public struct MessagingInboxView: View {
    private let tab: MessagingTab
    private let conversations: [MessagingConversation]
    private let tabs: [MessagingTab]
    private let onTab: (MessagingTab) -> Void
    private let onOpen: (String) -> Void

    /// [tabs] is the side's own list (`MessagingSide.tabs`): the buyer draws five, the store three. It defaults to all
    /// five so the buyer's call site reads exactly as it did.
    public init(
        tab: MessagingTab,
        conversations: [MessagingConversation],
        tabs: [MessagingTab] = MessagingTab.allCases,
        onTab: @escaping (MessagingTab) -> Void,
        onOpen: @escaping (String) -> Void
    ) {
        self.tab = tab
        self.conversations = conversations
        self.tabs = tabs
        self.onTab = onTab
        self.onOpen = onOpen
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        ForEach(tabs, id: \.self) { entry in
                            Button {
                                onTab(entry)
                            } label: {
                                Text(LocalizedStringKey(entry.labelKey))
                                    .font(AzmnType.secondary.font)
                                    .foregroundStyle(entry == tab ? AzmnColors.onPrimary : AzmnColors.textPrimary)
                                    .padding(.horizontal, AzmnSpacing.sm)
                                    .padding(.vertical, AzmnSpacing.xs)
                                    .background(entry == tab ? AzmnColors.primary : AzmnColors.surface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if conversations.isEmpty {
                    Text("noMessagesYet")
                        .font(AzmnType.cardTitle.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(conversations) { conversation in
                        Button {
                            onOpen(conversation.id)
                        } label: {
                            HStack(alignment: .center, spacing: AzmnSpacing.sm) {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(conversation.title.isEmpty ? conversation.otherParty : conversation.title)
                                        .font(AzmnType.cardTitle.font)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                        .lineLimit(1)
                                    Text(conversation.preview)
                                        .font(AzmnType.secondary.font)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if conversation.unread > 0 {
                                    Text("\(conversation.unread)")
                                        .font(AzmnType.caption.font)
                                        .foregroundStyle(AzmnColors.onPrimary)
                                        .padding(.horizontal, AzmnSpacing.xs)
                                        .padding(.vertical, 2)
                                        .background(AzmnColors.primary, in: Capsule())
                                }
                            }
                            .padding(AzmnSpacing.sm)
                            .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
    }
}

/// One conversation: the bubbles, the composer, and the read-only notice when the server says this side cannot write.
public struct MessagingThreadView: View {
    private let thread: MessagingThread
    private let draft: Binding<String>
    private let sending: Bool
    private let failed: Bool
    private let onSend: () -> Void
    private let onDownload: (String) -> Void

    public init(
        thread: MessagingThread,
        draft: Binding<String>,
        sending: Bool,
        failed: Bool,
        onSend: @escaping () -> Void,
        onDownload: @escaping (String) -> Void
    ) {
        self.thread = thread
        self.draft = draft
        self.sending = sending
        self.failed = failed
        self.onSend = onSend
        self.onDownload = onDownload
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        ForEach(thread.messages) { message in
                            bubble(message).id(message.id)
                            if !message.attachments.isEmpty {
                                ForEach(message.attachments, id: \.self) { attachment in
                                    Button {
                                        onDownload(attachment)
                                    } label: {
                                        Text("downloadPdf")
                                            .font(AzmnType.caption.font)
                                            .foregroundStyle(AzmnColors.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AzmnSpacing.screen)
                    .padding(.vertical, AzmnSpacing.md)
                }
                .onChange(of: thread.messages.count) { _, _ in
                    if let last = thread.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            if thread.canWrite {
                HStack(spacing: AzmnSpacing.xs) {
                    TextField("typeMessage", text: draft, axis: .vertical)
                        .font(AzmnType.body.font)
                        .lineLimit(1...4)
                        .padding(AzmnSpacing.sm)
                        .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.field))
                    Button(action: onSend) {
                        if sending {
                            ProgressView()
                        } else {
                            Text("send")
                                .font(AzmnType.button.font)
                                .foregroundStyle(AzmnColors.onPrimary)
                                .padding(.horizontal, AzmnSpacing.md)
                                .frame(minHeight: AzmnSizes.minTouch)
                                .background(AzmnColors.primary, in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                }
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.vertical, AzmnSpacing.xs)
                .background(AzmnColors.surface)
                if failed {
                    Text("messageNotSentRetry")
                        .font(AzmnType.caption.font)
                        .foregroundStyle(AzmnColors.error)
                }
            } else {
                Text("conversationReadOnly")
                    .font(AzmnType.caption.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AzmnSpacing.sm)
                    .background(AzmnColors.surface)
            }
        }
        .background(AzmnColors.background)
    }

    private func bubble(_ message: MessagingMessage) -> some View {
        HStack {
            if message.mine { Spacer(minLength: AzmnSpacing.lg) }
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text(message.hidden ? String(localized: "messageHidden") : message.body)
                    .font(AzmnType.body.font)
                    .foregroundStyle(message.hidden ? AzmnColors.textSecondary : (message.mine ? AzmnColors.onPrimary : AzmnColors.textPrimary))
            }
            .padding(.horizontal, AzmnSpacing.sm)
            .padding(.vertical, AzmnSpacing.xs)
            .background(
                message.hidden ? AzmnColors.subtle : (message.mine ? AzmnColors.primary : AzmnColors.surface),
                in: RoundedRectangle(cornerRadius: AzmnRadii.card)
            )
            if !message.mine { Spacer(minLength: AzmnSpacing.lg) }
        }
        .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
    }
}
