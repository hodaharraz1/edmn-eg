import Foundation

extension UUID {
    /// A UUID as the server writes it: lower case. `uuidString` is upper case, and the server and its lists compare ids as
    /// text in places: an upper-case pricing version was refused as "the fees changed" and an upper-case address was "not
    /// found" (purchase tour, run 52238961897), and a saved product's heart never showed as saved. Every id the app sends
    /// or compares goes through this.
    var apiString: String { uuidString.lowercased() }
}
