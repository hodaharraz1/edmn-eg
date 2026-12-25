import Foundation
import SwiftUI
import AzmnAdminKit
import AzmnCore

/// The app's root: the gate, then the route stack. The model owns the state; the views only draw it.
struct AdminRootView: View {
    @State private var model: AdminModel

    /// The language in force: Arabic unless the operator picked English on the home screen, and back to Arabic on the next
    /// launch. Observing it here is what turns the whole tree the moment the button flips it.
    @StateObject private var language = AppLanguage.shared

    init(model: AdminModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            switch model.block {
            case .updateRequired:
                AdminBlockedView(block: .updateRequired)
            case .maintenance:
                AdminBlockedView(block: .maintenance) { Task { await model.loadAppConfig() } }
            case .none:
                switch model.phase {
                case .signedOut: LoginView(model: model)
                case .needsMfa: MfaView(model: model)
                case .ready: AdminShellView(model: model)
                }
            }
        }
        // One read per launch, before any screen: the server decides whether this build may run at all, and whether the
        // platform is in maintenance. A failed read blocks nothing and the app carries on.
        .task { await model.loadAppConfig() }
        // The token is only worth registering once an admin is signed in, and it has to go when they sign out.
        .onChange(of: model.phase) { _, phase in
            Task { @MainActor in
                switch phase {
                case .ready: AdminPushRegistration.shared.register()
                case .signedOut: await AdminPushRegistration.shared.unregister()
                case .needsMfa: break
                }
            }
        }
        // The language, not the device, decides both: the Flutter admin app always starts Arabic and switches in place.
        .environment(\.layoutDirection, language.code == AppLanguage.english ? .leftToRight : .rightToLeft)
        .environment(\.locale, Locale(identifier: language.code))
        .background(AzmnColors.background)
        // One sheet above the gate: the terms are public, so the screen opens from the sign-in screen too, and a reviewer
        // with no admin account can read the privacy policy the store listing points at.
        .sheet(isPresented: Binding(get: { model.legalVisible }, set: { shown in if !shown { model.hideLegal() } })) {
            AdminLegalView(model: model)
        }
        // NPAR-STEPUP-01: the same one-sheet-over-the-tree placement as the legal sheet.
        .sheet(isPresented: Binding(get: { model.stepUpRequired }, set: { shown in if !shown { model.dismissStepUp() } })) {
            StepUpSheet(model: model)
        }
    }
}

/**
 NPAR-STEPUP-01: the fresh-code prompt a sensitive write needs, mirroring the Flutter `promptStepUp` and the Android
 `StepUpGate`: the sheet stays open while the code is checked, reports a refusal inside itself, and closes only when the
 server accepts it.
 */
private struct StepUpSheet: View {
    let model: AdminModel
    @State private var code = ""
    @State private var busy = false
    @State private var failed = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AdminText(key: "errorStepUpRequired")
                    .font(AzmnType.body.font)
                    .foregroundStyle(AzmnColors.warning)
                TextField("", text: $code, prompt: AdminText(key: "codeHint").text)
                    .keyboardType(.numberPad)
                    // The app runs in Arabic, so the number pad types ٠١٢٣; the code check and the server want 0123.
                    .onChange(of: code) { _, typed in
                        let latin = AzmnDigits.latin(typed)
                        if latin != typed { code = latin }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .focused($focused)
                    .modifier(AdminFieldChrome(focused: focused))
                // ADMIN-CODES-01: the button stays off for a code that is not six digits, and this says why.
                if !code.isEmpty, !AdminLimits.isMfaCode(code) {
                    AdminText(key: "adminCodeNotSix").font(AzmnType.secondary.font).foregroundStyle(AzmnColors.error)
                }
                if failed {
                    AdminText(key: adminErrorKey(model.failure?.code)).foregroundStyle(AzmnColors.error)
                }
                Button {
                    busy = true
                    Task {
                        let accepted = await model.stepUp(code: code)
                        failed = !accepted
                        busy = false
                    }
                } label: {
                    AdminText(key: "verify").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || !AdminLimits.isMfaCode(code))
                Spacer()
            }
            .padding(AzmnSpacing.screen)
            .background(AzmnColors.background)
        }
    }
}

/**
 The screen a blocked app shows: the update notice the Flutter app also shows, or the maintenance notice with a retry that
 re-reads the config.
 */
private struct AdminBlockedView: View {
    let block: AdminBlock
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            if block == .updateRequired {
                AdminText(key: "updateRequiredTitle").font(AzmnCairo.title3(.bold))
                AdminText(key: "updateRequiredBody").font(AzmnCairo.body)
            } else {
                AdminText(key: "maintenanceTitle").font(AzmnCairo.title3(.bold))
                AdminText(key: "maintenanceBody").font(AzmnCairo.body)
                if let retry {
                    Button { retry() } label: { AdminText(key: "retry") }
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding(AzmnSpacing.screen)
    }
}

private struct AdminShellView: View {
    let model: AdminModel

    var body: some View {
        NavigationStack {
            Group {
                switch model.route {
                case .home: HomeView(model: model)
                case .dashboard: DashboardView(model: model)
                case .monitor(let specId): MonitorListView(model: model, spec: monitorSpec(specId))
                case .detail(let kind, let id): DetailView(model: model, kind: kind, id: id)
                case .safety: SafetyView(model: model)
                case .dealReleaseQueue: DealReleaseQueueView(model: model)
                case .dealReports: DealReportsView(model: model)
                case .safeDealsSettings: SafeDealsSettingsView(model: model)
                case .revokeSessions: RevokeSessionsView(model: model)
                case .sessions: SessionsView(model: model)
                case .classifieds: ClassifiedsView(model: model)
                }
            }
            // Every screen is a route in the model, not a pushed view, so the system draws no Back button: this is it.
            // `chevron.backward` turns with the layout, so it points right in Arabic and left in English.
            .toolbar {
                if model.route != .home {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { model.pop() } label: { Image(systemName: "chevron.backward") }
                            .accessibilityLabel(Text(LocalizedStringKey("classifiedsBack")))
                    }
                }
            }
        }
    }
}

/// A label from the shipped string catalog. Every visible word comes from the ARB resources, never from the code.
struct AdminText: View {
    let key: String
    var body: some View { Text(LocalizedStringKey(key)) }

    /// The same localized lookup as `body`, for the SwiftUI parameters that take a
    /// `Text` value rather than a view, such as `TextField`'s and `SecureField`'s `prompt:`.
    var text: Text { Text(LocalizedStringKey(key)) }
}

/// Flutter's `inputDecorationTheme` drawn on a field (`packages/edmn_design/lib/src/theme.dart`): filled with `surface`,
/// a 1 `border` stroke at radius `EdmnRadii.field` (24), `primary` at 1.5 when focused, and 16 / 14 of padding inside a
/// 52-high field (`EdmnSizes.fieldHeight`). SwiftUI has no themed field, so the chrome is drawn here once for the two
/// auth screens.
private struct AdminFieldChrome: ViewModifier {
    let focused: Bool
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            // Flutter's field text is `EdmnType.body` in `textPrimary` and the cursor is `primary`
            // (`packages/edmn_design/lib/src/theme.dart`, `inputDecorationTheme`): written here so the field never
            // depends on the system scheme.
            .foregroundStyle(AzmnColors.textPrimary)
            .tint(AzmnColors.primary)
            .padding(.horizontal, AzmnSpacing.md)
            .padding(.vertical, 14)
            .frame(minHeight: 52)
            .background(AzmnColors.surface, in: RoundedRectangle(cornerRadius: AzmnRadii.field))
            .overlay(
                RoundedRectangle(cornerRadius: AzmnRadii.field)
                    .stroke(focused ? AzmnColors.primary : AzmnColors.border, lineWidth: focused ? 1.5 : 1)
            )
    }
}

private struct LoginView: View {
    let model: AdminModel
    @State private var identifier = ""
    @State private var password = ""
    @State private var busy = false
    @FocusState private var identifierFocused: Bool
    @State private var passwordFocused = false
    @State private var revealed = false
    /// Set by the first submit. From then on an empty field carries the sentence the Flutter form's validator shows
    /// under it, and the button is never greyed for a reason the screen does not say.
    @State private var attempted = false
    /// SEC-194: the challenge is offered once per sign-in, and only when the server asks for one.
    @State private var captchaAttempt = AdminCaptchaAttempt()
    @State private var captchaPage: URL?
    @State private var captchaShown = false

