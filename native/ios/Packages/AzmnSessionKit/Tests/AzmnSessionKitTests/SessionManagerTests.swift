import Foundation
import Testing
@testable import AzmnSessionKit

/// Flutter parity: one session, one single-use refresh token. The cases that matter are the ones where a second refresh
/// would revoke the session, and the ones where being offline must not sign the user out.
@Suite("SessionManager")
struct SessionManagerTests {
    @Test("sign in stores the session and the installation id from the device")
    func signInStores() async throws {
        let store = FakeStore()
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("a", "r") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let session = try await manager.signIn(identifier: "mona@demo.edmn.local", password: "pw", device: Fixtures.device)

        #expect(session.accessToken == "access-1")
        #expect(session.installationId == "installation-0000000001")
        #expect(store.writes == 1)
        #expect(await manager.current() == session)
    }

    @Test("sign in carries the captcha answer to the gateway")
    func signInCarriesCaptcha() async throws {
        let store = FakeStore()
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("a", "r") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        _ = try await manager.signIn(
            identifier: "mona@demo.edmn.local",
            password: "pw",
            device: Fixtures.device,
            captchaToken: "turnstile-1"
        )

        #expect(await gateway.lastCaptcha == "turnstile-1")
    }

    @Test("sign in without a captcha sends nil, not an empty string")
    func signInWithoutCaptchaSendsNil() async throws {
        let store = FakeStore()
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("a", "r") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        _ = try await manager.signIn(identifier: "mona@demo.edmn.local", password: "pw", device: Fixtures.device)

        #expect(await gateway.lastCaptcha == nil)
    }

    @Test("registration stores the session the server returned, with the installation id from the device")
    func registerStores() async throws {
        let store = FakeStore()
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("a", "r") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let session = try await manager.register(
            fullName: "Mona Ali",
            email: "mona@demo.edmn.local",
            phone: "01012345678",
            password: "Passw0rd!",
            marketingConsent: true,
            device: Fixtures.device
        )

        #expect(session.accessToken == "access-1")
        #expect(session.installationId == "installation-0000000001")
        #expect(store.writes == 1)
        #expect(await gateway.registerCalls == 1)
        #expect(await manager.current() == session)
    }

    @Test("a fresh access token is used as it is, with no refresh call")
    func freshToken() async throws {
        let store = FakeStore(session: Fixtures.session())
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let valid = try await manager.validSession()

        #expect(valid?.accessToken == "access-1")
        #expect(await gateway.refreshCalls == 0)
    }

