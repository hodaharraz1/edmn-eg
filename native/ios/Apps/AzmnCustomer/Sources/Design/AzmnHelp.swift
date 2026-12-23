import AzmnCore
import SwiftUI

/// HELP-01: the «؟» that explains a screen, or one thing on it, in plain words. The explanation lives in the ARB under
/// `<key>Help`; `tests/unit/native-help-coverage.test.ts` fails when a screen names a key that has no explanation.
struct AzmnHelpSheet: View {
    let key: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.md) {
            HStack(spacing: AzmnSpacing.xs) {
                AzmnIcons.glyph(AzmnIcons.helpOutlineRounded, size: AzmnSizes.icon)
                    .foregroundStyle(AzmnColors.primary)
                Text("helpTitle")
                    .font(AzmnCairo.font(size: 18, weight: .bold))
                    .foregroundStyle(AzmnColors.textPrimary)
            }
            ScrollView {
                Text(LocalizedStringKey(key + "Help"))
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            AzmnPrimaryButton(key: "helpGotIt") { dismiss() }
        }
        .padding(AzmnSpacing.screen)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// A small «؟» button that opens the explanation for `key`.
struct AzmnHelpButton: View {
    let key: String
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            AzmnIcons.glyph(AzmnIcons.helpOutlineRounded, size: 22)
                .foregroundStyle(AzmnColors.primary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("helpButton"))
        .accessibilityIdentifier("help.\(key)")
        .sheet(isPresented: $open) { AzmnHelpSheet(key: key) }
    }
}

private struct AzmnScreenTitle: ViewModifier {
    let key: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(LocalizedStringKey(key))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { AzmnHelpButton(key: key) }
            }
    }
}

extension View {
    /// The screen's title and its «؟»: the title is the ARB key, the explanation is `<key>Help`.
    func azmnScreen(_ key: String) -> some View {
        modifier(AzmnScreenTitle(key: key))
    }
}