    private var trimmedIdentifier: String {
        identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            // Flutter: a `ListView` with 16 of padding that starts at the top, 12 between the fields, 12 before the
            // sentence, 16 before the button (`apps/admin_mobile/lib/src/features/auth/sign_in_screen.dart`).
            VStack(alignment: .leading, spacing: 0) {
                TextField("", text: $identifier, prompt: AdminText(key: "identifierLabel").text)
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                    .focused($identifierFocused)
                    .modifier(AdminFieldChrome(focused: identifierFocused))
                if attempted && trimmedIdentifier.isEmpty {
                    requiredMessage.padding(.top, AzmnSpacing.sm)
                }
                // FIX-PASSWORD-01: the UIKit-backed field the customer app uses; SwiftUI's `SecureField` kept 2 of 8 typed
                // keys there. The hint is drawn while the field is empty, and the eye reveals what was typed.
                HStack(spacing: AzmnSpacing.sm) {
                    AzmnSecureInput(
                        text: $password,
                        revealed: revealed,
                        identifier: "admin.password",
                        alignment: .left,
                        onFocusChange: { passwordFocused = $0 }
                    )
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) {
                        AdminText(key: "passwordLabel")
                            .foregroundStyle(Color(uiColor: .placeholderText)) // the same grey as the identifier field's placeholder
                            .opacity(password.isEmpty ? 1 : 0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    Button { revealed.toggle() } label: {
                        AzmnIcons.glyph(
                            revealed ? AzmnIcons.visibilityOffOutlined : AzmnIcons.visibilityOutlined,
                            size: AzmnSizes.icon
                        )
                        .foregroundStyle(AzmnColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AdminText(key: "passwordLabel").text)
                }
                    .environment(\.layoutDirection, .leftToRight)
                    .modifier(AdminFieldChrome(focused: passwordFocused))
                    .padding(.top, AzmnSpacing.sm)
                if attempted && password.isEmpty {
                    requiredMessage.padding(.top, AzmnSpacing.sm)
                }
                if let failure = model.failure {
                    AdminText(key: adminErrorKey(failure.code))
                        .foregroundStyle(AzmnColors.error)
                        .padding(.top, AzmnSpacing.sm)
                }
                Button { submit() } label: {
                    AdminText(key: "signIn").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
                .padding(.top, AzmnSpacing.md)
                // Declared exception (owner, Issue #7): the privacy policy must be reachable before sign-in for store
                // review, and a reviewer has no admin account. Flutter's admin sign-in has no such button.
                Button { model.showLegal() } label: { AdminText(key: "legal") }
                    .padding(.top, AzmnSpacing.sm)
                Spacer()
            }
            .padding(AzmnSpacing.screen)
            // Flutter puts this screen's title in its app bar, so the title sits in a bar here too instead of floating
            // over the form as body text.
            .navigationTitle(Text(LocalizedStringKey("appNameAdmin")))
            .navigationBarTitleDisplayMode(.inline)
            // The challenge the server asked for, and the one retry that carries its token. Closing it leaves the
            // server's refusal on the form instead of opening another challenge.
            .sheet(isPresented: $captchaShown) {
                if let page = captchaPage {
                    CaptchaSheet(pageURL: page) { token in
                        captchaShown = false
                        guard let token else { return }
                        busy = true
                        Task {
                            await model.signIn(identifier: trimmedIdentifier, password: password, captchaToken: token)
                            busy = false
                        }
                    }
                }
            }
        }
    }

    /// What the Flutter form's validator puts under an empty field, in the same place.
    private var requiredMessage: some View {
        AdminText(key: "fieldRequired")
            .font(AzmnType.secondary.font)
            .foregroundStyle(AzmnColors.error)
    }

    /// Flutter's submit: validate, then send. The button stays enabled until the request starts, so an empty field is a
    /// sentence under it rather than a button that does nothing and says nothing.
    private func submit() {
        attempted = true
        guard !trimmedIdentifier.isEmpty, !password.isEmpty else { return }
        busy = true
        Task {
            await model.signIn(identifier: trimmedIdentifier, password: password)
            busy = false
            // SEC-194: the server wants a captcha answer. Show the challenge and retry the same sign-in once with the
            // token; a second refusal, or a closed challenge, leaves the error on the form instead of looping.
            if model.failure?.captchaRequired == true, captchaAttempt.begin(), let page = model.captchaPageURL {
                captchaPage = page
                captchaShown = true
            }
        }
    }
}

private struct MfaView: View {
    let model: AdminModel
    @State private var code = ""
    @State private var busy = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        NavigationStack {
            // Flutter's order (`apps/admin_mobile/lib/src/features/auth/mfa_screen.dart`): the enrolment block first
            // (`mfaEnrollHint` in `secondary`, the secret in a monospace 16 that can be selected, then 16), then
            // `mfaEnterCode`, 8, the code field, the sentence, 8, and the verify button.
            VStack(alignment: .leading, spacing: 0) {
                if let secret = model.totpSecret {
                    AdminText(key: "mfaEnrollHint")
                        .font(AzmnType.secondary.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                    Text(secret)
                        .font(.system(size: 16, design: .monospaced))
                        .foregroundStyle(AzmnColors.textPrimary)
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, AzmnSpacing.xs)
                        .padding(.bottom, AzmnSpacing.md)
                }
                AdminText(key: "mfaEnterCode")
                    .foregroundStyle(AzmnColors.textPrimary)
                TextField("", text: $code, prompt: AdminText(key: "codeHint").text)
                    .keyboardType(.numberPad)
                    // The app runs in Arabic, so the number pad types ٠١٢٣; the code check and the server want 0123.
                    .onChange(of: code) { _, typed in
                        let latin = AzmnDigits.latin(typed)
                        if latin != typed { code = latin }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .focused($codeFocused)
                    .modifier(AdminFieldChrome(focused: codeFocused))
                    .padding(.top, AzmnSpacing.xs)
                // ADMIN-CODES-01: same sentence as the step-up sheet, and only for a code that really is short.
                if !code.isEmpty, !AdminLimits.isMfaCode(code) {
                    AdminText(key: "adminCodeNotSix").font(AzmnType.secondary.font).foregroundStyle(AzmnColors.error)
                }
                if let failure = model.failure {
                    AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error)
                    // ADMIN-REVIEW b.2: a refused code is most often one that rolled over while it was typed.
                    AdminText(key: "mfaCodeChangesHint").font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary)
                }
                Button {
                    busy = true
                    Task {
                        await model.verify(code: code)
                        busy = false
                    }
                } label: {
                    AdminText(key: "verify").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || !AdminLimits.isMfaCode(code))
                .padding(.top, AzmnSpacing.xs)
                // Declared exception (owner, Issue #7): a user stuck at MFA keeps a way out. Flutter's MFA screen has
                // only the code field and the verify button.
                Button {
                    Task { await model.signOut() }
                } label: {
                    AdminText(key: "signOut")
                }
                .padding(.top, AzmnSpacing.sm)
                Spacer()
            }
            .padding(AzmnSpacing.screen)
            // Flutter's MFA screen has an `AppBar` titled `mfaTitle`.
            .navigationTitle(Text(LocalizedStringKey("mfaTitle")))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct HomeView: View {
    let model: AdminModel

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    // Material's titleLarge, the style Flutter's ListTile gives this line: 22pt at weight 400. Literal
                    // numbers on purpose (HOME-2): no design-system token sits at 22, and the Flutter line is the spec.
                    Text(model.profile?.fullName ?? "").font(AzmnCairo.font(size: 22, weight: .regular))
                    if let email = model.profile?.email {
                        Text(email).font(AzmnType.body.font).foregroundStyle(AzmnColors.textSecondary)
                    }
                }
            }
            Section {
                entry("adminDashboard", glyph: 0xEFA1) { model.push(.dashboard) }
                countEntry("permissions", count: (model.profile?.permissions ?? []).count, glyph: 0xE69A)
                ForEach(monitorSpecs.filter { $0.allowedFor(model.profile?.permissions ?? []) }) { spec in
                    entry(spec.titleKey, glyph: monitorGlyph(spec.id)) { model.push(.monitor(spec.id)) }
                }
                // SAFE-DEALS: the two screens behind the same permissions the server routes ask for
                // (`finance.release` or `deals.view` for the queue, `deals.manage` for the reports).
                if (model.profile?.permissions ?? []).contains(where: { $0 == "finance.release" || $0 == "deals.view" }) {
                    entry("adminDealReleaseQueueTitle", glyph: 0xF06A4) { model.push(.dealReleaseQueue) }
                }
                if (model.profile?.permissions ?? []).contains("deals.manage") {
                    entry("adminDealReportsTitle", glyph: 0xF07B) { model.push(.dealReports) }
                }
                if (model.profile?.permissions ?? []).contains("settings.manage") {
                    entry("adminSafeDealsSettings", glyph: 0xE8B8) { model.push(.safeDealsSettings) }
                }
                entry("adminSafetyReports", glyph: 0xF07B) { model.push(.safety) }
                // Flutter's last row, and the only one it draws without a chevron.
                entry("signOutOtherDevices", glyph: 0xE4AF, chevron: false) { model.push(.revokeSessions) }
            }
            // The three admin-only screens have no Flutter twin, so they keep plain rows until the owner decides on them.
            Section {
                entry("devices", glyph: nil) { model.push(.sessions) }
                entry("classifieds", glyph: nil) { model.push(.classifieds) }
                entry("legal", glyph: nil) { model.showLegal() }
            }
        }
        .navigationTitle(Text(LocalizedStringKey("appNameAdmin")))
        // The two buttons Flutter puts in this screen's app bar, in its order: language, then sign out. The glyphs are
        // `Icons.translate` (0xE67B, `translate_baseline`) and `Icons.logout` (0xE3B3, `logout_baseline`) from the
        // Material icon face the app already links, so the two apps draw the same icons in the same places.
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    AppLanguage.shared.toggle()
                } label: {
                    AzmnIcons.glyph(0xE67B, size: 24)
                }
                .accessibilityLabel(Text("language"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        await AdminPushRegistration.shared.unregister()
                        await model.signOut()
                    }
                } label: {
                    AzmnIcons.glyph(0xE3B3, size: 24)
                }
                .accessibilityLabel(Text("signOut"))
            }
        }
    }

    /// One row of the menu: the leading glyph, the title, then the chevron, in the order Flutter's ListTile draws them.
    /// The glyph is nil for a row that has no Flutter twin to copy.
    private func entry(_ key: String, glyph: UInt32?, chevron: Bool = true,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: AzmnSpacing.md) {
                if let glyph {
                    AzmnIcons.glyph(glyph, size: 24).foregroundStyle(AzmnColors.textSecondary)
                }
                AdminText(key: key)
                    .font(AzmnType.cardTitle.font.weight(.regular))
                    .foregroundStyle(AzmnColors.textPrimary)
                Spacer()
                if chevron {
                    AzmnIcons.glyph(0xE15F, size: 24).foregroundStyle(AzmnColors.textSecondary)
                }
            }
        }
    }

    /// The permission row: the same row, with the count Flutter prints where the chevron would be.
    private func countEntry(_ key: String, count: Int, glyph: UInt32) -> some View {
        HStack(spacing: AzmnSpacing.md) {
            AzmnIcons.glyph(glyph, size: 24).foregroundStyle(AzmnColors.textSecondary)
            AdminText(key: key)
                .font(AzmnType.cardTitle.font.weight(.regular))
                .foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            Text(String(count)).font(AzmnType.body.font).foregroundStyle(AzmnColors.textSecondary)
        }
    }
}

