import AzmnCore
import SwiftUI

/// Registration, password recovery and verification. Same fields and rules as the Flutter screens and the Android ones.
/// Each screen holds a problem code, never a sentence; the sentence is a generated key (rule 7).

private func blank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

struct RegisterView: View {
    @ObservedObject var model: AppModel
    let onBack: () -> Void
    @State private var fullName = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var marketing = false
    @State private var showRequired = false
    @State private var failure: String?

    private var passwordShort: Bool { password.count < 8 }
    private var mismatch: Bool { confirm != password }
    private var canSubmit: Bool {
        !blank(fullName) && !blank(email) && !blank(phone) && !passwordShort && !mismatch
    }

    private var passwordSupport: LocalizedStringKey {
        if showRequired && password.isEmpty { return "fieldRequired" }
        if !password.isEmpty && passwordShort { return "passwordTooShort" }
        return "passwordRules"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text("registerTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                AzmnField(key: "fullNameHint", text: $fullName, isError: showRequired && blank(fullName),
                          supporting: showRequired && blank(fullName) ? "fieldRequired" : nil, identifier: "register.name")
                // Flutter's register screen puts the phone before the email (`sign_in_screen.dart:276-296`) and its
                // hint is `phoneOnlyHint` (`:279`), not the sign-in screen's `phoneHint`.
                AzmnField(key: "phoneOnlyHint", text: $phone, isError: showRequired && blank(phone),
                          supporting: showRequired && blank(phone) ? "fieldRequired" : nil, keyboard: .phonePad,
                          identifier: "register.phone")
                AzmnField(key: "emailHint", text: $email, isError: showRequired && blank(email),
                          supporting: showRequired && blank(email) ? "fieldRequired" : nil, keyboard: .emailAddress,
                          identifier: "register.email")
                AzmnField(key: "passwordLabel", text: $password, secure: true, isError: showRequired && passwordShort,
                          supporting: passwordSupport, identifier: "register.password")
                AzmnField(key: "confirmPasswordHint", text: $confirm, secure: true, isError: !confirm.isEmpty && mismatch,
                          supporting: !confirm.isEmpty && mismatch ? "passwordsDoNotMatch" : nil,
                          identifier: "register.confirm")
                Toggle(isOn: $marketing) { Text("marketingConsentLabel").font(AzmnCairo.subheadline) }
                AzmnNotice(key: "acceptTerms", tone: .info)
                // Only this screen's own failure: `model.errorCode` is shared with the sign-in screen, so reading it here
                // showed a wrong-password refusal on a register form the buyer had not submitted yet.
                if let shown = failure {
                    AzmnNotice(key: problemKey(shown), tone: .danger)
                    AuthFailureReason(model: model)
                }
                AzmnPrimaryButton(key: "continueLabel", loading: model.busy) {
                    showRequired = true
                    guard canSubmit else { return }
                    failure = nil
                    Task {
                        await model.register(
                            fullName: fullName, email: email, phone: phone, password: password, marketingConsent: marketing
                        )
                        if model.session == nil { failure = model.errorCode }
                    }
                }
                .accessibilityIdentifier("register.submit")
                AzmnSecondaryButton(key: "signIn", action: onBack)
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
    }
}

/// One identifier in, one recovery link out. The screen says a link was sent, never that it arrived.
struct ForgotPasswordView: View {
    @ObservedObject var model: AppModel
    let onBack: () -> Void
    let onHaveLink: () -> Void
    @State private var identifier = ""
    @State private var sent = false
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text("forgotTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                Text("forgotBody").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                if sent { AzmnNotice(key: "resetLinkSent", tone: .success) }
                AzmnField(key: "phoneHint", text: $identifier, keyboard: .emailAddress)
                if let failure { AzmnNotice(key: problemKey(failure), tone: .danger) }
                AzmnPrimaryButton(key: "sendResetLink", loading: model.busy) {
                    if blank(identifier) {
                        failure = "validation"
                        return
                    }
                    Task {
                        failure = await model.requestPasswordReset(identifier: identifier)
                        sent = failure == nil
                    }
                }
                AzmnSecondaryButton(key: "haveResetLink", action: onHaveLink)
                Button(action: onBack) { Text("signIn").font(AzmnCairo.footnote) }
                    .foregroundStyle(AzmnColors.primary)
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
    }
}

