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
    func add(variantId: UUID) async -> Bool {
        await write { try await self.gateway.addToCart(variantId: variantId, quantity: 1) }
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
        await write { try await self.gateway.clearCoupon() }
    }

    /// The whole cart in one request: every line and the coupon.
    @discardableResult
    func clearCart() async -> Bool {
        await write { try await self.gateway.clearCart() }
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
}

/// The address the form just created, so checkout opens with it selected once the form closes. The checkout screen leaves
/// the hierarchy while the form is open, so its own state is gone when it comes back.
@MainActor
enum AddressHandoff {
    static var createdId: UUID?
}
