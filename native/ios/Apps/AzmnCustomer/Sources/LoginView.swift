import AzmnCore
import SwiftUI

/// The sign-in screen, matching the Flutter one: title and subtitle, identifier, password, the error notice, the sign-in
/// button. Social sign-in, guest entry and the register link belong to NATIVE-02 (full auth) and are not drawn here
/// rather than drawn dead.
///
/// Every word is a generated key from the ARB files (rule 7): the literal here is the key, the text is the catalog.
struct LoginView: View {
    @ObservedObject var model: AppModel
    var onRegister: () -> Void = {}
    var onForgot: () -> Void = {}
    @State private var identifier = ""
    @State private var password = ""
    @State private var showRequired = false

    private var identifierBlank: Bool {
        identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var passwordBlank: Bool { password.isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: AzmnSpacing.sm) {
                Text("welcomeTitle")
                    .font(AzmnCairo.title2(.bold))
                    .foregroundStyle(AzmnColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.top, AzmnSpacing.xxl)
                Text("welcomeSubtitle")
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .multilineTextAlignment(.center)

                // The colours are written on the field instead of being left to the system scheme: Flutter's field
                // text is `EdmnType.body` in `textPrimary`, the hint is the same size in `textSecondary`, and the
                // cursor is `primary` (`packages/edmn_design/lib/src/theme.dart`, `inputDecorationTheme`).
                TextField("", text: $identifier, prompt: Text("phoneHint").foregroundColor(AzmnColors.textSecondary))
                    .foregroundStyle(AzmnColors.textPrimary)
                    .tint(AzmnColors.primary)
                    .textContentType(.username)
                    .accessibilityIdentifier("login.identifier")
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal)
                    .frame(minHeight: AzmnSizes.fieldHeight)
                    .background(AzmnColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.field))
                    .overlay(RoundedRectangle(cornerRadius: AzmnRadii.field).stroke(
                        showRequired && identifierBlank ? AzmnColors.error : AzmnColors.border
                    ))
                    .padding(.top, AzmnSpacing.xl)

                SecureField("", text: $password, prompt: Text("passwordLabel").foregroundColor(AzmnColors.textSecondary))
                    .foregroundStyle(AzmnColors.textPrimary)
                    .tint(AzmnColors.primary)
                    .textContentType(.password)
                    .accessibilityIdentifier("login.password")
                    .padding(.horizontal)
                    .frame(minHeight: AzmnSizes.fieldHeight)
                    .background(AzmnColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.field))
                    .overlay(RoundedRectangle(cornerRadius: AzmnRadii.field).stroke(
                        showRequired && passwordBlank ? AzmnColors.error : AzmnColors.border
                    ))

                if let code = model.errorCode {
                    Text(problemKey(code))
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.error)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    showRequired = true
                    guard !identifierBlank, !passwordBlank else { return }
                    Task { await model.signIn(identifier: identifier, password: password) }
                } label: {
                    ZStack {
                        if model.busy {
                            AzmnSpinner(size: 22, stroke: 2.4, color: AzmnColors.disabled)
                        } else {
                            Text("signIn").font(AzmnCairo.headline)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: AzmnSizes.buttonHeight)
                }
                .background(AzmnColors.primary)
                .foregroundStyle(AzmnColors.onPrimary)
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.button))
                .disabled(model.busy)
                .padding(.top, AzmnSpacing.lg)

                Text("forgotPassword")
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { onForgot() }

                HStack(spacing: AzmnSpacing.xxs) {
                    Text("noAccount").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                    Button { onRegister() } label: { Text("createAccount").font(AzmnCairo.body) }
                        .foregroundStyle(AzmnColors.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.xl)
        }
        .background(AzmnColors.background)
        // FIX-LOGINTITLE-01: the screen sits in a NavigationStack whose bar is transparent, so a scrolled (or
        // keyboard-shifted) title drew under the clock and showed through the status bar. An opaque bar in the screen's
        // own colour keeps that edge solid in every scroll position, and a scroll now puts the keyboard away instead of
        // parking the title under the bar.
        .toolbarBackground(AzmnColors.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
    }
}
