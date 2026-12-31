import Foundation

/// The reason a seller has to write before accepting a cancellation, measured the way the server measures it.
///
/// `src/server/modules/_shared.ts` defines `reasonSchema = z.string().trim().min(3)`, and
/// `src/server/modules/commerce/fulfilment.ts` runs `requireReason(note)` on an accepted cancellation. The app sent no note
/// at all (`note: nil` in `SellerCalls.runSellerOrderStep`), so that step could never succeed; the Flutter app this one
/// mirrors filled the field with a sentence the app wrote, which the buyer and the record then read as the seller's own
/// words. The seller types it now, and this is the rule the button follows.
public enum AzmnCancellationReason {
    /// The server's minimum, counted after trimming.
    public static let minimumLength = 3

    /// The text to send, or nil when it is too short to be accepted.
    public static func note(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= minimumLength ? trimmed : nil
    }
}
