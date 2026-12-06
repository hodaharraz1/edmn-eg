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
            if !model.ready {
                ProgressView()
            } else if model.session == nil {
                LoginView(model: model)
            } else {
                MeView(model: model)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .task { await model.restore() }
    }
}
