import AzmnAdminKit
import Foundation

/**
 `GET /api/v1/app/config` over the app's own pinned session, so the certificate pinning is the one every other call uses.

 The operation is public (`security: []` in `openapi/mobile.v1.json`), so no bearer is sent and a launch without a session
 changes nothing. A short timeout keeps a slow socket from holding the gate open, and any failure answers nil: the app then
 runs unblocked instead of locking an admin out.
 */
struct AdminConfigClient: AdminConfigSource {
    let baseURL: URL
    let session: URLSession

    func load() async -> AdminAppConfig? {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/app/config"))
        request.timeoutInterval = 5
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return AdminAppConfig(json: data)
        } catch {
            return nil
        }
    }
}
