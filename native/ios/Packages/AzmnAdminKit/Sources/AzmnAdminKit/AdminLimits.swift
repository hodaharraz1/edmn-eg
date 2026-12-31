import Foundation

/// The limits the admin API itself declares, so a screen cannot build a request the server always rejects.
///
/// Every number is copied from `openapi/admin.v1.json`, and two of them are stricter on the server than the document
/// says: rejecting a classified ad needs a reason of at least three characters (`decideListing` in the classifieds
/// service) and deciding a safety report needs a note of at least three (`decideReport`). The app used to send an empty
/// reason on every classified rejection, which the server refuses, so a rejection from the phone never went through.
public enum AdminLimits {
    public static let mfaCodeLength = 6
    public static let identifierMin = 3
    public static let safetyNoteMin = 3
    public static let safetyNoteMax = 500
    public static let classifiedReasonMin = 3
    public static let classifiedReasonMax = 500
    public static let revokeReasonMin = 5
    public static let revokeReasonMax = 500
    public static let messageMin = 2
    public static let longTextMax = 4000

    /// `adminMfaVerify` and `adminStepUp` take `^\d{6}$`; anything else is refused before it leaves the app.
    public static func isMfaCode(_ code: String) -> Bool {
        code.count == mfaCodeLength && code.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// The server trims before it measures, so the guard does too.
    public static func longEnough(_ text: String, _ minimum: Int) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimum
    }

    /// `POST /api/v1/admin/users/{userId}/sessions/revoke` takes the account's id in the path, and
    /// `openapi/admin.v1.json` declares it as a UUID with this exact pattern. Checked here so a typo is a sentence under
    /// the field instead of a server refusal the reviewer cannot act on.
    public static func isUserId(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.range(of: userIdPattern, options: .regularExpression) != nil
    }

    private static let userIdPattern =
        "^([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}"
        + "|00000000-0000-0000-0000-000000000000"
        + "|ffffffff-ffff-ffff-ffff-ffffffffffff)$"
}
