import AzmnAdminKit
import Foundation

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
        if let body, let parsed = problemBodyCode(body) { return parsed }
        let text = String(describing: response)
        if text.contains("unauthorized") { return "unauthenticated" }
        if text.contains("forbidden") { return "forbidden" }
        if text.contains("notFound") { return "not_found" }
        if text.contains("conflict") { return "conflict" }
        if text.contains("unprocessableContent") { return "validation" }
        if text.contains("tooManyRequests") { return "rate_limited" }
        if text.contains("badRequest") { return "validation" }
        if text.contains("internalServerError") { return "server_error" }
        return "unexpected_response"
    }

    static func isTransient(_ code: String) -> Bool { code == "server_error" }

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

    /// `Operations.<operationId>.Output` is how the generator names every response type, and `<operationId>` is the id
    /// the middleware files the body under. Nil for anything that is not a generated response.
    static func operationID(of response: Any) -> String? {
        let parts = String(reflecting: type(of: response)).split(separator: ".")
        guard let index = parts.firstIndex(of: "Operations"), index + 1 < parts.count else { return nil }
        return String(parts[index + 1])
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
    private static func problemBodyCode(_ body: String) -> String? {
        guard let data = body.data(using: .utf8),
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
            throw AdminFailure("network", message: String(describing: error), transient: true)
        }
    }
}
