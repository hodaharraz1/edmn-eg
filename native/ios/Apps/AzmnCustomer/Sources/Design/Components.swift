import AzmnCore
import SwiftUI
import UIKit

/// The shared building blocks, in the same order as the Android `AzmnComponents`. Every word they draw is passed in as a
/// generated key (rule 7), never typed here.

/// Flutter's `EdmnSaveButton` (`cards.dart:1072-1102`): a 32 circle on `surface` with a 1pt `border` side, the filled
/// heart in `brandRed` when saved and the outline heart in `textSecondary` when not, the glyph at `size * 0.56`.
struct AzmnSaveButton: View {
    let saved: Bool
    let label: LocalizedStringKey
    var size: CGFloat = 32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AzmnIcons.glyph(saved ? AzmnIcons.favoriteRounded : AzmnIcons.favoriteBorderRounded, size: size * 0.56)
                .foregroundStyle(saved ? AzmnColors.brandRed : AzmnColors.textSecondary)
                .frame(width: size, height: size)
                .background(Circle().fill(AzmnColors.surface))
                .overlay(Circle().strokeBorder(AzmnColors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(saved ? [.isSelected] : [])
    }
}

struct AzmnPrimaryButton: View {
    let key: LocalizedStringKey
    var loading = false
    var enabled = true
    /// Flutter's `EdmnPrimaryButton(color:)`: only the white "start now" on the splash and the Acid Lime buy button
    /// override it, and each one names the colour of its own text with it.
    var color: Color? = nil
    var contentColor: Color? = nil
    /// Flutter's `icon:`: a Material codepoint drawn before the label at `AzmnSizes.icon` with an `xs` gap.
    var icon: UInt32? = nil
    let action: () -> Void

    private var live: Bool { enabled && !loading }

    /// Flutter's disabled fill is `EdmnColors.border` with `EdmnColors.disabled` on it, not a dimmed primary.
    private var background: Color {
        if let color { return color }
        return live ? AzmnColors.primary : AzmnColors.border
    }

    private var foreground: Color {
        if let contentColor { return contentColor }
        return live ? AzmnColors.onPrimary : AzmnColors.disabled
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if loading {
                    // Flutter: 22 square, 2.4pt stroke, in the disabled colour (`controls.dart:41`).
                    AzmnSpinner(size: 22, stroke: 2.4, color: AzmnColors.disabled)
                } else {
                    HStack(spacing: AzmnSpacing.xs) {
                        if let icon {
                            AzmnIcons.glyph(icon, size: AzmnSizes.icon)
                        }
                        Text(key)
                            .font(AzmnCairo.font(size: 15, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: AzmnSizes.buttonHeight)
        }
        .background(background)
        .foregroundStyle(foreground)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.button))
        .disabled(!live)
    }
}

/// The outlined pill: primary label and a 1.2pt border, the error colour when `destructive`, the border colour when the
/// button cannot be pressed. `compact` is Flutter's small variant: 36 high, `sm` side padding, 14/600 label, 18 icon.
struct AzmnSecondaryButton: View {
    /// The label as a generated key, or `text` for a label that carries a value and cannot be spelled as one.
    var key: LocalizedStringKey?
    var text: String?
    var loading = false
    var enabled = true
    var compact = false
    var destructive = false
    var icon: UInt32? = nil
    let action: () -> Void

