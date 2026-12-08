import AzmnAdminKit
import Foundation
import UIKit

/// The admin operations the registration needs, so the service never names a generated type.
protocol AdminPushTokenPort: Sendable {
    func save(token: String, idempotencyKey: String) async throws
    func delete(idempotencyKey: String) async throws
}

/**
 Push registration on iOS for the admin app.

 The parity audit found one gap in the admin app: `adminSaveMyPushToken` was never called, so the server had no token for
 an admin device. The order is fixed - ask APNs for a token, then hand it to the server for this installation - and the
 token arrives asynchronously at the app delegate, so `received(token:)` is the entry point the delegate calls.

 A build with no push entitlement is not an error: `registerForRemoteNotifications` simply never calls back, the status
 stays `notRegistered`, and nothing else in the app changes. The entitlement is an account change, not a code change.
 */
@MainActor
final class AdminPushRegistration {
    static let shared = AdminPushRegistration()

    enum Status: Sendable, Equatable { case unknown, notRegistered, registered, failed }

    private(set) var status: Status = .unknown
    private(set) var token: String?

    /// Set once, at launch, by the app's object graph.
    var port: AdminPushTokenPort?

    /// The keys the two writes keep, one per intent. See `AdminIdempotency`.
    private var idempotency = AdminIdempotency()

    private init() {}

    /// Asks APNs for a token. Called when the admin reaches the signed-in app.
    func register() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Called from the app delegate once APNs hands over the device token.
    func received(token data: Data) async {
        let hex = AdminPushToken.hex(data)
        guard let port, hex != token else { return }
        token = hex
        let intent = "push-token:" + hex
        do {
            try await port.save(token: hex, idempotencyKey: idempotency.key(for: intent))
            idempotency.settle(intent)
            status = .registered
        } catch let failure as AdminFailure {
            idempotency.settle(intent, failure: failure)
            status = .failed
        } catch {
            // A dropped connection keeps the key: the next token callback retries the same request.
            status = .failed
        }
    }

    /// Called on sign-out, so the server stops sending to a device nobody is signed in on.
    func unregister() async {
        guard let port, token != nil else { return }
        let intent = "push-token-delete:" + (token ?? "")
        do {
            try await port.delete(idempotencyKey: idempotency.key(for: intent))
            idempotency.settle(intent)
        } catch let failure as AdminFailure {
            idempotency.settle(intent, failure: failure)
        } catch {
            return
        }
        token = nil
        status = .notRegistered
    }
}

/// The port over the generated admin client, through `AdminCalls`, so no generated type is named here.
struct AdminPushTokenPortLive: AdminPushTokenPort {
    let calls: AdminCalls

    func save(token: String, idempotencyKey: String) async throws {
        try await calls.saveMyPushToken(token: token, idempotencyKey: idempotencyKey)
    }

    func delete(idempotencyKey: String) async throws {
        try await calls.deleteMyPushToken(idempotencyKey: idempotencyKey)
    }
}
