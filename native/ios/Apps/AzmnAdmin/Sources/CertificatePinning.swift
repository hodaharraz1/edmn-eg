import CryptoKit
import Foundation
import Security

/// Certificate pinning for the admin app (SEC-163): the connection is refused unless the server presents a certificate
/// whose SHA-256 is one of the known pins, so a MITM with a trusted CA still cannot read or change admin traffic.
///
/// Two decisions, the same as on Android:
///  - production only: staging's host rotates its certificate on the platform's schedule, and a pin there breaks
///    installs for no gain;
///  - always two pins (current + next), so a routine renewal does not lock every installed copy out.
enum CertificatePinning {
    static let productionHost = "edmneg.com"

    /// `"sha256/BASE64,sha256/BASE64"` to the base64 digests. Anything that is not a `sha256/` pin is ignored.
    static func digests(from raw: String) -> Set<String> {
        var out = Set<String>()
        for part in raw.split(separator: ",") {
            let pin = part.trimmingCharacters(in: .whitespaces)
            guard pin.hasPrefix("sha256/") else { continue }
            let digest = String(pin.dropFirst("sha256/".count))
            if !digest.isEmpty { out.insert(digest) }
        }
        return out
    }

    /// A session that enforces the pins, or a plain one when no pin was configured (debug builds).
    static func session(pins raw: String) -> URLSession {
        let configuration = URLSessionConfiguration.default
        let digests = digests(from: raw)
        guard !digests.isEmpty else { return URLSession(configuration: configuration) }
        return URLSession(
            configuration: configuration,
            delegate: PinningDelegate(digests: digests),
            delegateQueue: nil
        )
    }
}

/// The delegate that does the comparison. Only the production host is pinned: every other host keeps the system's own
/// validation, so pinning here cannot break an unrelated call.
final class PinningDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let digests: Set<String>

    init(digests: Set<String>) {
        self.digests = digests
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              challenge.protectionSpace.host == CertificatePinning.productionHost,
              let trust = challenge.protectionSpace.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard SecTrustEvaluateWithError(trust, nil) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let der = SecCertificateCopyData(leaf) as Data
        let digest = Data(SHA256.hash(data: der)).base64EncodedString()
        if digests.contains(digest) {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
}

extension CertificatePinning {
    /// The pins a build carries: the Info.plist value when a build sets one, otherwise the production pins below.
    static var configuredPins: String {
        if let value = Bundle.main.object(forInfoDictionaryKey: "AzmnCertPins") as? String, !value.isEmpty {
            return value
        }
        return defaultProductionPins
    }

    /// The production certificate pins.
    ///
    /// docs/mobile/CERT_PINNING.md asks for two (the current certificate and the next one) so a renewal does not lock
    /// every installed copy out. Only one exists today because no backup certificate has been issued yet; issuing one
    /// and appending its pin here is an owner action, recorded in docs/mobile/NATIVE_SNAPSHOT_BUDGET.md.
    static let defaultProductionPins = "sha256/kyIdQCeYOw+bv45234LK7q0mwBLbt0CMbjFylHSIzhg="
}