/// The glyph a monitoring row leads with, by the name the Material icon face gives it: the same icon Flutter's
/// `monitorSpecs` carries for that queue, read from the face both apps link rather than copied by eye.
private func monitorGlyph(_ id: String) -> UInt32 {
    switch id {
    case "coupons": return 0xF184 // local_offer_outlined
    case "flash-deals": return 0xEEDD // bolt_outlined
    case "sellers": return 0xF3EF // storefront_outlined
    case "identity": return 0xEEB8 // badge_outlined
    case "orders": return 0xF18E // local_shipping_outlined
    case "deals": return 0xF06A4 // handshake_outlined
    case "disputes": return 0xF0C0 // gavel_outlined
    case "closures": return 0xF279 // person_off_outlined
    case "audit": return 0xF7EF // history_rounded
    case "returns": return 0xEE99 // assignment_return_outlined
    case "cod": return 0xF18E // local_shipping_outlined
    case "customers": return 0xF26A // people_alt_outlined
    case "support": return 0xF403 // support_agent_outlined
    case "alerts": return 0xF233 // notification_important_outlined
    default: return 0xEFA1 // dashboard_outlined, the glyph Flutter's dashboard row uses
    }
}

/// Flutter's `ChoiceChip` as the theme draws it (`packages/edmn_design/lib/src/theme.dart`, `chipTheme`): a stadium with a
/// 1 `border` side, `surface` behind it and `primaryDark` on `bodyStrong` (14 / w600), and `primary` behind the selected
/// one with `onPrimary` on it.
private struct AdminChoiceChip: View {
    let key: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AdminText(key: key)
                .font(AzmnCairo.font(size: 14, weight: .semibold))
                .foregroundStyle(selected ? AzmnColors.onPrimary : AzmnColors.primaryDark)
                .padding(.horizontal, AzmnSpacing.sm)
                .padding(.vertical, AzmnSpacing.xs)
                .background(selected ? AzmnColors.primary : AzmnColors.surface, in: Capsule())
                .overlay(Capsule().stroke(AzmnColors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct DashboardView: View {
    let model: AdminModel
    @State private var range = "30d"
    @State private var data: Dashboard?
    @State private var failure: AdminFailure?
    @State private var loading = true

    private static let ranges = [("today", "adminRangeToday"), ("7d", "adminRange7d"), ("30d", "adminRange30d"),
                                 ("90d", "adminRange90d"), ("365d", "adminRange365d")]

    var body: some View {
        ScrollView {
            // Flutter's own rhythm (`dashboard_screen.dart:107-145`): each gap is written where it falls rather than one
            // spacing for the whole column - sm under the range chips, md before the queues title, xs under it, sm before
            // the read-only notice, md before the rankings, sm between them.
            VStack(alignment: .leading, spacing: 0) {
                // Flutter draws the five ranges as `ChoiceChip`s in a horizontal `SingleChildScrollView`
                // (`dashboard_screen.dart:47-61`), so a narrow screen scrolls them instead of shrinking the labels. A
                // segmented control is the system's own shape, not this one.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        ForEach(Self.ranges, id: \.0) { option in
                            AdminChoiceChip(key: option.1, selected: range == option.0) { range = option.0 }
                        }
                    }
                }
                Color.clear.frame(height: AzmnSpacing.sm)
                if loading {
                    AzmnSpinner().frame(maxWidth: .infinity)
                } else if let failure {
                    AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error)
                    Button { Task { await load() } } label: { AdminText(key: "retry") }
                } else if let data {
                    if !data.realMoney {
                        notice("adminTestMoneyNotice")
                        Color.clear.frame(height: AzmnSpacing.sm)
                    }
                    StatGrid(tiles: [
                        StatTileSpec(key: "adminKpiGmv", value: AdminFormat.egp(data.kpis.gmv), glyph: 0xF266,
                                     tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiRevenue", value: AdminFormat.egp(data.kpis.revenue), glyph: 0xF47D,
                                     tint: AzmnColors.success),
                        StatTileSpec(key: "adminKpiOrders", value: "\(data.kpis.ordersPaid ?? 0)/\(data.kpis.ordersTotal ?? 0)",
                                     glyph: 0xF37D, tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiDeals", value: "\(data.kpis.deals ?? 0)", glyph: 0xF06A4,
                                     tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiBuyers", value: "\(data.kpis.activeBuyers ?? 0)", glyph: 0xE488,
                                     tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiSellers", value: "\(data.kpis.activeSellers ?? 0)", glyph: 0xF3EF,
                                     tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiReturnRate", value: rate(data.kpis.returnRate), glyph: 0xEE99,
                                     tint: AzmnColors.primary),
                        StatTileSpec(key: "adminKpiDisputeRate", value: rate(data.kpis.disputeRate), glyph: 0xF0C0,
                                     tint: AzmnColors.primary),
                    ])
                    Color.clear.frame(height: AzmnSpacing.md)
                    AdminText(key: "adminQueues").font(AzmnType.section.font).foregroundStyle(AzmnColors.textPrimary)
                    Color.clear.frame(height: AzmnSpacing.xs)
                    StatGrid(tiles: [
                        queueTile("adminQueueSellers", data.queues.pendingSellers, 0xF117),
                        queueTile("adminQueueProducts", data.queues.pendingProducts, 0xF134),
                        queueTile("adminQueuePayments", data.queues.pendingPayments, 0xE19F, danger: true),
                        queueTile("adminQueueWithdrawals", data.queues.pendingWithdrawals, 0xEE33),
                        queueTile("adminQueueRefunds", data.queues.pendingRefunds, 0xE556),
                        queueTile("adminQueueDisputes", data.queues.openDisputes, 0xF0C0, danger: true),
                        queueTile("adminQueueTickets", data.queues.openTickets, 0xE621),
                        queueTile("adminQueueDeliveries", data.queues.unconfirmedDeliveries, 0xF18E),
                    ])
                    if data.queues.pendingWithdrawals > 0 {
                        Color.clear.frame(height: AzmnSpacing.xs)
                        HStack(spacing: 0) {
                            AdminText(key: "adminQueueWithdrawals").font(AzmnType.body.font)
                            Text(": ").font(AzmnType.body.font)
                            Text(AdminFormat.egp(data.queues.pendingWithdrawalsAmount)).font(AzmnType.body.font)
                        }
                        .foregroundStyle(AzmnColors.textPrimary)
                    }
                    Color.clear.frame(height: AzmnSpacing.sm)
                    infoNotice("adminReadOnlyNotice")
                    Color.clear.frame(height: AzmnSpacing.md)
                    ranks("adminTopCategories", data.topCategories)
                    Color.clear.frame(height: AzmnSpacing.sm)
                    ranks("adminTopSellers", data.topSellers)
                }
            }
            // `dashboard_screen.dart:45` - `ListView(padding: EdgeInsetsDirectional.all(EdmnSpacing.sm))`: this list
            // is inset 12 on every side, top included, where every other admin screen here sits on the 16 gutter.
            .padding(AzmnSpacing.sm)
        }
        .navigationTitle(Text(LocalizedStringKey("adminDashboard")))
        .task(id: range) { await load() }
    }

    private func load() async {
        loading = true
        failure = nil
        do { data = try await model.gateway.dashboard(range: range) } catch let refusal as AdminFailure { failure = refusal } catch { failure = AdminFailure(nil) }
        loading = false
    }

    private func rate(_ value: Double) -> String { String(format: "%.1f%%", value * 100) }

    private func queueTile(_ key: String, _ count: Int, _ glyph: UInt32, danger: Bool = false) -> StatTileSpec {
        StatTileSpec(key: key, value: "\(count)", glyph: glyph,
                     tint: count == 0 ? AzmnColors.textSecondary : (danger ? AzmnColors.error : AzmnColors.warning))
    }

    private func ranks(_ key: String, _ rows: [RankRow]) -> some View {
        card {
            AdminText(key: key).font(AzmnType.section.font)
            if rows.isEmpty { AdminText(key: "adminNoData").font(AzmnType.secondary.font) }
            ForEach(rows, id: \.name) { row in
                HStack {
                    Text(row.name).font(AzmnType.body.font)
                    Spacer()
                    Text(AdminFormat.egp(row.gmv)).font(AzmnType.bodyStrong.font)
                }
            }
        }
    }
}

