import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

/// What the server says about this build and the platform: the oldest version it still supports, and whether it is under
/// maintenance.
struct AppConfigData: Sendable {
    let minCustomerVersion: String
    let maintenance: Bool
    /// The server's TEST-money switch, app-wide: while it is off every money step says so in the same words.
    let realMoney: Bool
}

/// The server's rule, copied from the Flutter app's `version.dart` so both apps answer the same question the same way:
/// take the three numeric parts before any `+`, compare them in order, and a build equal to the minimum is still supported.
func isVersionSupported(_ current: String, _ minimum: String) -> Bool {
    func parse(_ version: String) -> [Int] {
        let parts = version.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)[0]
            .split(separator: ".")
            .map { Int($0) ?? 0 }
        return parts + [0, 0, 0]
    }
    let mine = parse(current)
    let floor = parse(minimum)
    for index in 0..<3 where mine[index] != floor[index] {
        return mine[index] > floor[index]
    }
    return true
}

extension GeneratedGateway {
    /// Unauthenticated, so it is read on the first frame, before anyone signs in.
    func appConfig(installationId: String) async throws -> AppConfigData {
        try await Problem.guarded {
            let response = try await client.getAppConfig(.init(
                headers: .init(X_hyphen_EDMN_hyphen_Installation: installationId)
            ))
            if case .ok(let ok) = response {
                let config = try ok.body.json
                return AppConfigData(
                    minCustomerVersion: config.minSupportedVersion.customer,
                    maintenance: config.maintenanceMode,
                    realMoney: config.realMoneyEnabled
                )
            }
            throw Problem.failure(response)
        }
    }
}
