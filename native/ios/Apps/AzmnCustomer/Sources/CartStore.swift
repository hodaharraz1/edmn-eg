import AzmnCore
import AzmnSessionKit
import Combine
import Foundation

/// The cart the whole app shares: the product page adds to it, the cart tab draws it, checkout reads it. The server is the
/// only source of truth (prices, stock, shipping), so every write replaces the cart with the server's answer instead of
/// patching a local copy.
///
/// A failure is a code, never a sentence: the screen picks its own string.
@MainActor
final class CartStore: ObservableObject {
    @Published private(set) var cart: CartData?
    @Published private(set) var loading = false
    @Published private(set) var errorCode: String?

    private let gateway: GeneratedGateway

    /// One key per cart operation, kept per target: a retry of one add never rides under another add's key.
    private var intents: [String: IdempotencyIntent] = [:]

    private func intent(_ name: String) -> IdempotencyIntent {
        if let existing = intents[name] { return existing }
        let made = IdempotencyIntent()
        intents[name] = made
        return made
    }

    init(gateway: GeneratedGateway) {
        self.gateway = gateway
    }

    func refresh() async {
        loading = true
        errorCode = nil
        do {
            cart = try await gateway.cart()
        } catch let failure as AuthFailure {
            errorCode = AppModel.problemCode(failure)
        } catch {
            errorCode = "network"
        }
        loading = false
    }

    @discardableResult
    func add(variantId: UUID, quantity: Int = 1) async -> Bool {
        await write("cart.add:\(variantId.uuidString)") { key in
            try await self.gateway.addToCart(variantId: variantId, quantity: quantity, idempotencyKey: key)
        }
    }

    @discardableResult
    func setQuantity(variantId: UUID, quantity: Int) async -> Bool {
        await write { try await self.gateway.setCartQuantity(variantId: variantId, quantity: quantity) }
    }

    @discardableResult
    func remove(variantId: UUID) async -> Bool {
        await setQuantity(variantId: variantId, quantity: 0)
    }

    @discardableResult
    func applyCoupon(_ code: String) async -> Bool {
        await write { try await self.gateway.setCoupon(code: code) }
    }

    @discardableResult
    func removeCoupon() async -> Bool {
        await write("cart.coupon.clear") { key in
            try await self.gateway.clearCoupon(idempotencyKey: key)
        }
    }

    /// The whole cart in one request: every line and the coupon.
    @discardableResult
    func clearCart() async -> Bool {
        await write("cart.clear") { key in
            try await self.gateway.clearCart(idempotencyKey: key)
        }
    }

    /// After a price change the server refuses to price the cart until the buyer says they saw it.
    @discardableResult
    func acknowledgePrices() async -> Bool {
        await write { try await self.gateway.acknowledgeCartPrices() }
    }

    func reset() {
        cart = nil
        errorCode = nil
    }

    private func write(_ block: () async throws -> CartData) async -> Bool {
        errorCode = nil
        do {
            cart = try await block()
            return true
        } catch let failure as AuthFailure {
            errorCode = AppModel.problemCode(failure)
            return false
        } catch {
            errorCode = "network"
            return false
        }
    }

    /// The same write for the calls that carry an `Idempotency-Key`: the key belongs to the target and is renewed on the server's word.
    @discardableResult
    private func write(_ name: String, _ block: (String) async throws -> CartData) async -> Bool {
        let intent = intent(name)
        errorCode = nil
        do {
            cart = try await block(intent.key)
            intent.onSuccess()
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
}

/// The address the form just created, so checkout opens with it selected once the form closes. The checkout screen leaves
/// the hierarchy while the form is open, so its own state is gone when it comes back.
@MainActor
enum AddressHandoff {
    static var createdId: UUID?
}
