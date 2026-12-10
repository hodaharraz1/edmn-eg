import AzmnCore
import SwiftUI

/// The shared building blocks, in the same order as the Android `AzmnComponents`. Every word they draw is passed in as a
/// generated key (rule 7), never typed here.

struct AzmnPrimaryButton: View {
    let key: LocalizedStringKey
    var loading = false
    var enabled = true
    /// Flutter's `EdmnPrimaryButton(color:)`: only the white "start now" on the splash and the Acid Lime buy button
    /// override it, and each one names the colour of its own text with it.
    var color: Color? = nil
    var contentColor: Color? = nil
    let action: () -> Void

    private var background: Color {
        if let color { return color }
        return enabled ? AzmnColors.primary : AzmnColors.disabled
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if loading {
                    ProgressView().tint(AzmnColors.onPrimary)
                } else {
                    Text(key).font(AzmnCairo.headline)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: AzmnSizes.buttonHeight)
        }
        .background(background)
        .foregroundStyle(contentColor ?? AzmnColors.onPrimary)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.button))
        .disabled(loading || !enabled)
    }
}

struct AzmnSecondaryButton: View {
    let key: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(key)
                .font(AzmnCairo.headline)
                .frame(maxWidth: .infinity)
                .frame(height: AzmnSizes.secondaryButtonHeight)
        }
        .foregroundStyle(AzmnColors.textPrimary)
        .overlay(RoundedRectangle(cornerRadius: AzmnRadii.button).stroke(AzmnColors.border))
    }
}

/// A text or secure field in the brand's rounded box. `supporting` is the key of a hint or an error line.
struct AzmnField: View {
    let key: LocalizedStringKey
    @Binding var text: String
    var secure = false
    var isError = false
    var supporting: LocalizedStringKey?
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            Group {
                if secure {
                    SecureField(key, text: $text)
                } else {
                    TextField(key, text: $text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .padding()
            .frame(height: AzmnSizes.fieldHeight)
            .background(AzmnColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.field))
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.field).stroke(isError ? AzmnColors.error : AzmnColors.border))
            if let supporting {
                Text(supporting)
                    .font(AzmnCairo.footnote)
                    .foregroundStyle(isError ? AzmnColors.error : AzmnColors.textSecondary)
            }
        }
    }
}

struct AzmnCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(AzmnSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AzmnRadii.card)
                    .fill(AzmnColors.surface)
                    .azmnCardShadow()
            )
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).stroke(AzmnColors.border, lineWidth: 0.5))
    }
}

struct AzmnSectionHeader: View {
    let key: LocalizedStringKey
    var actionKey: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(key).font(AzmnCairo.title3(.bold)).foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            if let actionKey, let action {
                Button(action: action) { Text(actionKey).font(AzmnCairo.subheadline) }
                    .foregroundStyle(AzmnColors.primary)
            }
        }
        .padding(.vertical, AzmnSpacing.xs)
    }
}

/// A full-area message with an optional retry, the one shape every empty or failed screen uses.
struct AzmnMessageState: View {
    let titleKey: LocalizedStringKey
    var bodyKey: LocalizedStringKey?
    var actionKey: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            Text(titleKey).font(AzmnCairo.headline).foregroundStyle(AzmnColors.textPrimary).multilineTextAlignment(.center)
            if let bodyKey {
                Text(bodyKey).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary).multilineTextAlignment(.center)
            }
            if let actionKey, let action {
                Button(action: action) { Text(actionKey).font(AzmnCairo.headline) }
                    .foregroundStyle(AzmnColors.primary)
            }
        }
        .padding(AzmnSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AzmnStatusChip: View {
    enum Tone { case success, danger, warning, info }
    let key: LocalizedStringKey
    let tone: Tone

    private var tint: Color {
        switch tone {
        case .success: return AzmnColors.success
        case .danger: return AzmnColors.error
        case .warning: return AzmnColors.warning
        case .info: return AzmnColors.primary
        }
    }

    var body: some View {
        Text(key)
            .font(AzmnCairo.caption(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, AzmnSpacing.xs)
            .padding(.vertical, AzmnSpacing.xxs)
            .background(tint.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct AzmnPrice: View {
    let piastres: Int?
    var body: some View {
        Text(AzmnMoney.egp(piastres)).font(AzmnCairo.headline(.bold)).foregroundStyle(AzmnColors.textPrimary)
    }
}

struct AzmnKeyValue: View {
    let name: String
    let value: String
    var body: some View {
        HStack(alignment: .top) {
            Text(name).font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textSecondary)
            Spacer()
            Text(value).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
        }
        .padding(.vertical, AzmnSpacing.xxs)
    }
}

/// A remote image that fills its box. A missing or failed url draws the tile colour, never a broken-image glyph.
struct RemoteImage: View {
    let url: String?

    var body: some View {
        if let url, let parsed = URL(string: url) {
            AsyncImage(url: parsed) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                default: AzmnColors.subtle
                }
            }
        } else {
            AzmnColors.subtle
        }
    }
}

/// A coloured line of text for success, danger or info messages. The text is a generated key.
struct AzmnNotice: View {
    let key: LocalizedStringKey
    let tone: AzmnStatusChip.Tone

    private var tint: Color {
        switch tone {
        case .success: return AzmnColors.success
        case .danger: return AzmnColors.error
        case .warning: return AzmnColors.warning
        case .info: return AzmnColors.primary
        }
    }

    var body: some View {
        Text(key)
            .font(AzmnCairo.subheadline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AzmnSpacing.sm)
            .background(tint.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }
}
