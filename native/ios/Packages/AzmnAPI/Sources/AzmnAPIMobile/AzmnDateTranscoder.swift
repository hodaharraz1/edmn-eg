import Foundation
import OpenAPIRuntime

/// Reads the server's timestamps. The server writes them with JavaScript's `toISOString()`, which always carries
/// milliseconds (`2026-12-19T11:57:00.123Z`); the runtime's default `.iso8601` refuses that form, so every answer with a
/// `date-time` field - the sign-in answer's token expiries among them - failed to decode and read as "no internet".
/// Both forms are read; dates are written without fractions, exactly as before.
public struct AzmnDateTranscoder: DateTranscoder {
    private let fractional = ISO8601DateTranscoder.iso8601WithFractionalSeconds
    private let plain = ISO8601DateTranscoder.iso8601

    public init() {}

    public func encode(_ date: Date) throws -> String { try plain.encode(date) }

    public func decode(_ dateString: String) throws -> Date {
        do { return try fractional.decode(dateString) } catch { return try plain.decode(dateString) }
    }
}
