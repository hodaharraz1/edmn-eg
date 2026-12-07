import AzmnCore
import SwiftUI

/// One row of the notification centre: title, body, when, and an unread dot. Tapping opens the link the server sent.
public struct NotificationRow: View {
    private let notification: AppNotification
    private let whenText: String?
    private let onOpen: () -> Void

    public init(notification: AppNotification, whenText: String?, onOpen: @escaping () -> Void) {
        self.notification = notification
        self.whenText = whenText
        self.onOpen = onOpen
    }

    public var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: AzmnSpacing.sm) {
                Circle()
                    .fill(notification.read ? AzmnColors.subtle : AzmnColors.primary)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(notification.title)
                        .font(AzmnType.bodyStrong.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .multilineTextAlignment(.leading)
                    if !notification.body.isEmpty {
                        Text(notification.body)
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    if let whenText {
                        Text(whenText)
                            .font(AzmnType.caption.font)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(AzmnSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
        }
        .buttonStyle(.plain)
    }
}

/// The notification centre: the list, "mark all read" while anything is unread, and an honest empty state.
public struct NotificationsView: View {
    private let notifications: [AppNotification]
    private let onOpen: (AppNotification) -> Void
    private let onMarkAllRead: () -> Void

    public init(
        notifications: [AppNotification],
        onOpen: @escaping (AppNotification) -> Void,
        onMarkAllRead: @escaping () -> Void
    ) {
        self.notifications = notifications
        self.onOpen = onOpen
        self.onMarkAllRead = onMarkAllRead
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if notifications.contains(where: { !$0.read }) {
                    Button(action: onMarkAllRead) {
                        Text("markAllRead")
                            .font(AzmnType.button.font)
                            .foregroundStyle(AzmnColors.primary)
                            .frame(maxWidth: .infinity, minHeight: AzmnSizes.minTouch)
                            .overlay(Capsule().stroke(AzmnColors.primary, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                if notifications.isEmpty {
                    Text("notificationsEmpty")
                        .font(AzmnType.cardTitle.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    ForEach(notifications) { notification in
                        NotificationRow(
                            notification: notification,
                            whenText: NotificationsFormat.whenText(notification.createdAt),
                            onOpen: { onOpen(notification) }
                        )
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
    }
}

/// The push notice: what the app will and will not do, and where to fix a denial. It never asks for permission itself;
/// the app asks at the moment the user turns notifications on.
public struct PushNoticeView: View {
    private let permission: PushPermission
    private let registration: PushRegistration
    private let onOpenSettings: () -> Void
    private let onRetry: () -> Void

    public init(
        permission: PushPermission,
        registration: PushRegistration,
        onOpenSettings: @escaping () -> Void,
        onRetry: @escaping () -> Void
    ) {
        self.permission = permission
        self.registration = registration
        self.onOpenSettings = onOpenSettings
        self.onRetry = onRetry
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            switch permission {
            case .denied:
                Text("pushDeniedBody")
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                Button(action: onOpenSettings) {
                    Text("openSettings")
                        .font(AzmnType.button.font)
                        .foregroundStyle(AzmnColors.primary)
                }
                .buttonStyle(.plain)
            case .granted, .unknown:
                Text(registration == .failed ? "pushFailedBody" : "pushBody")
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                if registration == .failed {
                    Button(action: onRetry) {
                        Text("retry")
                            .font(AzmnType.button.font)
                            .foregroundStyle(AzmnColors.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AzmnSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.card))
    }
}

/// Time formatting for a notification row: the time today, the day before that.
public enum NotificationsFormat {
    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_EG")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_EG")
        formatter.dateFormat = "d MMM"
        return formatter
    }()

    public static func whenText(_ date: Date?) -> String? {
        guard let date else { return nil }
        let calendar = Calendar.current
        return calendar.isDateInToday(date) ? time.string(from: date) : day.string(from: date)
    }
}
