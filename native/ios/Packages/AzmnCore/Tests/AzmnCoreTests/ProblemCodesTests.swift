import Testing
@testable import AzmnCore

/// Reading the server's problem code out of a decoded error body, and what that reading is allowed to do to a money key.
///
/// The fakes below copy the shape the generated client produces: an enum case carrying a value, the value carrying `body`,
/// the body carrying `json`, and the decoded problem carrying an optional `code` enum.
@Suite("The problem code and the key")
struct ProblemCodesTests {
    private enum FakeCode: String {
        case conflict, invalid_state, idempotency_in_progress, validation_failed, identity_required, step_up_required, something_new
    }

    private struct FakeProblem { let code: FakeCode? }
    private struct FakeBody { let json: FakeProblem }
    private struct FakeUndocumented { let statusCode: Int; let body: FakeBody }
    private enum FakeResponse {
        case conflict(FakeUndocumented)
        case unprocessableContent(FakeUndocumented)
        case forbidden(FakeUndocumented)
    }

    private func response(_ code: FakeCode?, status: Int = 409) -> FakeResponse {
        .conflict(FakeUndocumented(statusCode: status, body: FakeBody(json: FakeProblem(code: code))))
    }

    @Test("an attempt still running on the server is not read as a moved quote")
    func runningAttemptIsNotAMovedQuote() {
        let read = ProblemCodes.code(inResponse: response(.idempotency_in_progress))
        #expect(read == "idempotency_in_progress")
        #expect(!ProblemCodes.renews(read))
    }

    @Test("a moved quote and a dead intent are read as themselves and renew the key")
    func renewingCodesAreRead() {
        #expect(ProblemCodes.code(inResponse: response(.conflict)) == "conflict")
        #expect(ProblemCodes.renews(ProblemCodes.code(inResponse: response(.conflict))))
        #expect(ProblemCodes.code(inResponse: response(.invalid_state)) == "invalid_state")
        #expect(ProblemCodes.renews(ProblemCodes.code(inResponse: response(.invalid_state))))
    }

    @Test("a validation failure is read and never renews")
    func validationNeverRenews() {
        let refused = FakeUndocumented(statusCode: 422, body: FakeBody(json: FakeProblem(code: .validation_failed)))
        let read = ProblemCodes.code(inResponse: FakeResponse.unprocessableContent(refused))
        #expect(read == "validation_failed")
        #expect(!ProblemCodes.renews(read))
    }

    @Test("a code this build does not document is not passed off as one it does")
    func undocumentedCodeIsUnreadable() {
        #expect(ProblemCodes.code(inResponse: response(.something_new)) == nil)
    }

    @Test("a body this build cannot read gives no code, and no code never renews")
    func unreadableBodyKeepsTheKey() {
        #expect(ProblemCodes.code(inResponse: "not a generated response") == nil)
        #expect(ProblemCodes.code(inResponse: response(nil)) == nil)
        #expect(!ProblemCodes.renews(nil))
        #expect(!ProblemCodes.renews("http_409"))
        #expect(!ProblemCodes.renews("http_422"))
        #expect(!ProblemCodes.renews("Optional"))
    }

    @Test("the status fallback keeps the key, and only the two renewing codes replace it")
    func intentFollowsTheCode() {
        var intent = CheckoutIntent(key: "k1")
        intent.onFailure(code: nil)
        #expect(intent.key == "k1")
        intent.onFailure(code: "http_409")
        #expect(intent.key == "k1")
        intent.onFailure(code: "idempotency_in_progress")
        #expect(intent.key == "k1")
        intent.onFailure(code: "invalid_state")
        #expect(intent.key != "k1")
    }

    @Test("a refusal names why, so the screen can offer the way out, and never renews a key")
    func forbiddenCarriesItsReason() {
        let refused = FakeResponse.forbidden(FakeUndocumented(statusCode: 403, body: FakeBody(json: FakeProblem(code: .identity_required))))
        #expect(ProblemCodes.code(inResponse: refused) == "identity_required")
        #expect(!ProblemCodes.renews("identity_required"))
        let stepUp = FakeResponse.forbidden(FakeUndocumented(statusCode: 403, body: FakeBody(json: FakeProblem(code: .step_up_required))))
        #expect(ProblemCodes.code(inResponse: stepUp) == "step_up_required")
    }

    private enum FakeProblemBody { case application_problem_plus_json(FakeProblem) }
    private struct FakeProblemOutput { let body: FakeProblemBody }
    private enum FakeProblemResponse { case forbidden(FakeProblemOutput) }

    @Test("the server's application/problem+json body is read, the shape every real refusal has")
    func problemJsonBodyIsRead() {
        let refused = FakeProblemResponse.forbidden(FakeProblemOutput(body: .application_problem_plus_json(FakeProblem(code: .identity_required))))
        #expect(ProblemCodes.code(inResponse: refused) == "identity_required")
        let moved = FakeProblemResponse.forbidden(FakeProblemOutput(body: .application_problem_plus_json(FakeProblem(code: .conflict))))
        #expect(ProblemCodes.renews(ProblemCodes.code(inResponse: moved)))
    }
}