/// One tile of a stat grid: Flutter's `EdmnStatTile` inputs, with the Material glyph and tone the dashboard gives it.
private struct StatTileSpec {
    let key: String
    let value: String
    let glyph: UInt32
    let tint: Color
}

/**
 Flutter's `EdmnStatTile` (`packages/edmn_design/lib/src/components/cards.dart:461`): the card padded at `sm`, the tone's
 glyph at `AzmnSizes.icon` inside a 40pt circle filled with the tone at 10%, then the label at `secondary`/textSecondary
 and the value at `section`/textPrimary on one line, shrunk when it does not fit the way `FittedBox(scaleDown)` shrinks it.
 */
private struct StatTile: View {
    let spec: StatTileSpec

    var body: some View {
        HStack(alignment: .top, spacing: AzmnSpacing.xs) {
            ZStack {
                Circle().fill(spec.tint.opacity(0.1))
                AzmnIcons.glyph(spec.glyph, size: AzmnSizes.icon).foregroundStyle(spec.tint)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 0) {
                AdminText(key: spec.key)
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .lineLimit(1)
                Text(spec.value)
                    .font(AzmnType.section.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AzmnSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(adminCardFill())
        .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).stroke(AzmnColors.border))
    }
}

/**
 Flutter's dashboard grid: a `LayoutBuilder` over a `Wrap` spaced at `xs`, two columns, four at 600 or wider
 (`apps/admin_mobile/lib/src/features/dashboard/dashboard_screen.dart:78-83`). The four-column grid is only offered when
 600pt is available, which is how `ViewThatFits` reads the same break, and a short last row keeps the tile width instead
 of stretching the tiles across the row.
 */
private struct StatGrid: View {
    let tiles: [StatTileSpec]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            grid(columns: 4).frame(minWidth: 600, idealWidth: 600)
            grid(columns: 2)
        }
    }

    private func grid(columns: Int) -> some View {
        let rows = (tiles.count + columns - 1) / columns
        return VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            ForEach(Array(0 ..< rows), id: \.self) { row in
                HStack(alignment: .top, spacing: AzmnSpacing.xs) {
                    ForEach(Array(0 ..< columns), id: \.self) { column in
                        let index = row * columns + column
                        if index < tiles.count {
                            StatTile(spec: tiles[index]).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }
}

private struct MonitorListView: View {
    let model: AdminModel
    let spec: MonitorSpec?
    @State private var tab: String = ""
    @State private var query = ""
    @State private var rows: [MonitorRow] = []
    @State private var nextPage: Int?
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var loadingMore = false

    var body: some View {
        VStack(spacing: 0) {
            if let spec, spec.tabs.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        ForEach(spec.tabs, id: \.key) { choice in
                            Button {
                                tab = choice.key
                            } label: {
                                Group {
                                    if let literal = choice.literal { Text(literal) }
                                    else { AdminText(key: choice.labelKey ?? "") }
                                }
                                .font(AzmnType.secondary.font)
                            }
                            .buttonStyle(.bordered)
                            .tint(tab == choice.key ? AzmnColors.primary : AzmnColors.border)
                        }
                    }
                }
                // `monitoring_screens.dart:432` - the tab strip's `fromSTEB(sm, xs, sm, 0)`: the 12 goes on the
                // scrolled content so the chips scroll to the edge, the 8 is the strip's own top.
                .contentMargins(.horizontal, AzmnSpacing.sm, for: .scrollContent)
                .padding(.top, AzmnSpacing.xs)
            }
            if let spec, let hint = spec.searchHintKey {
                HStack {
                    TextField("", text: $query, prompt: AdminText(key: hint).text)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await load() } }
                    Button { Task { await load() } } label: { AdminText(key: "adminSearch") }
                }
                // `monitoring_screens.dart:452` - the search row's `fromSTEB(sm, xs, sm, 0)`.
                .padding(.horizontal, AzmnSpacing.sm)
                .padding(.top, AzmnSpacing.xs)
            }
            ScrollView {
                LazyVStack(spacing: AzmnSpacing.xs) {
                    infoNotice("adminDecisionsOnWeb")
                    if loading {
                        AzmnSpinner().frame(maxWidth: .infinity).padding(.top, AzmnSpacing.xxl)
                    } else if let failure, rows.isEmpty {
                        VStack(spacing: AzmnSpacing.sm) {
                            AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error)
                            Button { Task { await load() } } label: { AdminText(key: "retry") }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, AzmnSpacing.xxl)
                    } else if rows.isEmpty {
                        AdminText(key: "adminEmptyList")
                            .foregroundStyle(AzmnColors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, AzmnSpacing.xxl)
                    } else {
                        ForEach(rows) { row in
                            rowView(row)
                        }
                        if nextPage != nil {
                            if loadingMore {
                                AzmnSpinner().padding(AzmnSpacing.sm)
                            } else {
                                Button { Task { await more() } } label: { AdminText(key: "adminLoadMore") }
                            }
                        }
                    }
                }
            }
            .refreshable { await load() }
            // `monitoring_screens.dart:470` - `ListView(padding: EdgeInsetsDirectional.all(EdmnSpacing.sm))`: the
            // margin goes on the scrolled content, so the rows scroll under the header row the way Flutter's do.
            .contentMargins(.all, AzmnSpacing.sm, for: .scrollContent)
        }
        .navigationTitle(spec.map { Text(LocalizedStringKey($0.titleKey)) } ?? Text(""))
        .task(id: spec?.id) {
            tab = spec?.tabs.first?.key ?? ""
            await load()
        }
        .task(id: tab) { await load() }
    }

    /// One row as the Flutter `_RowTile` draws it: a card, the title beside its status chip, the subtitle, then the day,
    /// the badge and the amount on the trailing edge (the Flutter row's own order, so both apps read the same way under
    /// Arabic as under English).
    @ViewBuilder
    private func rowView(_ row: MonitorRow) -> some View {
        let body = VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            HStack {
                Text(row.title).font(AzmnType.bodyStrong.font).lineLimit(2)
                Spacer()
                AdminStatusChip(code: row.status, label: auditActorLabel(row.status))
            }
            if let subtitle = row.subtitle {
                Text(subtitle).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary).lineLimit(2)
            }
            HStack {
                if let at = row.at {
                    Text(AdminFormat.date(at)).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary)
                }
                if let badge = row.badge {
                    AdminText(key: badgeKey(badge)).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.primaryDark)
                }
                Spacer()
                if let amount = row.amount { Text(AdminFormat.egp(amount)).font(AzmnType.bodyStrong.font) }
            }
        }
        card {
            if let spec, spec.hasDetail {
                Button {
                    model.push(.detail(kind: spec.id, id: row.detailId ?? row.id))
                } label: {
                    body.frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            } else {
                body.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func load() async {
        guard let spec else { return }
        loading = true
        failure = nil
        rows = []
        nextPage = nil
        do {
            let page = try await model.gateway.monitor(specId: spec.id, tab: tab, query: query, page: 1)
            rows = page.rows
            nextPage = page.nextPage
        } catch let refusal as AdminFailure {
            failure = refusal
            model.onRefusal(refusal)
        } catch {
            failure = AdminFailure(nil)
        }
        loading = false
    }

    private func more() async {
        guard let spec, let page = nextPage, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let next = try await model.gateway.monitor(specId: spec.id, tab: tab, query: query, page: page)
            rows += next.rows
            nextPage = next.nextPage
        } catch let refusal as AdminFailure {
            failure = refusal
        } catch {
            failure = AdminFailure(nil)
        }
    }
}

private struct DetailView: View {
    let model: AdminModel
    let kind: String
    let id: String
    @State private var detail: AdminDetail?
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var assignSheetOpen = false
    @State private var assignees: [Assignee] = []
    @State private var pickedAssignee: String?
    @State private var noteOpen = false
    @State private var noteBody = ""
    @State private var replyOpen = false
    @State private var replyBody = ""
    @State private var actionDone: String?
    @State private var actionFailure: AdminFailure?
    @State private var confirmRequest: AdminConfirmRequest?
    /// A sheet's own confirmation. The screen under an open sheet cannot present, so sharing one binding would ask
    /// both to show the same dialog at once.
    @State private var sheetConfirm: AdminConfirmRequest?
    @State private var sending = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                // FIX-ADMINDETAIL-KEEP-01: a reload that failed used to replace the record with one error line, so an
                // action that had just succeeded on the server looked like it had wiped the dispute. The record stays
                // and the reason appears above it; the full-screen state is only for a first load that never arrived.
                if detail == nil, loading {
                    AzmnSpinner().frame(maxWidth: .infinity)
                } else if detail == nil, let failure {
                    AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error)
                } else if let detail {
                    if let failure {
                        AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error)
                    }
                    HStack { Spacer(); AdminStatusChip(code: detail.status) }
                    if let notice = detail.noticeKey { adminNotice(notice, tone: .warning) }
                    if kind == "disputes" {
                        card {
                            HStack(spacing: AzmnSpacing.xs) {
                                Button { Task { await openAssign() } } label: { AdminText(key: "adminAssign") }
                                Button { noteBody = ""; noteOpen = true } label: { AdminText(key: "adminAddNote") }
                            }
                        }
                    }
                    if kind == "support" {
                        card {
                            Button { replyBody = ""; replyOpen = true } label: { AdminText(key: "adminReply") }
                        }
                    }
                    if let actionDone { AdminText(key: actionDone).foregroundStyle(AzmnColors.success) }
                    if let actionFailure { AdminText(key: adminErrorKey(actionFailure.code)).foregroundStyle(AzmnColors.error) }
                    ForEach(detail.sections) { section in
                        card {
                            if let title = section.title { Text(title).font(AzmnType.section.font) }
                            else if let key = section.titleKey { AdminText(key: key).font(AzmnType.section.font) }
                            ForEach(section.fields) { field in fieldView(field) }
                            ForEach(section.notes) { note in
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(note.header).font(AzmnType.secondary.font)
                                    Text(note.body).font(AzmnType.body.font)
                                }
                                .padding(AzmnSpacing.xs)
                                .background(note.`internal` ? AzmnColors.warningLight : AzmnColors.subtle,
                                            in: RoundedRectangle(cornerRadius: AzmnRadii.small))
                            }
                            if !section.timeline.isEmpty {
                                ForEach(section.timeline) { entry in
                                    HStack(alignment: .top, spacing: AzmnSpacing.xs) {
                                        Circle().fill(AzmnColors.primary).frame(width: 8, height: 8).padding(.top, 6)
                                        VStack(alignment: .leading) {
                                            AdminText(key: adminStatus(entry.status).label?.key ?? entry.status)
                                                .font(AzmnType.bodyStrong.font)
                                            Text([AdminFormat.time(entry.at), entry.detail ?? ""].filter { !$0.isEmpty }
                                                .joined(separator: " ")).font(AzmnType.secondary.font)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // `detail_screens.dart:82,85` - both `ListView`s use `EdgeInsetsDirectional.all(EdmnSpacing.sm)`.
            .padding(AzmnSpacing.sm)
        }
        // ADMIN-POLISH-01: the screen used to open with no title at all, so a reviewer could not tell a dispute from a
        // return. The Android console titles the same kinds from the same strings.
        .navigationTitle(adminDetailTitle(kind))
        .adminConfirm($confirmRequest)
        .task(id: id) { await load() }
        .sheet(isPresented: $assignSheetOpen) { assignSheet }
        .sheet(isPresented: $noteOpen) { noteSheet }
        .sheet(isPresented: $replyOpen) { replySheet }
    }

    private func load() async {
        loading = true
        failure = nil
        do { detail = try await model.gateway.detail(kind: kind, id: id) } catch let refusal as AdminFailure { failure = refusal } catch { failure = AdminFailure(nil) }
        loading = false
    }

    private func fieldView(_ field: DetailField) -> some View {
        HStack(alignment: .top) {
            if let label = field.label { Text(label).font(AzmnType.secondary.font).frame(width: 120, alignment: .leading) }
            else if let key = field.labelKey { AdminText(key: key).font(AzmnType.secondary.font).frame(width: 120, alignment: .leading) }
            Group {
                if let money = field.money { Text(AdminFormat.egp(money)) }
                else if let ok = field.ok { AdminText(key: ok ? "adminYes" : "adminNo") }
                else if let text = field.text { Text(text) }
                else if let key = field.valueKey { AdminText(key: key) }
            }
            .font(AzmnType.body.font)
            .environment(\.layoutDirection, field.ltr ? .leftToRight : .rightToLeft)
            Spacer()
        }
    }

    /// The id the write goes to: the detail's own action id when it has one, else the id it was opened with.
    private var entityId: String { detail?.actionId ?? id }

    private var assignSheet: some View {
        NavigationStack {
            Form {
                ForEach(assignees) { assignee in
                    Button {
                        pickedAssignee = assignee.id
                    } label: {
                        HStack {
                            Text(assignee.name ?? "-").font(AzmnType.body.font)
                            Spacer()
                            if pickedAssignee == assignee.id { Image(systemName: "checkmark") }
                        }
                    }
                }
                Section {
                    Button {
                        guard let picked = pickedAssignee else { return }
                        let name = assignees.first { $0.id == picked }?.name ?? picked
                        sheetConfirm = AdminConfirmRequest(confirmation: AdminConfirmations.assign(name)) {
                            assignSheetOpen = false
                            Task { await assign(picked) }
                        }
                    } label: { AdminText(key: "adminAssign") }
                    .disabled(pickedAssignee == nil || sending)
                    Button { assignSheetOpen = false } label: { AdminText(key: "cancel") }
                }
            }
            .navigationTitle(Text(LocalizedStringKey("adminAssign")))
            .adminConfirm($sheetConfirm)
        }
    }

    private var noteSheet: some View {
        NavigationStack {
            Form {
                TextField("", text: $noteBody, prompt: AdminText(key: "adminNoteHint").text, axis: .vertical)
                    .onChange(of: noteBody) { _, value in
                        if value.count > AdminLimits.longTextMax { noteBody = String(value.prefix(AdminLimits.longTextMax)) }
                    }
                Section {
                    Button {
                        let body = noteBody
                        sheetConfirm = AdminConfirmRequest(confirmation: AdminConfirmations.note) {
                            noteOpen = false
                            Task { await addNote(body) }
                        }
                    } label: { AdminText(key: "adminSave") }
                    .disabled(!AdminLimits.longEnough(noteBody, AdminLimits.messageMin) || sending)
                    Button { noteOpen = false } label: { AdminText(key: "cancel") }
                }
            }
            .navigationTitle(Text(LocalizedStringKey("adminAddNote")))
            .adminConfirm($sheetConfirm)
        }
    }

    private var replySheet: some View {
        NavigationStack {
            Form {
                AdminText(key: "replyReopensTicket").font(AzmnType.secondary.font)
                TextField("", text: $replyBody, prompt: AdminText(key: "adminReplyHint").text, axis: .vertical)
                    .onChange(of: replyBody) { _, value in
                        if value.count > AdminLimits.longTextMax { replyBody = String(value.prefix(AdminLimits.longTextMax)) }
                    }
                Section {
                    Button {
                        let body = replyBody
                        sheetConfirm = AdminConfirmRequest(confirmation: AdminConfirmations.reply) {
                            replyOpen = false
                            Task { await reply(body) }
                        }
                    } label: { AdminText(key: "adminReplySend") }
                    .disabled(!AdminLimits.longEnough(replyBody, AdminLimits.messageMin) || sending)
                    Button { replyOpen = false } label: { AdminText(key: "cancel") }
                }
            }
            .navigationTitle(Text(LocalizedStringKey("adminReply")))
            .adminConfirm($sheetConfirm)
        }
    }

    private func openAssign() async {
        pickedAssignee = nil
        do {
            assignees = try await model.gateway.assignees()
            assignSheetOpen = true
        } catch let refusal as AdminFailure {
            actionFailure = refusal
            model.onRefusal(refusal)
        } catch {
            actionFailure = AdminFailure(nil)
        }
    }

    private func assign(_ assigneeId: String) async {
        await perform("adminAssigned") {
            try await model.write("dispute.assign:\(entityId):\(assigneeId)") { key in
                try await model.gateway.assignDispute(disputeId: entityId, assigneeId: assigneeId, idempotencyKey: key)
            }
        }
    }

    private func addNote(_ body: String) async {
        await perform("adminNoteAdded") {
            try await model.write("dispute.note:\(entityId):\(body)") { key in
                try await model.gateway.addDisputeNote(disputeId: entityId, body: body, idempotencyKey: key)
            }
        }
    }

    private func reply(_ body: String) async {
        await perform("adminReplySent") {
            try await model.write("support.reply:\(entityId):\(body)") { key in
                try await model.gateway.replySupportTicket(ticketId: entityId, body: body, idempotencyKey: key)
            }
        }
    }

    private func perform(_ doneKey: String, _ action: @escaping () async throws -> Void) async {
        sending = true
        defer { sending = false }
        do {
            try await action()
            actionDone = doneKey
            await load()
        } catch let refusal as AdminFailure {
            actionFailure = refusal
            model.onRefusal(refusal)
        } catch {
            actionFailure = AdminFailure(nil)
        }
    }

}

private struct SafetyView: View {
    let model: AdminModel
    @State private var status: String?
    @State private var page: SafetyPage?
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var done: String?
    @State private var deciding: SafetyReportRow?
    @State private var decision = "REMOVED"
    @State private var decideNote = ""
    @State private var confirmRequest: AdminConfirmRequest?
    /// A sheet's own confirmation. The screen under an open sheet cannot present, so sharing one binding would ask
    /// both to show the same dialog at once.
    @State private var sheetConfirm: AdminConfirmRequest?
    @State private var sending = false

    private static let filters: [(String?, String)] = [(nil, "adminActorAll"), ("NEW", "adminSafetyStatusNew"),
                                                       ("UNDER_REVIEW", "adminSafetyStatusReview"),
                                                       ("REMOVED", "adminSafetyStatusRemoved"),
                                                       ("REJECTED", "adminSafetyStatusRejected")]

    var body: some View {
        VStack(spacing: AzmnSpacing.xs) {
            Picker("", selection: $status) {
                ForEach(0..<Self.filters.count, id: \.self) { index in
                    AdminText(key: Self.filters[index].1).tag(Self.filters[index].0)
                }
            }
            .pickerStyle(.segmented)
            // `safety_reports_screen.dart:85` - the chip strip is `symmetric(horizontal: 12, vertical: 8)`: the 12 on
            // the strip, the 8 above it here and the 8 below it from the stack's own spacing.
            .padding(.horizontal, AzmnSpacing.sm)
            .padding(.top, AzmnSpacing.xs)
            if let done { AdminText(key: done).padding(.horizontal, AzmnSpacing.sm).foregroundStyle(AzmnColors.success) }
            if loading { AzmnSpinner().frame(maxHeight: .infinity) }
            else if let failure {
                AdminText(key: adminErrorKey(failure.code)).padding(.horizontal, AzmnSpacing.sm).foregroundStyle(AzmnColors.error)
            }
            else if let page {
                if page.rows.isEmpty {
                    AdminText(key: "adminSafetyEmpty").padding(.horizontal, AzmnSpacing.sm)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                List {
                    ForEach(page.rows) { row in
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(row.targetLabel).font(AzmnType.cardTitle.font)
                                Spacer()
                                AdminStatusChip(code: row.status)
                            }
                            if let label = safetyReasonLabel(row.reason) { AdminText(key: label.key).font(AzmnType.secondary.font) }
                            else { Text(row.reason).font(AzmnType.secondary.font) }
                            if let note = row.note { Text(note).font(AzmnType.body.font) }
                            if row.status == "NEW" {
                                Button {
                                    confirmRequest = AdminConfirmRequest(confirmation: AdminConfirmations.safetyStart) {
                                        Task { await startReview(row.id) }
                                    }
                                } label: { AdminText(key: "adminSafetyStartReview") }
                                    .buttonStyle(.borderless)
                                    .disabled(sending)
                            }
                            if row.status == "UNDER_REVIEW" {
                                // Borderless: in a List row, default-style buttons all fire on one tap of the row.
                                HStack(spacing: AzmnSpacing.xs) {
                                    Button { openDecision(row, "REMOVED") } label: { AdminText(key: "adminSafetyRemove") }
                                    Button { openDecision(row, "REJECTED") } label: { AdminText(key: "adminSafetyReject") }
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                // `safety_reports_screen.dart:103` - the list carries no padding; its cards carry
                // `margin: EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 6)` (`:117`). Those margins go on
                // the scrolled content, so the rows scroll under the strip instead of clipping inside the frame.
                .contentMargins(.horizontal, AzmnSpacing.sm, for: .scrollContent)
                .contentMargins(.top, 6, for: .scrollContent)
            }
        }
        .navigationTitle(Text(LocalizedStringKey("adminSafetyReports")))
        .task(id: status) { await load() }
        .adminConfirm($confirmRequest)
        .sheet(item: $deciding) { row in
            NavigationStack {
                Form {
                    TextField("", text: $decideNote, prompt: AdminText(key: "adminSafetyNoteHint").text, axis: .vertical)
                        .onChange(of: decideNote) { _, value in
                            if value.count > AdminLimits.safetyNoteMax { decideNote = String(value.prefix(AdminLimits.safetyNoteMax)) }
                        }
                    Section {
                        Button {
                            let note = decideNote
                            let confirmation = decision == "REMOVED"
                                ? AdminConfirmations.safetyRemove
                                : AdminConfirmations.safetyReject
                            sheetConfirm = AdminConfirmRequest(confirmation: confirmation) {
                                deciding = nil
                                Task { await decide(row, decision, note) }
                            }
                        } label: {
                            AdminText(key: decision == "REMOVED" ? "adminSafetyRemove" : "adminSafetyReject")
                        }
                        .disabled(!AdminLimits.longEnough(decideNote, AdminLimits.safetyNoteMin) || sending)
                        Button { deciding = nil } label: { AdminText(key: "cancel") }
                    }
                }
                .navigationTitle(Text(LocalizedStringKey("adminSafetyNoteHint")))
                .adminConfirm($sheetConfirm)
            }
        }
    }

    private func openDecision(_ row: SafetyReportRow, _ choice: String) {
        decision = choice
        decideNote = ""
        deciding = row
    }

    private func decide(_ row: SafetyReportRow, _ choice: String, _ note: String) async {
        await run("adminSafetyDecided") {
            try await model.write("safety.decide:\(row.id):\(choice):\(note)") { key in
                try await model.gateway.decideSafetyReport(reportId: row.id, decision: choice, note: note, idempotencyKey: key)
            }
        }
    }

    private func startReview(_ id: String) async {
        await run("adminSafetyReviewStarted") {
            try await model.write("safety.start:\(id)") { key in
                try await model.gateway.startSafetyReview(reportId: id, idempotencyKey: key)
            }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do { page = try await model.gateway.safetyReports(status: status) } catch let refusal as AdminFailure { failure = refusal } catch { failure = AdminFailure(nil) }
        loading = false
    }

    private func run(_ doneKey: String, _ action: @escaping () async throws -> Void) async {
        sending = true
        defer { sending = false }
        do {
            try await action()
            done = doneKey
            await load()
        } catch let refusal as AdminFailure {
            failure = refusal
            model.onRefusal(refusal)
        } catch {
            failure = AdminFailure(nil)
        }
    }
}

private struct RevokeSessionsView: View {
    let model: AdminModel
    @State private var userId = ""
    @State private var reason = ""
    @State private var revoked: Int?
    @State private var failure: AdminFailure?
    @State private var confirmRequest: AdminConfirmRequest?
    @State private var sending = false

    var body: some View {
        Form {
            TextField("", text: $userId, prompt: AdminText(key: "adminFieldCustomer").text)
                .environment(\.layoutDirection, .leftToRight)
            // ADMIN-CODES-01: the spec declares this path parameter as a UUID. A typo is a sentence here rather than a
            // server refusal that says nothing about which field is wrong.
            if !userId.isEmpty, !AdminLimits.isUserId(userId) {
                AdminText(key: "adminUserNotUuid").font(AzmnType.secondary.font).foregroundStyle(AzmnColors.error)
            }
            TextField("", text: $reason, prompt: AdminText(key: "adminFieldReason").text, axis: .vertical)
                .onChange(of: reason) { _, value in
                    if value.count > AdminLimits.revokeReasonMax { reason = String(value.prefix(AdminLimits.revokeReasonMax)) }
                }
            Button {
                let trimmedUserId = userId.trimmingCharacters(in: .whitespacesAndNewlines)
                confirmRequest = AdminConfirmRequest(confirmation: AdminConfirmations.revokeUser) {
                    Task {
                        sending = true
                        defer { sending = false }
                        do {
                            revoked = try await model.write("sessions.revoke-user:\(trimmedUserId):\(reason)") { key in
                                try await model.gateway.revokeUserSessions(userId: trimmedUserId, reason: reason, idempotencyKey: key)
                            }
                        } catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) }
                        catch { failure = AdminFailure(nil) }
                    }
                }
            } label: { AdminText(key: "signOutOtherDevices") }
            .disabled(!AdminLimits.isUserId(userId) || !AdminLimits.longEnough(reason, AdminLimits.revokeReasonMin) || sending)
            if let revoked {
                // ADMIN-POLISH-01: one sentence. The plural already carries the count, and the Text beside it printed the
                // same number again; String(format:) keeps the digits Western like every other number in the console.
                Text(String(format: NSLocalizedString("signedOutOthers", comment: ""), revoked))
            }
            if let failure { AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error) }
        }
        // ADMIN-REVIEW 2.10: the screen is named for what it does to a customer, not after its button.
        .navigationTitle(Text(LocalizedStringKey("revokeUserSessionsTitle")))
        .adminConfirm($confirmRequest)
    }
}

private struct SessionsView: View {
    let model: AdminModel
    @State private var rows: [AdminDeviceSession] = []
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var confirmRequest: AdminConfirmRequest?
    @State private var sending = false

    var body: some View {
        List {
            // ADMIN-REVIEW 2.7: the button only shows while another device still holds a session.
            if !loading, rows.contains(where: { !$0.current }) {
                Button {
                    confirmRequest = AdminConfirmRequest(confirmation: AdminConfirmations.revokeOthers) {
                        Task { await revokeOthers() }
                    }
                } label: { AdminText(key: "signOutOtherDevices") }
                    .disabled(sending)
            }
            if loading { AzmnSpinner() }
            else if let failure { AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error) }
            else {
                ForEach(rows) { session in
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(session.device.flatMap { $0.isEmpty ? nil : $0 } ?? adminUnknownDevice)
                                .font(AzmnType.cardTitle.font)
                            Spacer()
                            if session.current { AdminText(key: "thisDevice").font(AzmnType.caption.font).foregroundStyle(AzmnColors.success) }
                        }
                        if let seen = session.lastSeenAt ?? session.createdAt {
                            Text(AdminFormat.time(seen)).font(AzmnType.secondary.font)
                        }
                        if !session.current {
                            Button {
                                confirmRequest = AdminConfirmRequest(confirmation: AdminConfirmations.revokeSession) {
                                    Task { await revoke(session.id) }
                                }
                            } label: { AdminText(key: "signOutDevice") }
                                .buttonStyle(.borderless)
                                .disabled(sending)
                        }
                    }
                }
            }
        }
        .navigationTitle(Text(LocalizedStringKey("devices")))
        .adminConfirm($confirmRequest)
        .task { await load() }
    }

    private func load() async {
        loading = true
        do { rows = try await model.gateway.mySessions() } catch let refusal as AdminFailure { failure = refusal } catch { failure = AdminFailure(nil) }
        loading = false
    }

    private func revokeOthers() async {
        sending = true
        defer { sending = false }
        do {
            _ = try await model.write("sessions.revoke-others") { key in
                try await model.gateway.revokeMyOtherSessions(idempotencyKey: key)
            }
            await load()
        } catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) } catch { failure = AdminFailure(nil) }
    }

    private func revoke(_ id: String) async {
        sending = true
        defer { sending = false }
        do {
            try await model.write("sessions.revoke:\(id)") { key in
                try await model.gateway.revokeMySession(sessionId: id, idempotencyKey: key)
            }
            await load()
        } catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) } catch { failure = AdminFailure(nil) }
    }
}

