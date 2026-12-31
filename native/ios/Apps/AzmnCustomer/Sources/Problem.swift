import AzmnCore
import AzmnSessionKit
import Combine
import Foundation
import OpenAPIRuntime

/// Turns a generated response that is not the success case into the `AuthFailure` the app already understands.
///
/// The generated response enums differ per operation, so a per-operation switch would repeat the same six lines for every
/// call. The case label is read instead, and the labels are the ones the generator derives from the HTTP status, so the
/// mapping stays the same one the NATIVE-01 gateway uses: 401 unauthenticated, 403 forbidden, 404 not_found, 409 conflict,
/// 422 validation, 429 rate_limited, 5xx transient. An undocumented status keeps its number.
enum Problem {
    static func failure(_ response: Any) -> AuthFailure {
        let text = String(describing: response)
        // The generated type names fill the first few hundred characters; what the server said is at the end.
        let said = text.range(of: "code: ").map { String(text[$0.lowerBound...]) } ?? text
        AzmnDiagnostics.record("response \(text.prefix { $0 != "(" }): " + said)
        let label = String(text.prefix { $0 != "(" })
        switch label {
        case "unauthorized": return .refused(code: "unauthenticated")
        // The 403's own code (identity_required, step_up_required, seller_required…) decides what the screen offers;
        // reduced to "forbidden", a buyer refused for an unverified National ID got no way to verify it.
        case "forbidden": return .refused(code: ProblemCodes.code(inResponse: response) ?? "forbidden")
        case "notFound": return .refused(code: "not_found")
        case "conflict": return .refused(code: ProblemCodes.code(inResponse: response) ?? "http_409")
        case "unprocessableContent": return .refused(code: ProblemCodes.code(inResponse: response) ?? "http_422")
        case "tooManyRequests": return .refused(code: "rate_limited")
        case "internalServerError": return .transient(reason: "server_error")
        case "undocumented":
            let status = Self.status(in: text)
            return status >= 500 ? .transient(reason: "http_\(status)") : .refused(code: "http_\(status)")
        default: return .refused(code: "http_error")
        }
    }

    /// The problem code a caught error shows. Anything that is not an `AuthFailure` never reached the server, so it reads
    /// as a network failure, the same mapping the screens already use.
    static func code(_ error: Error) -> String {
        guard let failure = error as? AuthFailure else { return "network" }
        return AppModel.problemCode(failure)
    }

    private static func status(in text: String) -> Int {
        guard let range = text.range(of: "statusCode: ") else { return 0 }
        let digits = text[range.upperBound...].prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    /// Run a call and keep every failure inside the one type the screens handle.
    static func guarded<T>(_ block: () async throws -> T) async throws -> T {
        do {
            return try await block()
        } catch let failure as AuthFailure {
            throw failure
        } catch is CancellationError {
            // A cancelled load is not a failure: the screens' `catch is CancellationError` branches only work if it
            // arrives unchanged. Wrapped, a sort change or a leaving screen flashed the network error.
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            if let client = error as? ClientError {
                // The operation and the time say which call failed, and when, beside the transport's own words.
                let underlying = String(describing: client.underlyingError).prefix(160)
                AzmnDiagnostics.record("\(client.operationID) \(client.request?.path ?? ""): \(underlying)")
            } else {
                AzmnDiagnostics.record("error: \(error)")
            }
            throw AuthFailure.transient(reason: "\(error)")
        }
    }
}

/// A route id the app was handed as a string. A malformed one is a bad link, not a new item: the screen says the
/// item was not found instead of asking the server about a random id that can only answer 404.
func routeUUID(_ raw: String) throws -> UUID {
    guard let id = UUID(uuidString: raw) else { throw AuthFailure.refused(code: "not_found") }
    return id
}

/// The last call that failed, kept only in a diagnostics launch (`-azmnDiagnostics YES`, the UI tours): every screen
/// turns such a failure into «مفيش اتصال بالإنترنت», and the tour needs the real cause to say why a screen stayed
/// empty. RootView draws it invisibly (id `diag.lastProblem`); nothing is kept or drawn in any other launch.
@MainActor
final class AzmnDiagnostics: ObservableObject {
    static let shared = AzmnDiagnostics()
    @Published private(set) var lastProblem = ""

    /// The last five failures, newest last, each stamped with the second it happened.
    private var recent: [String] = []

    nonisolated static func record(_ text: String) {
        guard UserDefaults.standard.bool(forKey: "azmnDiagnostics") else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(stamp)] " + String(text.prefix(300))
        Task { @MainActor in
            shared.recent = Array((shared.recent + [line]).suffix(5))
            shared.lastProblem = shared.recent.joined(separator: " | ")
        }
    }
}
