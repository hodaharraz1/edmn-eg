import AzmnSessionKit
import Foundation

/// Turns a generated response that is not the success case into the `AuthFailure` the app already understands.
///
/// The generated response enums differ per operation, so a per-operation switch would repeat the same six lines for every
/// call. The case label is read instead, and the labels are the ones the generator derives from the HTTP status, so the
/// mapping stays the same one the NATIVE-01 gateway uses: 401 unauthenticated, 403 forbidden, 404 not_found, 409 conflict,
/// 422 validation, 429 rate_limited, 5xx transient. An undocumented status keeps its number.
enum Problem {
    static func failure(_ response: Any) -> AuthFailure {
        let text = String(describing: response)
        let label = String(text.prefix { $0 != "(" })
        switch label {
        case "unauthorized": return .refused(code: "unauthenticated")
        case "forbidden": return .refused(code: "forbidden")
        case "notFound": return .refused(code: "not_found")
        case "conflict": return .refused(code: Self.bodyCode(in: text) ?? "conflict")
        case "unprocessableContent": return .refused(code: Self.bodyCode(in: text) ?? "validation")
        case "tooManyRequests": return .refused(code: "rate_limited")
        case "internalServerError": return .transient(reason: "server_error")
        case "undocumented":
            let status = Self.status(in: text)
            return status >= 500 ? .transient(reason: "http_\(status)") : .refused(code: "http_\(status)")
        default: return .refused(code: "http_error")
        }
    }

    /// The server's own problem code from the decoded body, when the case carries one. One status carries several
    /// codes (a 409 is `conflict` or `idempotency_in_progress`), and the checkout key turns on the code, not the status.
    private static func bodyCode(in text: String) -> String? {
        guard let range = text.range(of: "code: ") else { return nil }
        let token = text[range.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        return token.isEmpty ? nil : String(token)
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
        } catch {
            throw AuthFailure.transient(reason: "\(error)")
        }
    }
}
