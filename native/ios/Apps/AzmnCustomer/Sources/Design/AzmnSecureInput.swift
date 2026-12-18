import AzmnCore
import SwiftUI
import UIKit

/// FIX-PASSWORD-01: the password field of both apps (the admin target compiles this same file, see its `project.yml`), backed by a UIKit `UITextField` instead of SwiftUI's `SecureField`.
///
/// Measured on a local simulator (Xcode 26.3, iPhone 13 mini, commit 80b19b6): `testSignInFieldsShowWhatIsTyped` typed
/// eight keys one at a time into the sign-in `SecureField` and the field held two. A secure `UITextField` empties itself
/// when editing resumes, and SwiftUI's `SecureField` resumes editing as the screen redraws around it, so earlier keys
/// were thrown away. Here every change is applied by the delegate to the bound string and written back to the field,
/// and the delegate returns `false`, so the system never gets to replace the whole text with the latest key.
///
/// The colours are set on the UIKit field directly (text `textPrimary`, cursor `primary`), so the dots are drawn in the
/// same colour as any other field's text whatever the system scheme. The placeholder is drawn by the caller in SwiftUI,
/// where the catalog and the in-app language are resolved.
struct AzmnSecureInput: UIViewRepresentable {
    @Binding var text: String
    /// Shows the characters instead of dots (the eye button).
    var revealed = false
    var contentType: UITextContentType? = .password
    var identifier: String?
    /// `.natural` follows the app's direction; the admin sign-in passes `.left` for its left-to-right fields.
    var alignment: NSTextAlignment = .natural
    var onFocusChange: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.isSecureTextEntry = !revealed
        field.textContentType = contentType
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartDashesType = .no
        field.smartQuotesType = .no
        field.smartInsertDeleteType = .no
        let base = UIFont(name: "Cairo-Regular", size: 17) ?? .preferredFont(forTextStyle: .body)
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: base)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = UIColor(AzmnColors.textPrimary)
        field.tintColor = UIColor(AzmnColors.primary)
        field.textAlignment = alignment
        field.returnKeyType = .done
        field.accessibilityIdentifier = identifier
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.required, for: .vertical)
        field.addTarget(context.coordinator, action: #selector(Coordinator.edited(_:)), for: .editingChanged)
        field.text = text
        return field
    }

    /// One line high, as wide as offered. Without this a `UITextField` takes every point of height it is offered: on the
    /// admin sign-in, a VStack with a Spacer, the password box grew to fill the screen.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        let natural = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? natural.width, height: natural.height)
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.isSecureTextEntry == revealed {
            field.isSecureTextEntry = !revealed
        }
        if field.text != text {
            field.text = text
        }
        field.accessibilityIdentifier = identifier
        field.textAlignment = alignment
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AzmnSecureInput

        init(_ parent: AzmnSecureInput) {
            self.parent = parent
        }

        func textField(
            _ field: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let current = (field.text ?? "") as NSString
            guard range.location != NSNotFound, NSMaxRange(range) <= current.length else { return false }
            let next = current.replacingCharacters(in: range, with: string)
            field.text = next
            let caret = range.location + (string as NSString).length
            if let position = field.position(from: field.beginningOfDocument, offset: caret) {
                field.selectedTextRange = field.textRange(from: position, to: position)
            }
            parent.text = next
            return false
        }

        /// Password autofill and dictation can write the field without asking the delegate; keep the binding in step.
        @objc func edited(_ field: UITextField) {
            let typed = field.text ?? ""
            if parent.text != typed { parent.text = typed }
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            parent.onFocusChange(true)
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            edited(field)
            parent.onFocusChange(false)
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
