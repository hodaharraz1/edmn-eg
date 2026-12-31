import Foundation

/**
 The two fields of `GET /api/v1/app/config` the admin app acts on.

 `getAppConfig` is the mobile spec's public operation (`security: []`, so no bearer is needed) and its `AppConfig` carries
 the minimum version per app plus the maintenance switch. The admin app reads the `admin` half only: the customer minimum
 says nothing about this build.
 */
public struct AdminAppConfig: Sendable, Equatable {
    /// The lowest admin build the server still accepts; empty means it names no minimum.
    public let minAdminVersion: String
    /// True while the platform is in maintenance, when every write is refused.
    public let maintenanceMode: Bool

    public init(minAdminVersion: String, maintenanceMode: Bool) {
        self.minAdminVersion = minAdminVersion
        self.maintenanceMode = maintenanceMode
    }

    /// Reads the admin half of an `AppConfig` body. A body that is not JSON, or not this shape, is no config.
    public init?(json data: Data) {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let minimum = (root["minSupportedVersion"] as? [String: Any])?["admin"] as? String ?? ""
        self.init(minAdminVersion: minimum, maintenanceMode: root["maintenanceMode"] as? Bool ?? false)
    }
}

/// What the root shows instead of the app's screens, or `.none` when nothing blocks it.
public enum AdminBlock: Sendable, Equatable {
    case none, maintenance, updateRequired
}

/// Where the app gets its config. The live one is the app's `AdminConfigClient`; a test scripts it.
public protocol AdminConfigSource: Sendable {
    func load() async -> AdminAppConfig?
}

/**
 Semantic version comparison, the same rules as the Flutter app
 (apps/customer_mobile/lib/src/version.dart): drop the build suffix after "+", compare the first three numeric parts, and
 read anything unparseable as zero.
 */
public func isVersionSupported(_ current: String, minimum: String) -> Bool {
    func parse(_ version: String) -> [Int] {
        let release = version.split(separator: "+", maxSplits: 1).first.map(String.init) ?? ""
        var parts = release.split(separator: ".").map { Int($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        parts.append(contentsOf: [0, 0, 0])
        return Array(parts.prefix(3))
    }

    let have = parse(current)
    let need = parse(minimum)
    for index in 0..<3 where have[index] != need[index] {
        return have[index] > need[index]
    }
    return true
}

/**
 The gate the root draws.

 Maintenance comes first: while the platform is down an update would not help, and the update screen comes back on the
 first launch after maintenance ends. A missing config blocks nothing: the call failing, or a build with no source, must
 never lock an admin out of a working app.
 */
public func adminBlock(config: AdminAppConfig?, currentVersion: String) -> AdminBlock {
    guard let config else { return .none }
    if config.maintenanceMode { return .maintenance }
    return isVersionSupported(currentVersion, minimum: config.minAdminVersion) ? .none : .updateRequired
}
