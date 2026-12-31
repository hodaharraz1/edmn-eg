import AzmnAdminKit
import Foundation
import OpenAPIRuntime
import os

/**
 One place that turns a generated response into the app's failure, so no call site needs a per-operation switch.

 The recipe is the customer app's (`Apps/AzmnCustomer/Sources/Problem.swift`): the non-success case is read from
 `String(describing: response)`, which is the generated case name (`unauthorized`, `forbidden`, `conflict`, ...), so a
 status added to the spec cannot break this file. A 5xx is transient: the session module keeps the session for it.
 */
enum AdminProblem {
    /// The code the screens act on. `step_up_required` and `mfa_required` arrive in the problem body, so the body is read
    /// first when the case carries one, and the status-derived name is the fallback.
    static func code(_ response: Any, body: String? = nil) -> String {
        if let body, let parsed = problemCode(in: body) { return parsed }
        let text = String(describing: response)
        if text.contains("unauthorized") { return "unauthenticated" }
        if text.contains("forbidden") { return "forbidden" }
        if text.contains("notFound") { return "not_found" }
        if text.contains("conflict") { return "conflict" }
        if text.contains("unprocessableContent") { return "validation" }
        if text.contains("tooManyRequests") { return "rate_limited" }
        if text.contains("badRequest") { return "validation" }
        if text.contains("internalServerError") { return "server_error" }
        // CODE-ADMIN-01: a status the document does not declare arrives as `undocumented(statusCode: 400, ...)`, which
        // used to fall through to "unexpected_response" and be shown as a network problem. The status is right there in
        // the case, so it is read and mapped like every other answer.
        if let status = statusCode(in: text) {
            return status >= 500 ? "server_error" : codeFor(status: status)
        }
        return "unexpected_response"
    }

    /// The status codes the app names, for an answer the document does not declare.
    static func codeFor(status: Int) -> String {
        switch status {
        case 400: return "validation"
        case 401: return "unauthenticated"
        case 403: return "forbidden"
        case 404: return "not_found"
        case 409: return "conflict"
        case 422: return "validation"
        case 429: return "rate_limited"
        default: return "http_\(status)"
        }
    }

    /// The status in `undocumented(statusCode: 400, response: ...)`, or nil for a declared case.
    static func statusCode(in text: String) -> Int? {
        guard let range = text.range(of: "statusCode: ") else { return nil }
        let digits = text[range.upperBound...].prefix { $0.isNumber }
        return Int(digits)
    }

    static func isTransient(_ code: String) -> Bool {
        code == "server_error" || code.hasPrefix("http_5")
    }

    static func failure(_ response: Any, body: String? = nil) -> AdminFailure {
        // Most call sites pass only the response. The middleware still kept that operation's body, and the body is
        // where `step_up_required` / `mfa_required` live (both answered as a plain 403), so without it a step-up refusal
        // read as "forbidden" and the prompt never opened. The operation id is the generated type's own namespace.
        let body = body ?? operationID(of: response).flatMap { AdminProblemBody.shared.lastBody(operationID: $0) }
        let code = code(response, body: body)
        return AdminFailure(code, message: nil, transient: isTransient(code), fieldErrors: fieldErrors(body))
    }

    /// The same failure, with the body the middleware kept for this operation (`AdminProblemBody`). Only the calls that
    /// read a field error need it: the spec declares no content on the error answers, so the body never reaches here by
    /// any other route.
    static func failure(_ response: Any, operationID: String) -> AdminFailure {
        failure(response, body: AdminProblemBody.shared.lastBody(operationID: operationID))
    }

    /// `Operations.<operationId>.Output` is how the generator names every response type. The middleware files a refusal's
    /// body under the operation id the document declares (`adminListAlerts`), while the type name is the same id with its
    /// first letter raised (`AdminListAlerts`) - which is why the two are compared through one normal form
    /// (`AdminProblemKey`). Without that, the body was never found for any call that did not pass its own operation id,
    /// `step_up_required` read as `unauthenticated`, and a sensitive action signed the admin out instead of asking for a
    /// code. Nil for anything that is not a generated response.
    static func operationID(of response: Any) -> String? {
        let parts = String(reflecting: type(of: response)).split(separator: ".")
        guard let index = parts.firstIndex(of: "Operations"), index + 1 < parts.count else { return nil }
        return AdminProblemKey.normalized(String(parts[index + 1]))
    }

    /// The problem document's `fieldErrors`: field name to the server's reasons for it, empty when the body has none.
    static func fieldErrors(_ body: String?) -> [String: [String]] {
        guard let body, let data = body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fields = object["fieldErrors"] as? [String: Any]
        else { return [:] }
        var out: [String: [String]] = [:]
        for (name, reasons) in fields {
            if let list = reasons as? [String] { out[name] = list }
        }
        return out
    }

    /// The server's problem body: `{"code": "...", ...}`. Read leniently - a body that is not a problem is not an error.
    static func problemCode(in body: String?) -> String? {
        guard let body, let data = body.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object["code"] as? String
    }

    /// Runs a generated call and maps a thrown error to the app's failure: a refusal keeps its code, a transport error is
    /// transient so the session survives being offline.
    static func guardCall<T>(_ work: () async throws -> T) async throws -> T {
        do {
            return try await work()
        } catch let failure as AdminFailure {
            throw failure
        } catch {
            logFailure(error)
            throw AdminFailure("network", message: String(describing: error), transient: true)
        }
    }

    private static let log = Logger(subsystem: "com.edmneg.admin", category: "network")

    /// Every error that is not a refusal reads as "no connection" on screen, so a payload the app cannot read looked
    /// exactly like being offline. This line names the real cause in the device log. Only the operation, the status and
    /// the cause are written, never the request: its headers carry the session token.
    private static func logFailure(_ error: any Error) {
        let cause: String
        if let client = error as? ClientError {
            let status = client.response.map { String($0.status.code) } ?? "-"
            cause = "\(client.operationID) status=\(status) cause=\(client.causeDescription) " +
                "underlying=\(String(describing: client.underlyingError))"
        } else {
            cause = String(describing: error)
        }
        #if DEBUG
        log.error("admin call failed: \(cause, privacy: .public)")
        #else
        log.error("admin call failed: \(cause, privacy: .private)")
        #endif
    }
}
