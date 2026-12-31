import AzmnCore
import Combine
import SwiftUI

/// Flutter's snackbar, in the two places that decide how it looks: `showEdmnMessage`
/// (`packages/edmn_design/lib/src/components/states.dart:328-347`) and the `snackBarTheme`
/// (`packages/edmn_design/lib/src/theme.dart:146-153`).
///
/// The theme asks for floating behaviour, `EdmnColors.textPrimary` fill, the message in `EdmnType.body` (14/21) and
/// `EdmnColors.onPrimary`, and `EdmnRadii.small` (10) corners. The helper adds the error fill (`EdmnColors.error`), an
/// accent action label when one is passed, and `hideCurrentSnackBar()` before `showSnackBar`, so a second message
/// replaces the first instead of queueing behind it. No duration is set anywhere, so Flutter's default of four seconds
/// applies. `AppShell` draws it above the floating tab bar, the slot Flutter's `ScaffoldMessenger` uses.
@MainActor
final class AzmnSnackbarPresenter: ObservableObject {
    struct Message: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let error: Bool
    }

    @Published private(set) var message: Message?
    private var dismiss: Task<Void, Never>?

    /// Flutter's `showEdmnMessage`: the message on screen is replaced, and this one leaves after four seconds.
    func show(_ text: String, error: Bool = false) {
        dismiss?.cancel()
        let next = Message(text: text, error: error)
        message = next
        dismiss = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            if self?.message?.id == next.id { self?.message = nil }
        }
    }
}

struct AzmnSnackbarView: View {
    let message: AzmnSnackbarPresenter.Message

    var body: some View {
        Text(message.text)
            .font(AzmnType.body.font)
            .foregroundStyle(AzmnColors.onPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AzmnSpacing.md)
            .padding(.vertical, 14)
            .background(message.error ? AzmnColors.error : AzmnColors.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }
}

private struct AzmnSnackbarOverlay: ViewModifier {
    @ObservedObject var presenter: AzmnSnackbarPresenter
    /// The floating bar's clearance, so the snackbar sits above it the way Flutter's Scaffold places it above the bar.
    let bottomInset: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message = presenter.message {
                    AzmnSnackbarView(message: message)
                        // Flutter's floating margin: 15 on each side and 10 under it (`snack_bar.dart`,
                        // `_snackBarMargin = EdgeInsets.fromLTRB(15, 5, 15, 10)`).
                        .padding(.horizontal, 15)
                        .padding(.bottom, bottomInset + 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: AzmnMotion.normal), value: presenter.message)
    }
}

extension View {
    func azmnSnackbar(_ presenter: AzmnSnackbarPresenter, bottomInset: CGFloat = 0) -> some View {
        modifier(AzmnSnackbarOverlay(presenter: presenter, bottomInset: bottomInset))
    }
}