    private var live: Bool { enabled && !loading }
    private var tint: Color { destructive ? AzmnColors.error : AzmnColors.primary }
    private var label: Text {
        if let text { return Text(text) }
        return Text(key ?? "")
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if loading {
                    // Flutter draws the outlined button's spinner at 18 with a 2pt stroke (`controls.dart:93`).
                    AzmnSpinner(size: 18, stroke: 2, color: tint)
                } else {
                    HStack(spacing: AzmnSpacing.xs) {
                        if let icon {
                            AzmnIcons.glyph(icon, size: compact ? AzmnSizes.iconSm : AzmnSizes.icon)
                        }
                        label
                            .font(AzmnCairo.font(size: compact ? 14 : 15, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .padding(.horizontal, compact ? AzmnSpacing.sm : AzmnSpacing.md)
            .frame(maxWidth: compact ? nil : .infinity)
            .frame(height: compact ? 36 : AzmnSizes.secondaryButtonHeight)
        }
        .foregroundStyle(tint)
        .overlay(
            RoundedRectangle(cornerRadius: AzmnRadii.button)
                .stroke(live ? tint : AzmnColors.border, lineWidth: 1.2)
        )
        .disabled(!live)
    }
}

/// Flutter's `TextButton`: primary label at `EdmnType.bodyStrong` (14/600), no border and no fill.
struct AzmnTextButton: View {
    let key: LocalizedStringKey
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(key)
                .font(AzmnCairo.font(size: 14, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(AzmnColors.primary)
        .disabled(!enabled)
    }
}

/// The digits rule itself lives in `AzmnCore` (`AzmnDigits`), where the workflow can test it; this name is kept so
/// every existing call site stays as it is.
func azmnLatinDigits(_ text: String) -> String {
    AzmnDigits.latin(text)
}

/// A text or secure field in the brand's rounded box. `supporting` is the key of a hint or an error line.
struct AzmnField: View {
    let key: LocalizedStringKey
    @Binding var text: String
    var secure = false
    var isError = false
    var supporting: LocalizedStringKey?
    var keyboard: UIKeyboardType = .default
    /// The UI tests' handle on the field (CHROME-01's signed-in screen tour). Nil leaves it unnamed, as before.
    var identifier: String? = nil
    /// Flutter's suffix eye (`controls.dart:200-211`): a password field can be revealed, and the eye is the outlined
    /// `visibility` icon at `EdmnSizes.icon` in the secondary colour.
    @State private var revealed = false
    @FocusState private var focused: Bool
    @State private var secureFocused = false
    private static let numeric: Set<UIKeyboardType> = [.numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad]

    /// Flutter's `inputDecorationTheme` (`theme.dart:81-104`): a grey border at rest, primary at 1.5 while focused,
    /// and the error colour when the field is in error.
    private var borderColor: Color {
        if isError { return AzmnColors.error }
        return focused || secureFocused ? AzmnColors.primary : AzmnColors.border
    }

    private var borderWidth: CGFloat { focused || secureFocused ? 1.5 : 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            HStack(spacing: AzmnSpacing.sm) {
                Group {
                    if secure {
                        // FIX-PASSWORD-01: the UIKit-backed field; SwiftUI's `SecureField` dropped typed keys.
                        AzmnSecureInput(text: $text, revealed: revealed, identifier: identifier, onFocusChange: { secureFocused = $0 })
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .leading) {
                                Text(key)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                    .opacity(text.isEmpty ? 1 : 0)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                    } else {
                        TextField(key, text: $text)
                            .accessibilityIdentifier(identifier ?? "")
                            .keyboardType(keyboard)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focused)
                            .onChange(of: text) { _, typed in
                                // An Arabic keyboard types ٠١٢٣ in a number pad. `Int("٥٠٠")` is nil, so amounts,
                                // quantities and codes were refused and their button stayed off with no reason
                                // given. Number fields keep Western digits, which is what the server reads.
                                guard Self.numeric.contains(keyboard) else { return }
                                let latin = azmnLatinDigits(typed)
                                if latin != typed { text = latin }
                            }
                    }
                }
                .font(AzmnCairo.body)
                .foregroundStyle(AzmnColors.textPrimary)
                if secure {
                    Button {
                        revealed.toggle()
                    } label: {
                        AzmnIcons.glyph(
                            revealed ? AzmnIcons.visibilityOffOutlined : AzmnIcons.visibilityOutlined,
                            size: AzmnSizes.icon
                        )
                        .foregroundStyle(AzmnColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(key))
                }
            }
            // Flutter's content padding: `horizontal: EdmnSpacing.md`, `vertical: 14` (`theme.dart:84-87`).
            .padding(.horizontal, AzmnSpacing.md)
            .padding(.vertical, 14)
            // At least the token height, never less: a fixed 52 left 24pt for a Cairo line of 32pt (more at larger
            // text sizes), shorter than one line of the font the field edits in.
            .frame(minHeight: AzmnSizes.fieldHeight)
            .background(AzmnColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.field))
            .overlay(
                RoundedRectangle(cornerRadius: AzmnRadii.field).stroke(borderColor, lineWidth: borderWidth)
            )
            if let supporting {
                Text(supporting)
                    // Flutter's `errorStyle` is `EdmnType.secondary` = 12 (`theme.dart:103`).
                    .font(AzmnCairo.caption)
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
                    // Flutter's `EdmnCard` is a `Material(elevation: 1.5, shadowColor: textPrimary at 12%)`
                    // (`cards.dart:26-35`), and the engine paints that as an elevation shadow on the card's own shape
                    // (`_MaterialInterior` -> `PhysicalShape`, material.dart:548 and :927). It is not the
                    // `EdmnShadows.card` BoxShadow, which other widgets do use. SwiftUI has no elevation, so the fill
                    // carries the same colour with the elevation as the blur and the 1pt downward offset Flutter's
                    // light gives it: the closest approximation, not the engine's own shadow.
                    .shadow(color: AzmnColors.textPrimary.opacity(0.12), radius: 1.5, x: 0, y: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
            // Flutter's `BorderSide` default width is 1, and the border is painted over the content.
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).stroke(AzmnColors.border, lineWidth: 1))
    }
}

struct AzmnSectionHeader: View {
    let key: LocalizedStringKey
    /// Flutter's optional leading icon (`layout.dart:352-355`): `EdmnSizes.icon` (22) in `primary`, an `xs` gap after it.
    var icon: UInt32?
    var actionKey: LocalizedStringKey?
    var action: (() -> Void)?
    /// HELP-02: the ARB key of this section's «؟». Nil draws no button, so a header that explains nothing stays as it
    /// was. The key is a section title (`featuredProducts`), and its explanation is `<key>Help` in both ARBs.
    var helpKey: String? = nil

    var body: some View {
        HStack(spacing: AzmnSpacing.xs) {
            if let icon {
                AzmnIcons.glyph(icon, size: AzmnSizes.icon)
                    .foregroundStyle(AzmnColors.primary)
            }
            // `EdmnType.cardTitle` at w700 (`layout.dart:338-350`): 16, in `textPrimary`.
            Text(key).font(AzmnCairo.callout(.bold)).foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            if let actionKey, let action {
                Button(action: action) {
                    HStack(spacing: 0) {
                        // `EdmnType.secondary` at w700 in primary (`layout.dart:366-372`): 12.
                        Text(actionKey).font(AzmnCairo.caption(.bold))
                        // `Icons.chevron_right_rounded` at `EdmnSizes.iconSm` right after the label (`layout.dart:373`).
                        AzmnIcons.glyph(AzmnIcons.chevronRightRounded, size: AzmnSizes.iconSm)
                    }
                }
                .foregroundStyle(AzmnColors.primary)
            }
            if let helpKey {
                AzmnHelpButton(key: helpKey)
            }
        }
        .padding(.vertical, AzmnSpacing.xs)
    }
}

/// A full-area message with an optional retry, the one shape every empty or failed screen uses.
/// Flutter's empty and error state (`packages/edmn_design/lib/src/components/states.dart:78-140`): the title is
/// `EdmnType.cardTitle` (16) at w700, the message is `EdmnType.body` (14) in the secondary colour, an `xs` gap sits
/// between them, and the action is a 220-wide `EdmnPrimaryButton` an `lg` below. The version this replaces set the title
/// in the 17pt headline, the message in the 17pt body, one 12pt gap everywhere and the action as a plain text button.
struct AzmnMessageState: View {
    let titleKey: LocalizedStringKey
    var bodyKey: LocalizedStringKey?
    var actionKey: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            Text(titleKey)
                .font(AzmnCairo.font(size: 16, weight: .bold))
                .foregroundStyle(AzmnColors.textPrimary)
                .multilineTextAlignment(.center)
            if let bodyKey {
                Text(bodyKey)
                    .font(AzmnCairo.font(size: 14, weight: .regular))
                    .foregroundStyle(AzmnColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, AzmnSpacing.xs)
            }
            if let actionKey, let action {
                AzmnPrimaryButton(key: actionKey, action: action)
                    .frame(width: 220)
                    .padding(.top, AzmnSpacing.lg)
            }
        }
        .padding(AzmnSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AzmnStatusChip: View {
    enum Tone { case success, danger, warning, info, neutral }
    var key: LocalizedStringKey = ""
    let tone: Tone
    /// A label the catalog does not key - a status the app has no words for - drawn as the server sent it.
    var raw: String?

    private var tint: Color {
        switch tone {
        case .success: return AzmnColors.success
        case .danger: return AzmnColors.error
        case .warning: return AzmnColors.warning
        case .neutral: return AzmnColors.textSecondary
        // `EdmnStatusChipSmall` puts `primaryDark` on `primaryLight` (`cards.dart:187-205`).
        case .info: return AzmnColors.primaryDark
        }
    }

    /// The tone's `*Light` token, as Flutter uses `EdmnColors.primaryLight` and as the Android chip already does.
    private var fill: Color {
        switch tone {
        case .success: return AzmnColors.successLight
        case .danger: return AzmnColors.errorLight
        case .warning: return AzmnColors.warningLight
        // Flutter's neutral chip is `subtle` with `textSecondary` ink (`status.dart:21`).
        case .neutral: return AzmnColors.subtle
        case .info: return AzmnColors.infoLight
        }
    }

    var body: some View {
        Group {
            if let raw {
                Text(raw)
            } else {
                Text(key)
            }
        }
            .font(AzmnCairo.caption(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, AzmnSpacing.xs)
            .padding(.vertical, AzmnSpacing.xxs)
            .background(fill)
            .clipShape(Capsule())
    }
}

enum AzmnStepState { case done, current, pending, failed }

struct AzmnTimelineStep {
    let title: String
    let state: AzmnStepState
    var time: String?
    var detail: String?
}

/// Flutter's `EdmnTrackingTimeline` (`status.dart:64-160`): a green check for every finished step joined by a green
/// line, the current step in the brand blue, a pending step as a grey outline, and a failed one as a red cross. Each
/// step's title is `bodyStrong`, w800 while it is the current one and `textSecondary` while it is still pending, with
/// its time and detail under it. The steps come from the server's own events.
struct AzmnTrackingTimeline: View {
    let steps: [AzmnTimelineStep]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                row(step, isLast: index == steps.count - 1)
            }
        }
    }

    private func row(_ step: AzmnTimelineStep, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: AzmnSpacing.sm) {
            VStack(spacing: 0) {
                dot(step.state)
                if !isLast {
                    Rectangle()
                        .fill(step.state == .done ? AzmnColors.success : AzmnColors.border)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(step.title)
                    .font(AzmnCairo.font(
                        size: AzmnType.bodyStrong.size,
                        weight: step.state == .current ? .heavy : .bold
                    ))
                    .foregroundStyle(step.state == .pending ? AzmnColors.textSecondary : AzmnColors.textPrimary)
                if let time = step.time {
                    Text(time).font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                }
                if let detail = step.detail {
                    Text(detail).font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                }
            }
            .padding(.top, 2)
            .padding(.bottom, isLast ? 0 : AzmnSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func dot(_ state: AzmnStepState) -> some View {
        switch state {
        case .done:
            circleDot(AzmnColors.success, AzmnIcons.checkRounded, 18)
        case .current:
            circleDot(AzmnColors.primary, AzmnIcons.circleRounded, 10)
        case .failed:
            circleDot(AzmnColors.error, AzmnIcons.closeRounded, 18)
        case .pending:
            Circle()
                .stroke(AzmnColors.disabled, lineWidth: 2)
                .frame(width: 28, height: 28)
        }
    }

    private func circleDot(_ color: Color, _ glyph: UInt32, _ size: CGFloat) -> some View {
        ZStack {
            Circle().fill(color).frame(width: 28, height: 28)
            AzmnIcons.glyph(glyph, size: size).foregroundStyle(AzmnColors.onPrimary)
        }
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

/// Flutter's `EdmnThumb` (`media.dart:44-70`): a 56 box on `surface` with a hairline `border`, the `small` radius, an
/// `xxs` inset, and the photo inside kept whole (`contain`). A missing url draws the tile colour.
struct AzmnThumb: View {
    let url: String?
    var size: CGFloat = AzmnSizes.thumb

    var body: some View {
        RemoteImage(url: url, fit: .fit)
            .padding(AzmnSpacing.xxs)
            .frame(width: size, height: size)
            .background(AzmnColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
            .overlay(RoundedRectangle(cornerRadius: AzmnRadii.small).stroke(AzmnColors.border, lineWidth: 1))
    }
}

/// A remote image that fills its box. A missing or failed url draws the tile colour, never a broken-image glyph.
struct RemoteImage: View {
    let url: String?
    /// Flutter's `BoxFit`: product photos keep their own aspect (`contain`), everything else fills and crops.
    var fit: ContentMode = .fill

    /// APP-10: `AsyncImage` gives up for good on its first failure, and inside a lazy rail or grid that failure is often
    /// only the load being cancelled while the cell was laid out again, so some photos stayed grey until the screen was
    /// rebuilt. A failed load is tried again, a little later each time, up to three more times.
    @State private var attempt = 0
    private static let retries = 3

    var body: some View {
        if let url, let parsed = URL(string: url) {
            AsyncImage(url: parsed) { phase in
                switch phase {
                case .success(let image):
                    if fit == .fill {
                        // CHROME-01: a filled photo is drawn over a clear box the size its parent offers and cropped to
                        // it. Laid out on its own it reports the photo's scaled size, which is wider than the box, and a
                        // flexible parent grows to match: the home hero ran off the screen and photos looked oversized.
                        Color.clear
                            .overlay { image.resizable().scaledToFill() }
                            .clipped()
                    } else {
                        image.resizable().aspectRatio(contentMode: .fit)
                    }
                case .failure:
                    AzmnColors.subtle.task {
                        guard attempt < Self.retries else { return }
                        do {
                            try await Task.sleep(for: .milliseconds(600 * (attempt + 1)))
                        } catch {
                            return
                        }
                        attempt += 1
                    }
                default:
                    AzmnColors.subtle
                }
            }
            .id(attempt)
        } else {
            AzmnColors.subtle
        }
    }
}

/// Flutter's `EdmnStatusChipSmall` (`cards.dart:193-210`): the condition chip drawn on a product photo, in the pale
/// primary pair rather than the semantic tones `AzmnStatusChip` uses.
struct AzmnStatusChipSmall: View {
    let label: String

    var body: some View {
        Text(label)
            .font(AzmnType.caption.font)
            .foregroundStyle(AzmnColors.primaryDark)
            .padding(.horizontal, AzmnSpacing.xs)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: AzmnRadii.chip).fill(AzmnColors.primaryLight))
    }
}

/// Flutter's `EdmnProductCard` (`cards.dart:46-190`): the card every rail, grid and list draws. The photo keeps its own
/// aspect (`contain`, never cropped) and takes the space the text leaves; the condition chip sits top-leading and the
/// heart top-trailing; the foot is either the out-of-stock box or the add button.
///
/// `height` is the height Flutter gives the card inside a grid or a rail (300); without it the photo is a square.
/// `saved` nil means no heart, which is Flutter's own rule (`saved != null`).
struct AzmnProductCard: View {
    let title: String
    let imageUrl: String?
    let pricePiastres: Int?
    let onTap: () -> Void
    var compareAtPiastres: Int? = nil
    var badge: String? = nil
    var unavailableLabel: LocalizedStringKey? = nil
    var addLabel: LocalizedStringKey? = nil
    var adding = false
    var saved: Bool? = nil
    var saveLabel: LocalizedStringKey = "wishlistAdd"
    var onToggleSaved: (() -> Void)? = nil
    var onAdd: (() -> Void)? = nil
    var width: CGFloat? = 156
    var height: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            photo
            Spacer(minLength: AzmnSpacing.xs)
            Text(title)
                .font(AzmnCairo.font(size: AzmnType.secondary.size, weight: .semibold))
                .foregroundStyle(AzmnColors.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                // A tap on the title opens the card: the UI tests open a product this way.
                .accessibilityIdentifier("product.card.title")
            Spacer(minLength: AzmnSpacing.xxs)
            HStack(spacing: AzmnSpacing.xxs) {
                Text(AzmnMoney.egp(pricePiastres))
                    .font(AzmnCairo.font(size: AzmnType.bodyStrong.size, weight: .bold))
                    .foregroundStyle(AzmnColors.textPrimary)
                if let compare = compareAtPiastres, let price = pricePiastres, compare > price {
                    Text(AzmnMoney.egp(compare))
                        .font(AzmnType.caption.font)
                        .strikethrough()
                        .foregroundStyle(AzmnColors.textSecondary)
                }
            }
            Spacer(minLength: AzmnSpacing.xs)
            if let unavailableLabel {
                Text(unavailableLabel)
                    .font(AzmnType.caption.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: AzmnRadii.chip).fill(AzmnColors.subtle))
            } else if let addLabel {
                AzmnSecondaryButton(key: addLabel, loading: adding, compact: true, icon: AzmnIcons.addShoppingCartRounded) {
                    onAdd?()
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .frame(height: height, alignment: .top)
        .padding(AzmnSpacing.xs)
        .background(RoundedRectangle(cornerRadius: AzmnRadii.card).fill(AzmnColors.surface))
        .overlay(RoundedRectangle(cornerRadius: AzmnRadii.card).strokeBorder(AzmnColors.border, lineWidth: 1))
        .azmnCardShadow()
        .contentShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
        .onTapGesture { onTap() }
    }

    /// Square when the caller gives no height (a rail), and the flexible middle when it does (the 300 grid cell).
    @ViewBuilder
    private var photo: some View {
        let stack = ZStack(alignment: .topLeading) {
            RemoteImage(url: imageUrl, fit: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
            if let badge {
                AzmnStatusChipSmall(label: badge)
            }
            if let saved {
                AzmnSaveButton(saved: saved, label: saveLabel, action: { onToggleSaved?() })
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        if height == nil {
            stack.aspectRatio(1, contentMode: .fit)
        } else {
            stack.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Flutter's `categoryImage(slug)` (`apps/customer_mobile/lib/src/common/category_images.dart`): the photo bundled for a
/// category slug, or the tile colour when none is bundled, which is Flutter's own fallback.
///
/// The photos are generated into the asset catalog by `scripts/native/copy-category-photos.sh`; until that has run for a
/// slug the tile colour is drawn, so the screen is correct either way.
struct CategoryPhoto: View {
    let slug: String?

    var body: some View {
        if let slug, let image = UIImage(named: "cat_" + slug.replacingOccurrences(of: "-", with: "_")) {
            // CHROME-01: cropped to the box it is given, never wider than it (see RemoteImage).
            Color.clear
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipped()
        } else {
            AzmnColors.subtle
        }
    }
}

/// Flutter's `EdmnNotice`: a tinted box carrying a tone icon and the message. The tone picks the `*Light` fill and the
/// matching ink, info takes the primary pair, and the message itself stays `textPrimary` while the icon takes the tone
/// colour. The icon is the tone's own unless the caller names one, which is Flutter's optional `icon:` argument.
struct AzmnNotice: View {
    let key: LocalizedStringKey
    let tone: AzmnStatusChip.Tone
    /// Flutter's `icon:` override. Nil draws the tone's default.
    var icon: UInt32?

    var body: some View {
        AzmnNoticeBox(tone: tone, icon: icon, content: Text(key))
    }
}

/// The notice itself, taking the message as a `Text` so a string that carries a value (`processingDays 3`) can use it
/// too: Flutter's notice takes a plain `String`, and a key with a positional format cannot be spelled as a key here.
struct AzmnNoticeBox: View {
    let tone: AzmnStatusChip.Tone
    /// Flutter's `icon:` override. Nil draws the tone's default.
    var icon: UInt32?
    let content: Text
    /// Flutter's `title:` (`status.dart:409-416`): a bold line in the tone's ink above the message.
    var title: Text?

    private var fill: Color {
        switch tone {
        case .success: return AzmnColors.successLight
        case .danger: return AzmnColors.errorLight
        case .warning: return AzmnColors.warningLight
        case .info: return AzmnColors.primaryLight
        // Flutter's `EdmnNotice` folds neutral into its info arm (`status.dart:374-395`: the `_ =>` case draws
        // `primaryLight` fill, `primaryDark` ink and `info_outline_rounded`).
        case .neutral: return AzmnColors.primaryLight
        }
    }

    private var ink: Color {
        switch tone {
        case .success: return AzmnColors.success
        case .danger: return AzmnColors.error
        case .warning: return AzmnColors.warning
        case .info: return AzmnColors.primaryDark
        // Same info arm as the fill above (`status.dart:390-394`).
        case .neutral: return AzmnColors.primaryDark
        }
    }

    private var toneIcon: UInt32 {
        switch tone {
        case .success: return AzmnIcons.checkCircleOutlineRounded
        case .danger: return AzmnIcons.errorOutlineRounded
        case .warning: return AzmnIcons.hourglassTopRounded
        case .info: return AzmnIcons.infoOutlineRounded
        // Same info arm as the fill above (`status.dart:390-394`).
        case .neutral: return AzmnIcons.infoOutlineRounded
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: AzmnSpacing.xs) {
            AzmnIcons.glyph(icon ?? toneIcon, size: AzmnSizes.icon).foregroundStyle(ink)
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    title
                        .font(AzmnCairo.font(size: AzmnType.bodyStrong.size, weight: .bold))
                        .foregroundStyle(ink)
                }
                content
                    .font(AzmnType.secondary.font)
                    .lineSpacing(AzmnType.secondary.lineSpacing)
                    .foregroundStyle(AzmnColors.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AzmnSpacing.sm)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }
}

/// Flutter's `EdmnMotionQuantityStepper` (`motion_quantity_stepper.dart:32-133`): a `surface` pill with a 1pt `border`
/// and the chip radius, `[+] 28-wide value [-]`, 36pt buttons carrying the `add_rounded`/`remove_rounded` glyphs at 18,
/// and a step only while the value stays inside `min...max`. `enabled: false` is Flutter's nil `onChanged`: the same
/// pill with both buttons dead, which is how the product page stops the stepper on an unavailable variant.
struct AzmnQuantityStepper: View {
    let value: Int
    var enabled: Bool = true
    var min: Int = 1
    var max: Int = 99
    var onChange: (Int) -> Void = { _ in }

    @Environment(\.layoutDirection) private var direction

    private func canStep(_ next: Int) -> Bool { enabled && next >= min && next <= max }

    /// Minus on the left and plus on the right in both languages: in Arabic that is [+] value [-] from the start, as
    /// Flutter draws it; in English the start is the left, so the order turns round ("+ 1 -" read wrongly).
    var body: some View {
        let rightToLeft = direction == .rightToLeft
        HStack(spacing: 0) {
            button(rightToLeft ? AzmnIcons.addRounded : AzmnIcons.removeRounded, next: rightToLeft ? value + 1 : value - 1)
            Text(String(value))
                .font(AzmnCairo.font(size: 14, weight: .semibold))
                .foregroundStyle(AzmnColors.textPrimary)
                .frame(width: 28)
            button(rightToLeft ? AzmnIcons.removeRounded : AzmnIcons.addRounded, next: rightToLeft ? value - 1 : value + 1)
        }
        .background(AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.chip))
        .overlay(RoundedRectangle(cornerRadius: AzmnRadii.chip).stroke(AzmnColors.border, lineWidth: 1))
    }

    private func button(_ glyph: UInt32, next: Int) -> some View {
        let on = canStep(next)
        return Button { onChange(next) } label: {
            AzmnIcons.glyph(glyph, size: AzmnSizes.iconSm)
                .foregroundStyle(on ? AzmnColors.textPrimary : AzmnColors.disabled)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .disabled(!on)
    }
}

/// Flutter's `EdmnSkeletonList` (`packages/edmn_design/lib/src/components/states.dart:33-77`): the placeholder rows a
/// screen shows while its data loads, pulsing between 45% and full opacity over 900ms. Same numbers as Flutter: `rows`
/// 4 by default, row height 88, `screen` padding, `sm` between rows, `subtle` fill and the card radius.
struct AzmnSkeletonList: View {
    var rows: Int = 4
    var rowHeight: CGFloat = 88
    @State private var pulse = false

    var body: some View {
        VStack(spacing: AzmnSpacing.sm) {
            ForEach(0..<rows, id: \.self) { _ in
                RoundedRectangle(cornerRadius: AzmnRadii.card)
                    .fill(AzmnColors.subtle)
                    .frame(height: rowHeight)
            }
        }
        .padding(AzmnSpacing.screen)
        .opacity(pulse ? 1 : 0.45)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("loading"))
        .accessibilityIdentifier("loading")
    }
}

/// Flutter's `EdmnStepper` (`status.dart:188-275`): one circle per step with a connector between them, the number while
/// the step is current or still to come, a check once it is behind, and the label under each circle.
struct AzmnStepper: View {
    let labels: [LocalizedStringKey]
    let current: Int

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                VStack(spacing: AzmnSpacing.xxs) {
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(leading(index))
                            .frame(maxWidth: .infinity)
                            .frame(height: 2)
                        ZStack {
                            Circle()
                                .fill(index <= current ? AzmnColors.primary : AzmnColors.border)
                                .frame(width: 28, height: 28)
                            if index < current {
                                AzmnIcons.glyph(AzmnIcons.checkRounded, size: 18)
                                    .foregroundStyle(AzmnColors.onPrimary)
                            } else {
                                Text("\(index + 1)")
                                    .font(AzmnType.secondary.font)
                                    .fontWeight(.bold)
                                    .foregroundStyle(index == current ? AzmnColors.onPrimary : AzmnColors.textSecondary)
                            }
                        }
                        Rectangle()
                            .fill(trailing(index))
                            .frame(maxWidth: .infinity)
                            .frame(height: 2)
                    }
                    Text(label)
                        .font(AzmnType.secondary.font)
                        .fontWeight(.bold)
                        .foregroundStyle(index <= current ? AzmnColors.primaryDark : AzmnColors.disabled)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The connector before the first circle and after the last one is not drawn (`status.dart:213-228`).
    private func leading(_ index: Int) -> Color {
        if index == 0 { return Color.clear }
        return index <= current ? AzmnColors.primary : AzmnColors.border
    }

    private func trailing(_ index: Int) -> Color {
        if index == labels.count - 1 { return Color.clear }
        return index < current ? AzmnColors.primary : AzmnColors.border
    }
}

/// Flutter's `EdmnAmountSummary` (`status.dart:277-355`): one row per amount, then the total in its own highlighted box.
/// Every figure is the server's; nothing here is added up.
struct AzmnAmountSummary: View {
    /// The label key and the amount it names. A nil amount draws the dash `AzmnMoney` uses for an unknown figure.
    let rows: [(LocalizedStringKey, Int?)]
    let totalLabel: LocalizedStringKey
    let totalPiastres: Int?
    var note: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: AzmnSpacing.xs) {
                    Text(row.0)
                        .font(AzmnType.body.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                    Spacer()
                    Text(AzmnMoney.egp(row.1))
                        .font(AzmnType.bodyStrong.font)
                        .fontWeight(.bold)
                        .foregroundStyle(AzmnColors.textPrimary)
                }
                .padding(.horizontal, AzmnSpacing.xxs)
                .padding(.vertical, AzmnSpacing.xxs)
            }
            HStack(spacing: AzmnSpacing.xs) {
                Text(totalLabel)
                    .font(AzmnType.cardTitle.font)
                    .fontWeight(.heavy)
                    .foregroundStyle(AzmnColors.textPrimary)
                Spacer()
                Text(AzmnMoney.egp(totalPiastres))
                    .font(AzmnType.priceLarge.font)
                    .foregroundStyle(AzmnColors.textPrimary)
            }
            .padding(.horizontal, AzmnSpacing.md)
            .padding(.vertical, AzmnSpacing.sm)
            .background(AzmnColors.primaryLight)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
            .padding(.top, AzmnSpacing.xs)
            if let note {
                Text(note)
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .padding(.top, AzmnSpacing.xs)
            }
        }
    }
}