private struct ClassifiedsView: View {
    let model: AdminModel
    @State private var status: String? = "PENDING"
    @State private var page: ClassifiedPage?
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var done: String?
    @State private var rejecting: ClassifiedRow?
    @State private var rejectReason = ""
    @State private var confirmRequest: AdminConfirmRequest?
    /// A sheet's own confirmation. The screen under an open sheet cannot present, so sharing one binding would ask
    /// both to show the same dialog at once.
    @State private var sheetConfirm: AdminConfirmRequest?
    @State private var sending = false

    private static let filters: [(String?, String)] = [(nil, "adminActorAll"), ("PENDING", "classifiedsStatusPENDING"),
                                                       ("ACTIVE", "classifiedsStatusACTIVE"), ("REJECTED", "classifiedsStatusREJECTED")]

    var body: some View {
        VStack(spacing: AzmnSpacing.xs) {
            Picker("", selection: $status) {
                ForEach(0..<Self.filters.count, id: \.self) { index in
                    AdminText(key: Self.filters[index].1).tag(Self.filters[index].0)
                }
            }
            .pickerStyle(.segmented)
            if let done { AdminText(key: done).foregroundStyle(AzmnColors.success) }
            if loading { AzmnSpinner().frame(maxHeight: .infinity) }
            else if let failure { AdminText(key: adminErrorKey(failure.code)).foregroundStyle(AzmnColors.error) }
            else if let page {
                if page.rows.isEmpty { AdminText(key: "classifiedsEmptyTitle").foregroundStyle(AzmnColors.textSecondary) }
                List {
                    ForEach(page.rows) { row in
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(row.title).font(AzmnType.cardTitle.font)
                                Spacer()
                                AdminStatusChip(code: row.status)
                            }
                            // ADMIN-POLISH-01: a part the server left empty leaves no separator behind.
                            Text([row.categoryLabel, row.governorateName, row.area]
                                .filter { !$0.isEmpty }
                                .joined(separator: " \(adminSeparator) ")).font(AzmnType.secondary.font)
                            Text(row.advertiserName).font(AzmnType.secondary.font)
                            Text(AdminFormat.egp(row.pricePiastres)).font(AzmnType.bodyStrong.font)
                            if let reason = row.rejectionReason { Text(reason).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.error) }
                            if row.status == "PENDING" {
                                // Borderless: in a List row, default-style buttons all fire on one tap of the row, which
                                // published the listing and opened the decline sheet together.
                                HStack {
                                    Button {
                                        confirmRequest = AdminConfirmRequest(confirmation: AdminConfirmations.classifiedPublish) {
                                            Task { await decide(row.id, "PUBLISH", nil) }
                                        }
                                    } label: { AdminText(key: "classifiedsApprove") }
                                        .disabled(sending)
                                    Button { rejecting = row; rejectReason = "" } label: { AdminText(key: "classifiedsDecline") }
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .navigationTitle(Text(LocalizedStringKey("classifieds")))
        .task(id: status) { await load() }
        .adminConfirm($confirmRequest)
        .sheet(item: $rejecting) { row in
            NavigationStack {
                Form {
                    TextField("", text: $rejectReason, prompt: AdminText(key: "rejectReasonHint").text, axis: .vertical)
                        .onChange(of: rejectReason) { _, value in
                            if value.count > AdminLimits.classifiedReasonMax { rejectReason = String(value.prefix(AdminLimits.classifiedReasonMax)) }
                        }
                    Section {
                        Button {
                            let reason = rejectReason
                            sheetConfirm = AdminConfirmRequest(confirmation: AdminConfirmations.classifiedReject) {
                                rejecting = nil
                                Task { await decide(row.id, "REJECT", reason) }
                            }
                        } label: {
                            AdminText(key: "classifiedsDecline")
                        }
                        .disabled(!AdminLimits.longEnough(rejectReason, AdminLimits.classifiedReasonMin) || sending)
                        Button { rejecting = nil } label: { AdminText(key: "cancel") }
                    }
                }
                .navigationTitle(Text(LocalizedStringKey("adminFieldReason")))
                .adminConfirm($sheetConfirm)
            }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do { page = try await model.gateway.classifiedQueue(status: status) } catch let refusal as AdminFailure { failure = refusal } catch { failure = AdminFailure(nil) }
        loading = false
    }

    private func decide(_ id: String, _ decision: String, _ reason: String?) async {
        sending = true
        defer { sending = false }
        do {
            try await model.write("classifieds.decide:\(id):\(decision):\(reason ?? "")") { key in
                try await model.gateway.decideClassified(listingId: id, decision: decision, reason: reason, idempotencyKey: key)
            }
            done = "classifiedsDecisionDone"
            await load()
        } catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) } catch { failure = AdminFailure(nil) }
    }
}

// MARK: - Small shared pieces

private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: AzmnSpacing.xs, content: content)
        .padding(AzmnSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(adminCardFill())
        .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).stroke(AzmnColors.border))
}

