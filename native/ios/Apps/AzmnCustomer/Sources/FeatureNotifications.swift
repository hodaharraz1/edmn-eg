import AzmnCore
import AzmnNotificationsKit
import SwiftUI
import UIKit

/// The notification centre on iOS, wired to the shell.
///
/// The kit owns the rows and the notice; this file loads through the app's gateway (which implements NotificationsCalling),
/// marks a notification read before it opens it, and turns the server's link into a route with the same deep-link table
/// the shell uses. A link this build has no screen for marks the notification read and opens nothing.
struct NotificationsFeature: AzmnFeature {
    let id = "notifications"

    func screen(_ screen: String, args: [String: String], env: FeatureEnv) -> AnyView {
        AnyView(NotificationsCentreScreen(env: env))
    }
}

private struct NotificationsCentreScreen: View {
    let env: FeatureEnv

    @State private var notifications: [AppNotification] = []
    @State private var loading = true
    @State private var failure: String?
    @State private var permission: PushPermission = .unknown
    @State private var registration: PushRegistration = .notRegistered

    var body: some View {
        Group {
            if loading, notifications.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let failure, notifications.isEmpty {
                AzmnMessageState(titleKey: problemKey(failure), actionKey: "retry") { Task { await load() } }
            } else {
                VStack(spacing: 0) {
                    if permission != .granted {
                        PushNoticeView(
                            permission: permission,
                            registration: registration,
                            onOpenSettings: openSettings,
                            onRetry: { Task { await register() } }
                        )
                        .padding(.horizontal, AzmnSpacing.screen)
                        .padding(.top, AzmnSpacing.xs)
                    }
                    NotificationsView(
                        notifications: notifications,
                        onOpen: open,
                        onMarkAllRead: { Task { await markAllRead() } }
                    )
                }
            }
        }
        .background(AzmnColors.background)
        .task {
            await load()
            await PushRegistrationService.shared.state { permissionState, registrationState in
                permission = permissionState
                registration = registrationState
            }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            notifications = try await env.model.gateway.notifications()
        } catch {
            failure = Problem.code(error)
        }
        loading = false
    }

    /// Opening a notification is two things and nothing else: it becomes read, and its link becomes a route.
    private func open(_ notification: AppNotification) {
        if !notification.read {
            notifications = notifications.map { entry in
                guard entry.id == notification.id else { return entry }
                return AppNotification(
                    id: entry.id,
                    title: entry.title,
                    body: entry.body,
                    createdAt: entry.createdAt,
                    read: true,
                    link: entry.link
                )
            }
            Task { try? await env.model.gateway.markRead(id: notification.id) }
        }
        if let route = DeepLinks.route(forPath: notification.link) {
            env.router.open(route)
        }
    }

    private func markAllRead() async {
        do {
            try await env.model.gateway.markAllRead()
            await load()
        } catch {
            failure = Problem.code(error)
        }
    }

    private func register() async {
        let result = await PushRegistrationService.shared.register(gateway: env.model.gateway)
        permission = result.permission
        registration = result.registration
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
