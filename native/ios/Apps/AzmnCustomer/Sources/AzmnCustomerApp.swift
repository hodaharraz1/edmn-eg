import AzmnAPIMobile
import AzmnNotificationsKit
import AzmnCore
import AzmnSessionKit
import Foundation
import OpenAPIURLSession
import SwiftUI

@main
struct AzmnCustomerApp: App {
    /// The one place APNs can hand the device token over, and the one place a tapped notice is read.
    @UIApplicationDelegateAdaptor(AzmnCustomerAppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel

    init() {
        // Before any string is read: a phone set to English must still start Arabic (AppLanguage explains why).
        AppLanguage.applyStored()
        // The object graph, built once: Keychain store, generated client, session manager, model. The server comes from
        // the AZMN_API_BASE_URL build setting (copied into Info.plist); a build that sets nothing gets staging, which is
        // what the store builds use today.
        let store = KeychainSessionStore()
        let client = Client(
            serverURL: AzmnCustomerApp.serverURL,
            transport: URLSessionTransport(),
            middlewares: [
                SessionHeaders(
                    token: { store.read()?.accessToken },
                    installationId: { store.installationId() }
                )
            ]
        )
        let gateway = GeneratedGateway(client: client)
        // Push: the delegate needs the gateway and has no environment to read it from, so it is handed over once here,
        // before any token can arrive.
        PushRegistrationService.shared.attach(gateway: gateway)
        let sessions = SessionManager(store: store, gateway: gateway)
        _model = StateObject(
            wrappedValue: AppModel(sessions: sessions, gateway: gateway, appVersion: AzmnCustomerApp.version)
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                // Flutter clamps the reader's text scale to 0.85-1.35 for the whole app; the native root holds the same
                // range instead of letting an accessibility size stretch a layout the product never designed for.
                .dynamicTypeSize(AzmnTextScale.dynamicTypeRange)
        }
    }

    /// The address the build was pointed at, or staging when the key is absent or unusable: a missing setting must not
    /// stop the app from starting.
    private static var serverURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: "AZMN_API_BASE_URL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://edmn-staging.vercel.app")!
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }
}

/// Arabic is the default and both the language and the layout direction are set here, not left to the device: the
/// Flutter app is Arabic-first and the generated catalog's source language is Arabic (D1: same structure, native
/// idiom). The language comes from `AppLanguage`, so the account screen's row changes this screen at once.
struct RootView: View {
    @ObservedObject var model: AppModel
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.fallback
    /// Flutter's `appPrefs` "onboarded": once the board's three pages are finished, they are not shown again.
    @AppStorage("onboarded") private var onboarded = false
    /// Set when the buyer left the onboarding through the sign-in link, so the shell opens the login on its first frame.
    @State private var openLogin = false

    var body: some View {
        Group {
            if let reason = model.blockReason {
                BlockedView(model: model, reason: reason)
            } else if !model.ready {
                AzmnSplash()
            } else if !onboarded && model.session == nil {
                // Flutter sends a buyer who has never finished the pages to /onboarding before the app; a signed-in
                // buyer skips it, because the pages are an introduction, not a gate.
                OnboardingView { wantsLogin in
                    onboarded = true
                    openLogin = wantsLogin
                }
            } else {
                AppShell(model: model, startAtLogin: openLogin)
            }
        }
        .environment(\.layoutDirection, languageCode == AppLanguage.english ? .leftToRight : .rightToLeft)
        .environment(\.locale, Locale(identifier: languageCode))
        .task {
            await model.restore()
            // The gate is read on the first frame, before anyone signs in: the server decides, the app only obeys.
            await model.loadAppConfig()
            // PUSH-REG-01: a phone that already allowed notifications registers its token at launch, so the server has it
            // without the buyer ever opening the notifications screen.
            if model.session != nil { await PushRegistrationService.shared.refreshRegistration() }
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
                .font(AzmnCairo.title3(.bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(AzmnColors.textPrimary)
            Text(LocalizedStringKey(reason == "update" ? "updateRequiredBody" : "maintenanceBody"))
                .font(AzmnCairo.body)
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
