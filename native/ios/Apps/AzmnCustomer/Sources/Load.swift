import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The three states a network-backed screen can be in. A failure carries the problem code, never a sentence.
enum Loadable<T> {
    case loading
    case ready(T)
    case failed(String)
}

/// Server problem codes to the ARB keys the app ships.
func problemKey(_ code: String) -> LocalizedStringKey {
    switch code {
    case "unauthenticated": return "errorUnauthenticated"
    case "validation": return "errorValidation"
    case "rate_limited": return "errorRateLimited"
    case "forbidden": return "errorForbidden"
    case "not_found": return "errorNotFound"
    case "server_error": return "errorInternal"
    default: return "errorNetwork"
    }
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