    @Test("an expired access token is refreshed once and the new tokens are stored")
    func expiredToken() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: -10))
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let valid = try await manager.validSession()

        #expect(valid?.accessToken == "access-2")
        #expect(valid?.refreshToken == "refresh-2")
        #expect(valid?.fullName == "منى")
        #expect(await gateway.refreshCalls == 1)
        #expect(store.writes == 1)
        #expect(store.read()?.accessToken == "access-2")
    }

    @Test("concurrent callers share one refresh, because a second refresh would revoke the session")
    func concurrentRefresh() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: -10))
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let tokens = try await withThrowingTaskGroup(of: String?.self) { group in
            for _ in 0..<5 {
                group.addTask { try await manager.validSession()?.accessToken }
            }
            var collected: [String?] = []
            for try await token in group { collected.append(token) }
            return collected
        }

        #expect(await gateway.refreshCalls == 1)
        #expect(tokens.count == 5)
        #expect(tokens.allSatisfy { $0 == "access-2" })
    }

    @Test("a refused refresh clears the session")
    func refusedRefresh() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: -10))
        let gateway = FakeGateway(refreshAnswer: { throw AuthFailure.refused(code: "unauthenticated") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let valid = try await manager.validSession()

        #expect(valid == nil)
        #expect(store.clears == 1)
        #expect(await manager.current() == nil)
    }

    @Test("a network failure during refresh keeps the session and rethrows")
    func transientRefresh() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: -10))
        let gateway = FakeGateway(refreshAnswer: { throw AuthFailure.transient(reason: "offline") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        await #expect(throws: AuthFailure.self) { try await manager.validSession() }

        #expect(store.clears == 0)
        #expect(await manager.current() != nil)
    }

    @Test("an ended session is dropped without a refresh call")
    func sessionOver() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: -10, sessionExpiresIn: -5))
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let valid = try await manager.validSession()

        #expect(valid == nil)
        #expect(await gateway.refreshCalls == 0)
        #expect(store.clears == 1)
    }

    @Test("the access token is treated as expired within the skew window")
    func skewWindow() async throws {
        let store = FakeStore(session: Fixtures.session(accessExpiresIn: 30))
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let valid = try await manager.validSession()

        #expect(valid?.accessToken == "access-2")
        #expect(await gateway.refreshCalls == 1)
    }

    @Test("sign out clears locally first and still calls the server")
    func signOut() async throws {
        let store = FakeStore(session: Fixtures.session())
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("a", "r") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let confirmed = await manager.signOut()

        #expect(confirmed)
        #expect(await manager.current() == nil)
        #expect(store.clears == 1)
        #expect(await gateway.signOutCalls == 1)
    }

    // MARK: - A 401 from a request that already carried a token

    @Test("a 401 on a token that still looks fresh refreshes it once")
    func unauthorizedRefreshes() async throws {
        // The stored token is 600s from expiry, so nothing here is "expired": the server refused it, and that is what
        // counts. Without this the app signs the admin out every ten minutes.
        let store = FakeStore(session: Fixtures.session())
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-2", "refresh-2") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let refreshed = try await manager.refreshAfterUnauthorized(staleToken: "access-1")

        #expect(refreshed?.accessToken == "access-2")
        #expect(refreshed?.fullName == "منى")
        #expect(await gateway.refreshCalls == 1)
        #expect(store.read()?.accessToken == "access-2")
    }

    @Test("a 401 that arrives after another caller refreshed reuses the new token and calls nothing")
    func unauthorizedAfterAnotherCaller() async throws {
        // Five screens see 401 with the same stale token; the first refresh answers, and the rest must not spend the
        // single-use refresh token again (a second call would revoke the session).
        let store = FakeStore(session: Fixtures.session(access: "access-2", refresh: "refresh-2"))
        let gateway = FakeGateway(refreshAnswer: { Fixtures.tokens("access-3", "refresh-3") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let refreshed = try await manager.refreshAfterUnauthorized(staleToken: "access-1")

        #expect(refreshed?.accessToken == "access-2")
        #expect(await gateway.refreshCalls == 0)
    }

    @Test("a refused refresh after a 401 clears the session and answers nil")
    func unauthorizedRefused() async throws {
        let store = FakeStore(session: Fixtures.session())
        let gateway = FakeGateway(refreshAnswer: { throw AuthFailure.refused(code: "unauthenticated") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        let refreshed = try await manager.refreshAfterUnauthorized(staleToken: "access-1")

        #expect(refreshed == nil)
        #expect(store.clears == 1)
        #expect(await manager.current() == nil)
    }

    @Test("an offline refresh after a 401 keeps the session")
    func unauthorizedTransient() async throws {
        let store = FakeStore(session: Fixtures.session())
        let gateway = FakeGateway(refreshAnswer: { throw AuthFailure.transient(reason: "offline") })
        let manager = SessionManager(store: store, gateway: gateway, now: { Fixtures.base })

        // A refresh that could not reach the server throws: the caller shows "network" and keeps the session, instead
        // of reading the 401 as a dead session and signing the buyer out.
        await #expect(throws: AuthFailure.self) {
            try await manager.refreshAfterUnauthorized(staleToken: "access-1")
        }

        #expect(store.clears == 0)
        #expect(await manager.current() != nil)
    }

    @Test("a failing logout still leaves the device signed out")
    func failingSignOut() async throws {
        let store = FakeStore(session: Fixtures.session())
        let manager = SessionManager(store: store, gateway: OfflineSignOutGateway(), now: { Fixtures.base })

        let confirmed = await manager.signOut()

        #expect(!confirmed)
        #expect(await manager.current() == nil)
        #expect(store.clears == 1)
    }
}

/// A gateway that is offline for every call: signing out must still succeed locally.
private struct OfflineSignOutGateway: AuthGateway {
    func signIn(identifier: String, password: String, device: Device) async throws -> TokenSet {
        throw AuthFailure.transient(reason: "offline")
    }

    func refresh(refreshToken: String, installationId: String) async throws -> TokenSet {
        throw AuthFailure.transient(reason: "offline")
    }

    func signOut(accessToken: String) async throws {
        throw AuthFailure.transient(reason: "offline")
    }
}
