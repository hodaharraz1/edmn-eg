import Foundation

/// The server's own problem code, read out of the decoded body of a generated error.
///
/// The generated error enums differ per operation and their sources are produced at build time, so the gateway cannot name
/// the type. It walks the case's decoded payload instead: the case carries a value, that value carries `body`, the body
/// carries `json`, and the decoded problem carries `code`. The walk is typed data all the way down; only the last step, an
/// enum case with no children to read, is turned into a string, and that string is checked against the codes the server
/// documents, so a value this build does not know can never pass for one it does.
///
/// This replaces the `03-fix-1` parser, which scanned `String(describing:)` of the whole error for `"code: "`. The generated
/// `code` is optional, so that text reads `Optional(...)` and the parser took the word `Optional`; its 409 fallback was
/// `conflict`, the renewing code, so the checkout renewed the key on `idempotency_in_progress` and a still-running attempt
/// could become a second order.
public enum ProblemCodes {
    /// Every code the server documents (`src/server/api/errors.ts`). A leaf outside this list is treated as unreadable.
    public static let documented: [String] = [
        "conflict", "invalid_state", "insufficient_stock", "insufficient_balance", "idempotency_in_progress",
        "validation_failed", "idempotency_key_reused", "not_found", "forbidden", "unauthenticated", "rate_limited",
        // A 403 names why: the screens offer the way out (verify the National ID, finish step-up, open the seller
        // center) only when they can read it, so these are read too.
        "mfa_required", "step_up_required", "identity_required", "seller_required", "feature_disabled",
        "idempotency_key_required", "internal_error",
    ]

    /// The codes that renew a key. They live next to the reader so the rule and the reading cannot drift apart.
    public static let renewing: [String] = ["conflict", "invalid_state"]

    /// The code the response carries, or nil when this build cannot read one. Nil is not an error: the caller falls back to
    /// the status, and a status fallback never renews a key.
    public static func code(inResponse response: Any) -> String? {
        guard let payload = Mirror(reflecting: response).children.first?.value,
              let body = child(of: payload, labelled: "body"),
              // The server answers `application/problem+json`, which the generator names `application_problem_plus_json`;
              // a plain `application/json` body is `json`. Reading only `json` missed every real problem document.
              let json = child(of: body, labelled: "application_problem_plus_json") ?? child(of: body, labelled: "json"),
              let code = child(of: json, labelled: "code")
        else { return nil }
        let leaf = unwrapOptional(code)
        let text = String(describing: leaf)
        return documented.contains(text) ? text : nil
    }

    public static func renews(_ code: String?) -> Bool {
        guard let code else { return false }
        return renewing.contains(code)
    }

    private static func child(of value: Any, labelled label: String) -> Any? {
        Mirror(reflecting: value).children.first { $0.label == label }?.value
    }

    private static func unwrapOptional(_ value: Any) -> Any {
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional, let wrapped = mirror.children.first?.value { return wrapped }
        return value
    }
}
