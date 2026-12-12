import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The three states a network-backed screen can be in. A failure carries the problem code, never a sentence.
enum Loadable<T> {
    case loading
    case ready(T)
    case failed(String)
}

/// Server problem codes to the ARB key names the app ships: the list is `errors.dart` in `packages/edmn_design`, plus the
/// transport codes this app adds (`network`, `server_error`, `http_<status>`).
///
/// FIX-ERRTEXT-01: the fallback used to be the network line, so a conflict, a validation refusal, an insufficient stock or a
/// status this build cannot read all told the user to check the connection. Only a code that really is a transport failure
/// says that now (`Problem.code` answers `network` for anything that never reached the server), and a code this build does
/// not know says the generic line.
func problemKeyName(_ code: String) -> String {
    switch code {
    case "unauthenticated": return "errorUnauthenticated"
    case "validation_failed", "validation": return "errorValidation"
    case "forbidden": return "errorForbidden"
    case "not_found": return "errorNotFound"
    case "conflict": return "errorConflict"
    case "invalid_state": return "errorInvalidState"
    case "insufficient_stock": return "errorInsufficientStock"
    case "insufficient_balance": return "errorInsufficientBalance"
    case "rate_limited": return "errorRateLimited"
    case "idempotency_in_progress", "idempotency_key_reused": return "errorIdempotency"
    case "mfa_required": return "errorMfaRequired"
    case "step_up_required": return "errorStepUpRequired"
    case "identity_required": return "errorIdentityRequired"
    case "seller_required": return "errorSellerRequired"
    case "feature_disabled": return "errorFeatureDisabled"
    case "server_error", "internal_error": return "errorInternal"
    case "network": return "errorNetwork"
    default: return "errorUnknown"
    }
}

/// The same key as a `LocalizedStringKey`, for the views that build a `Text` from it.
func problemKey(_ code: String) -> LocalizedStringKey {
    LocalizedStringKey(problemKeyName(code))
}

/// The localized sentence, for the places that need a `String` (a snackbar) rather than a `LocalizedStringKey`.
func problemText(_ code: String) -> String {
    NSLocalizedString(problemKeyName(code), bundle: .main, comment: "")
}

/// Runs `load` when the view appears or `key` changes, and again when the user taps retry. Cancellation is not a failure.
struct LoadView<Key: Equatable & Sendable, T: Sendable, Content: View>: View {
    let key: Key
    let load: @Sendable () async throws -> T
    @ViewBuilder let content: (T) -> Content

    @State private var state: Loadable<T> = .loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch state {
            case .loading:
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let code):
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(code),
                    actionKey: "retry",
                    action: { attempt += 1 }
                )
            case .ready(let value):
                content(value)
            }
        }
        .task(id: TaskKey(key: key, attempt: attempt)) {
            state = .loading
            do {
                state = .ready(try await load())
            } catch is CancellationError {
                return
            } catch let failure as AuthFailure {
                state = .failed(AppModel.problemCode(failure))
            } catch {
                state = .failed("network")
            }
        }
    }

    private struct TaskKey: Equatable {
        let key: Key
        let attempt: Int
    }
}