/**
 Flutter's `EdmnCard` lifts the card with `Material(elevation: 1.5, shadowColor: textPrimary at 12%)`, which the engine
 paints as a Material elevation shadow on the card's own shape. SwiftUI has no elevation, so the fill carries the same
 colour with the elevation as the blur radius and a 1pt downward offset, the direction Flutter's light puts it. The shadow
 sits on the filled shape, never on the view that holds it, so the text inside a card casts nothing.
 */
private func adminCardFill() -> some View {
    RoundedRectangle(cornerRadius: AzmnRadii.card)
        .fill(AzmnColors.surface)
        .shadow(color: AzmnColors.textPrimary.opacity(0.12), radius: 1.5, x: 0, y: 1)
}

/// One notice, drawn the way Flutter's `EdmnNotice` draws it: a tone-tinted panel with the tone's Material glyph in
/// front of the sentence. The glyphs are the four `EdmnNotice` picks (`packages/edmn_design/lib/src/components/status.dart`),
/// read from the Material icon face both apps already link as `AzmnIcons`, so it is the same picture, not a resemblance.
/// This closes the difference NATIVE-ADMIN-PARITY-LIST-1 left open. The detail screens keep their warning tone
/// (`adminNotice(notice, tone: .warning)`); what changes there is only that the icon is drawn too.
private func adminNotice(_ key: String, tone: AdminTone) -> some View {
    let colors: (background: Color, foreground: Color)
    let glyph: UInt32
    switch tone {
    case .success:
        colors = (AzmnColors.successLight, AzmnColors.success)
        glyph = 0xF634 // check_circle_outline_rounded
    case .warning:
        colors = (AzmnColors.warningLight, AzmnColors.warning)
        glyph = 0xF800 // hourglass_top_rounded
    case .danger:
        colors = (AzmnColors.errorLight, AzmnColors.error)
        glyph = 0xF712 // error_outline_rounded
    default:
        colors = (AzmnColors.primaryLight, AzmnColors.primaryDark)
        glyph = 0xF815 // info_outline_rounded
    }
    return HStack(alignment: .top, spacing: AzmnSpacing.xs) {
        AzmnIcons.glyph(glyph, size: AzmnSizes.icon).foregroundStyle(colors.foreground)
        AdminText(key: key)
            .font(AzmnType.secondary.font)
            .foregroundStyle(colors.foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(AzmnSpacing.sm)
    .background(colors.background, in: RoundedRectangle(cornerRadius: AzmnRadii.small))
}

private func infoNotice(_ key: String) -> some View { adminNotice(key, tone: .info) }

private func notice(_ key: String) -> some View { adminNotice(key, tone: .warning) }

/**
 The terms and the privacy policy, read from the public content endpoint when the sheet opens.

 One screen for both documents, each drawn with the title the server gives it, so the wording and its headings are the
 server's and a change never needs a release. The endpoint is public, which is why this opens from the sign-in screen as
 well as from Home. Nothing is bundled and nothing is translated: a copy in the app could show wording legal has replaced.
 */
private struct AdminLegalView: View {
    let model: AdminModel

    @State private var documents: [AdminLegalDocument] = []
    @State private var failure: String?
    @State private var loading = true

    /// The two documents the content endpoint serves, in the order the customer app lists them.
    private static let slugs = ["terms", "privacy"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    if let failure {
                        AdminText(key: adminErrorKey(failure)).foregroundStyle(AzmnColors.error)
                        Button { Task { await load() } } label: { AdminText(key: "retry") }
                    } else if loading {
                        AzmnSpinner()
                    } else {
                        ForEach(documents, id: \.slug) { document in
                            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                                if !document.title.isEmpty {
                                    Text(document.title).font(AzmnType.cardTitle.font)
                                }
                                Text(document.body).font(AzmnType.body.font)
                                    .foregroundStyle(AzmnColors.textPrimary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(AzmnSpacing.screen)
            }
            .background(AzmnColors.background)
            .navigationTitle(Text(LocalizedStringKey("legal")))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { model.hideLegal() } label: { Image(systemName: "xmark") }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        failure = nil
        loading = true
        do {
            var loaded: [AdminLegalDocument] = []
            for slug in Self.slugs {
                loaded.append(try await model.gateway.legalDocument(slug: slug))
            }
            documents = loaded
        } catch let refusal as AdminFailure {
            failure = refusal.code
        } catch {
            failure = "network"
        }
        loading = false
    }
}

private struct AdminStatusChip: View {
    let code: String
    /// A label resolved elsewhere wins over the code lookup: an audit row's chip is who did it, not a status.
    var label: AdminLabel? = nil

    var body: some View {
        let status = adminStatus(code)
        let colors = toneColors(status.tone)
        Group {
            if let label = label ?? status.label { AdminText(key: label.key) } else { Text(code) }
        }
        .font(AzmnType.secondary.font)
        .padding(.horizontal, AzmnSpacing.sm)
        .padding(.vertical, AzmnSpacing.xxs)
        .background(colors.background, in: Capsule())
        .foregroundStyle(colors.foreground)
    }
}

private func toneColors(_ tone: AdminTone) -> (background: Color, foreground: Color) {
    switch tone {
    case .neutral: return (AzmnColors.subtle, AzmnColors.textSecondary)
    case .info: return (AzmnColors.infoLight, AzmnColors.primary)
    case .success: return (AzmnColors.successLight, AzmnColors.success)
    case .warning: return (AzmnColors.warningLight, AzmnColors.warning)
    case .danger: return (AzmnColors.errorLight, AzmnColors.error)
    }
}

private func badgeKey(_ badge: String) -> String {
    switch badge {
    case "docs-ok": return "adminDocsComplete"
    case "docs-missing": return "adminDocsMissing"
    case "seller-unconfirmed": return "adminSellerUnconfirmed"
    case "mine": return "adminAssignedToMe"
    default: return badge
    }
}

/// Server problem code -> the sentence the app already ships, exactly like the Flutter `apiErrorMessage`.
func adminErrorKey(_ code: String?) -> String {
    switch code {
    case "unauthenticated": return "errorUnauthenticated"
    case "forbidden": return "errorForbidden"
    case "not_found": return "errorNotFound"
    case "validation", "validation_failed": return "errorValidation"
    case "rate_limited": return "errorRateLimited"
    case "mfa_required": return "errorMfaRequired"
    case "step_up_required": return "errorStepUpRequired"
    case "conflict": return "errorConflict"
    case "invalid_state": return "errorInvalidState"
    case "idempotency_in_progress", "idempotency_key_required", "idempotency_key_reused": return "errorIdempotency"
    case "insufficient_stock": return "errorInsufficientStock"
    case "insufficient_balance": return "errorInsufficientBalance"
    case "feature_disabled": return "errorFeatureDisabled"
    case "identity_required": return "errorIdentityRequired"
    case "seller_required": return "errorSellerRequired"
    case "internal_error", "server_error": return "errorInternal"
    // The declared gap of NATIVE-09-ios: the screens say the feature is not available yet instead of showing a network
    // error that would suggest a retry could work.
    case "not_implemented": return "notAvailableYetBody"
    default: return "errorNetwork"
    }
}


// MARK: - ADMIN-POLISH-01 pieces

/// The row separator the console prints between two codes: the same middle dot the gateway uses.
private let adminSeparator = String(UnicodeScalar(0xB7)!)

/// The name of a session whose device the server did not send.
private var adminUnknownDevice: String { NSLocalizedString("adminUnknownDevice", comment: "") }

/// The title of a detail screen, from the same strings the Android console uses for the same kinds. A kind this build
/// does not know shows the kind itself rather than another screen's title.
private func adminDetailTitle(_ kind: String) -> Text {
    switch kind {
    case "sellers": return Text(LocalizedStringKey("adminSellerApplications"))
    case "identity": return Text(LocalizedStringKey("adminIdentityReviews"))
    case "orders": return Text(LocalizedStringKey("adminOrders"))
    case "deals": return Text(LocalizedStringKey("adminDeals"))
    case "disputes": return Text(LocalizedStringKey("adminDisputes"))
    case "returns": return Text(LocalizedStringKey("adminReturns"))
    case "customers": return Text(LocalizedStringKey("adminCustomers"))
    case "support": return Text(LocalizedStringKey("adminSupportInbox"))
    case "coupons": return Text(LocalizedStringKey("adminUsageReport"))
    default: return Text(verbatim: kind)
    }
}
