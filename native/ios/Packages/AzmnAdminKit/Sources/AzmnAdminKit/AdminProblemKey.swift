import Foundation

/// One normal form for an operation id.
///
/// The generated client names a response type `Operations.AdminListAlerts.Output` (the document's id with its first
/// letter raised), while a `ClientMiddleware` is handed the document's own id, `adminListAlerts`. Anything keyed by an
/// operation id - the kept refusal body is - has to compare the two spellings, and the letters are the part that cannot
/// differ between them.
public enum AdminProblemKey {
    public static func normalized(_ operationID: String) -> String {
        operationID.lowercased()
    }
}