/// The token comes from the emailed link. Without one the screen says the link is not usable and the button stays off.
struct ResetPasswordView: View {
    @ObservedObject var model: AppModel
    let token: String?
    let onBack: () -> Void
    let onDone: () -> Void
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var done = false
    @State private var failure: String?

    private var mismatch: Bool { !confirm.isEmpty && confirm != newPassword }
    private var usable: Bool { !(token ?? "").isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text("resetPasswordTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                Text("resetPasswordBody").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                if !usable { AzmnNotice(key: "resetLinkInvalid", tone: .danger) }
                if done { AzmnNotice(key: "passwordChanged", tone: .success) }
                AzmnField(key: "newPasswordHint", text: $newPassword, secure: true, supporting: "passwordRules")
                AzmnField(key: "confirmPasswordHint", text: $confirm, secure: true, isError: mismatch,
                          supporting: mismatch ? "passwordsDoNotMatch" : nil)
                if let failure { AzmnNotice(key: problemKey(failure), tone: .danger) }
                AzmnPrimaryButton(key: "saveNewPassword", loading: model.busy, enabled: usable) {
                    if newPassword.isEmpty || mismatch {
                        failure = "validation"
                        return
                    }
                    guard let token else { return }
                    Task {
                        failure = await model.resetPassword(token: token, newPassword: newPassword)
                        if failure == nil {
                            done = true
                            onDone()
                        }
                    }
                }
                Button(action: onBack) { Text("signIn").font(AzmnCairo.footnote) }
                    .foregroundStyle(AzmnColors.primary)
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
    }
}

/// A six-digit code sent to the phone or the email. The button needs all six digits.
struct VerifyView: View {
    @ObservedObject var model: AppModel
    let channel: String
    let onBack: () -> Void
    let onVerified: () -> Void
    @State private var code = ""
    @State private var sent = false
    @State private var verified = false
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text("verifyTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
                Text(LocalizedStringKey(channel == "PHONE" ? "verifyPhoneBody" : "verifyEmailBody"))
                    .font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                if sent { AzmnNotice(key: "codeSent", tone: .success) }
                if verified { AzmnNotice(key: "verified", tone: .success) }
                AzmnField(key: "codeHint", text: Binding(get: { code }, set: { code = String($0.prefix(6)) }), keyboard: .numberPad)
                if let failure { AzmnNotice(key: problemKey(failure), tone: .danger) }
                AzmnPrimaryButton(key: "verify", loading: model.busy, enabled: code.count == 6) {
                    Task {
                        failure = await model.confirmVerification(channel: channel, code: code)
                        if failure == nil {
                            verified = true
                            onVerified()
                        }
                    }
                }
                AzmnSecondaryButton(key: "resendCode") {
                    Task {
                        failure = await model.sendVerification(channel: channel)
                        sent = failure == nil
                    }
                }
                Button(action: onBack) { Text("continueLabel").font(AzmnCairo.footnote) }
                    .foregroundStyle(AzmnColors.primary)
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
    }
}

/// The underlying cause of the last sign-in or sign-up failure, for the UI tests only (`-azmnDiagnostics YES`). Drawn
/// at near-zero opacity: a test reads its label, a person never sees it. Absent in a normal launch.
struct AuthFailureReason: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if AppModel.diagnostics, let reason = model.diagnosticReason {
            Text(verbatim: reason)
                .font(.system(size: 2))
                .opacity(0.02)
                .accessibilityIdentifier("auth.failureReason")
        }
    }
}
