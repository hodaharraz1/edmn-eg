import AzmnAPIMobile
import AzmnCore
import AzmnSessionKit
import OpenAPIURLSession
import SwiftUI

@main
struct AzmnCustomerApp: App {
    @StateObject private var model: AppModel

    init() {
        // The object graph, built once: Keychain store, generated client (staging until NATIVE-11 adds the flavour that
        // switches it), session manager, model.
        let store = KeychainSessionStore()
        let client = Client(
            serverURL: URL(string: "https://edmn-staging.vercel.app")!,
            transport: URLSessionTransport(),
            middlewares: [
                SessionHeaders(
                    token: { store.read()?.accessToken },
                    installationId: { store.installationId() }
                )
            ]
        )
        let gateway = GeneratedGateway(client: client)
        let sessions = SessionManager(store: store, gateway: gateway)
        _model = StateObject(
            wrappedValue: AppModel(sessions: sessions, gateway: gateway, appVersion: AzmnCustomerApp.version)
        )
    }

    var body: some Scene {
        WindowGroup { RootView(model: model) }
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }
}

/// Arabic is the default and RTL is forced here, not left to the device language: the Flutter app is Arabic-first and
/// the generated catalog's source language is Arabic (D1: same structure, native idiom).
struct RootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if let reason = model.blockReason {
                BlockedView(model: model, reason: reason)
            } else if !model.ready {
                ProgressView()
            } else {
                AppShell(model: model)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .task {
            await model.restore()
            // The gate is read on the first frame, before anyone signs in: the server decides, the app only obeys.
            await model.loadAppConfig()
        }
        .onOpenURL { url in ShellHooks.shared.open(url: url) }
    }
}

/// The whole app, replaced by one sentence: the store needs an update, or the platform is under maintenance. The update
/// case has no retry - nothing on the phone can make the store carry a newer build - and maintenance does, because it is
/// the only way out of that screen without restarting the app.
struct BlockedView: View {
    @ObservedObject var model: AppModel
    let reason: String

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            Text(LocalizedStringKey(reason == "update" ? "updateRequiredTitle" : "maintenanceTitle"))
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(AzmnColors.textPrimary)
            Text(LocalizedStringKey(reason == "update" ? "updateRequiredBody" : "maintenanceBody"))
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(AzmnColors.textSecondary)
            if reason != "update" {
                AzmnSecondaryButton(key: "retry") {
                    Task { await model.loadAppConfig() }
                }
                .padding(.top, AzmnSpacing.md)
            }
        }
        .padding(AzmnSpacing.screen)
    }
}
