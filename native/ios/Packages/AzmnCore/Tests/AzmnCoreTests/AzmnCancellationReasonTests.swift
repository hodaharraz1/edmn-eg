import Testing
@testable import AzmnCore

/// The rule the accept-cancellation form follows: `reasonSchema` in `src/server/modules/_shared.ts` is
/// `z.string().trim().min(3)`, so two characters are refused and three are accepted, both counted after trimming.

@Test func aReasonShorterThanThreeIsNotSent() {
    #expect(AzmnCancellationReason.note("") == nil)
    #expect(AzmnCancellationReason.note("   ") == nil)
    #expect(AzmnCancellationReason.note("no") == nil)
    #expect(AzmnCancellationReason.note(" no ") == nil)
}

@Test func aReasonOfExactlyThreeIsSentTrimmed() {
    #expect(AzmnCancellationReason.note(" why ") == "why")
}

@Test func theWholeReasonIsKept() {
    #expect(AzmnCancellationReason.note("  customer asked to cancel  ") == "customer asked to cancel")
}

@Test func theMinimumIsTheServersThree() {
    #expect(AzmnCancellationReason.minimumLength == 3)
}
