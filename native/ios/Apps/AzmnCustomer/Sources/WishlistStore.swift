import AzmnCore
import AzmnSessionKit
import Combine
import Foundation

/// The saved products the whole app shares: the product page toggles one, the wishlist screen lists them. The server is
/// the only source of truth, so every write replaces the set with the server's answer instead of patching a local copy,
/// and a heart never claims a save the server refused.
///
/// A failure is a code, never a sentence: the screen picks its own string.
@MainActor
final class WishlistStore: ObservableObject {
    @Published private(set) var ids: Set<String> = []
    @Published private(set) var errorCode: String?

    private let gateway: GeneratedGateway

    /// One key per product, kept per target: a retry of one save never rides under another product's key.
    private var intents: [String: IdempotencyIntent] = [:]
    /// A second tap while the first is in flight is ignored, as the Flutter notifier does.
    private var inFlight: Set<String> = []

    init(gateway: GeneratedGateway) {
        self.gateway = gateway
    }

    func isSaved(_ productId: UUID) -> Bool {
        ids.contains(productId.uuidString)
    }

    /// Read when a session appears: signed out there is no list, and an empty set is the right answer.
    func refresh() async {
        errorCode = nil
        do {
            let items = try await gateway.wishlist()
            ids = Set(items.map(\.id))
        } catch let failure as AuthFailure {
            errorCode = AppModel.problemCode(failure)
        } catch {
            errorCode = "network"
        }
    }

    func reset() {
        ids = []
        errorCode = nil
        intents = [:]
        inFlight = []
    }

    /// Adds without toggling, for the cart's «نقل للمفضلة»: a product that is already saved must stay saved, and the
    /// server's PUT is idempotent, so this can never remove anything. Answers whether the product is saved now.
    @discardableResult
    func add(productId: UUID) async -> Bool {
        let target = productId.uuidString
        if ids.contains(target) { return true }
        guard !inFlight.contains(target) else { return false }
        let intent = intents["add:\(target)"] ?? IdempotencyIntent()
        intents["add:\(target)"] = intent
        inFlight.insert(target)
        defer { inFlight.remove(target) }
        errorCode = nil
        do {
            let items = try await gateway.addWishlistItem(productId, idempotencyKey: intent.key)
            intent.onSuccess()
            ids = Set(items.map(\.id))
            return true
        } catch let failure as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(failure))
            errorCode = AppModel.problemCode(failure)
            return false
        } catch {
            intent.onFailure(code: nil)
            errorCode = "network"
            return false
        }
    }

    /// Saves or removes the product and answers the state it now has, or nil when the tap was ignored or refused.
    @discardableResult
    func toggle(productId: UUID) async -> Bool? {
        let target = productId.uuidString
        guard !inFlight.contains(target) else { return nil }
        let saved = ids.contains(target)
        let intent = intents[target] ?? IdempotencyIntent()
        intents[target] = intent
        inFlight.insert(target)
        defer { inFlight.remove(target) }
        errorCode = nil
        do {
            let items = saved
                ? try await gateway.removeWishlistItem(productId, idempotencyKey: intent.key)
                : try await gateway.addWishlistItem(productId, idempotencyKey: intent.key)
            intent.onSuccess()
            ids = Set(items.map(\.id))
            return !saved
        } catch let failure as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(failure))
            errorCode = AppModel.problemCode(failure)
            return nil
        } catch {
            intent.onFailure(code: nil)
            errorCode = "network"
            return nil
        }
    }
}
