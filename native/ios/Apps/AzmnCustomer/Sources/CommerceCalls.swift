import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the cart, checkout, orders and wallet screens draw

struct CartLineData: Identifiable, Sendable {
    let variantId: UUID
    /// CART-WISHLIST-02: the product behind this line. «نقل للمفضلة» saves by product id, which is what the wishlist
    /// stores; the variant is what the cart removes.
    let productId: UUID
    let title: String
    let variantLabel: String
    let imageUrl: String?
    let quantity: Int
    let lineTotalPiastres: Int
    let issue: String?
    var id: UUID { variantId }
}

struct CartGroupData: Identifiable, Sendable {
    let storeSlug: String
    let storeName: String
    let lines: [CartLineData]
    let shippingFeePiastres: Int?
    let freeShippingApplied: Bool
    /// The delivery window the server quotes for this store, when it quotes one (`checkout_screen.dart:243-247`).
    let etaMinDays: Int?
    let etaMaxDays: Int?
    let totalPiastres: Int
    var id: String { storeSlug }
}

struct CartData: Sendable {
    let groups: [CartGroupData]
    let merchandiseTotalPiastres: Int
    let shippingTotalPiastres: Int
    let discountTotalPiastres: Int
    /// What the platform charges on top of the goods and the delivery (`checkout_screen.dart:136`).
    let buyerFeeTotalPiastres: Int
    let grandTotalPiastres: Int
    let itemCount: Int
    let hasIssues: Bool
    /// False until the quote knows where the order goes: shipping is priced by the place, not by the cart.
    let shippingResolved: Bool
    let canCheckout: Bool
    let couponCode: String?
    let pricingVersionId: UUID?
}

struct AddressData: Identifiable, Sendable {
    let id: UUID
    let label: String?
    let recipientName: String
    let phone: String
    let city: String
    let street: String
    /// Shipping is priced by the governorate's id, so the checkout needs it to reuse an address the buyer already saved
    /// for the same place instead of creating a duplicate.
    let governorateId: Int
}

struct PaymentMethodData: Identifiable, Sendable {
    let code: String
    let nameAr: String
    let nameEn: String
    let instructionsAr: String?
    var id: String { code }
}

struct CheckoutData: Sendable {
    let selectedAddressId: UUID?
    let addresses: [AddressData]
    let cart: CartData
    let methods: [PaymentMethodData]
    let codFeePiastres: Int
    let paymentWindowHours: Int
    /// False on a test-money environment: the checkout says so before the buyer pays, as Flutter does.
    let realMoneyEnabled: Bool
    /// The rights notice the server attaches to every checkout. It is the server's wording, never a local string.
    let mandatoryRightsNoticeAr: String
}

struct OrderSummaryData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let grandTotalPiastres: Int
    let placedAt: Date?
    let itemCount: Int
    /// Up to three, the server's own (`ListOrders` -> `thumbnails`, `maxItems: 3`).
    let thumbnails: [String]
}

/// One store's part of an order: the unit a return, a review or a problem is filed against, and the actions the server
/// says this buyer may take on it right now. The list is the server's answer, never a guess from the order's status.
/// One line of a seller's part of the order, as the buyer reads it back.
struct OrderItemRowData: Identifiable, Sendable {
    let id: UUID
    /// The variant the buyer actually bought: what "order again" sends back to the cart (`orders_screens.dart:577`).
    let variantId: UUID
    let title: String
    let quantity: Int
    let lineTotalPiastres: Int
    let imageUrl: String?
    let productSlug: String?
}

/// A return or a dispute the buyer can open from the order, by its number.
struct OrderLinkRowData: Identifiable, Sendable {
    let id: UUID
    let number: String
}

/// One refund against a seller's part of the order, as the buyer sees it.
struct RefundRowData: Identifiable, Sendable {
    let id: UUID
    let amountPiastres: Int
    let status: String
}

struct BuyerSellerOrderRowData: Identifiable, Sendable {
    let id: UUID
    let number: String
    let status: String
    let storeName: String
    let storeSlug: String
    let allowedActions: [String]
    /// The timestamps the buyer's timeline reads. Nil until the server records the step.
    let shippedAt: Date?
    let deliveredAt: Date?
    let cancelledAt: Date?
    /// Why the store's part was cancelled, when it was.
    let cancelReasonAr: String?
    /// The shipment's own status: `IN_TRANSIT` renames the shipping step.
    let shipmentStatus: String?
    let trackingNumber: String?
    let cancellationPending: Bool
    let openDispute: Bool
    let refunds: [RefundRowData]
    let items: [OrderItemRowData]
    let returns: [OrderLinkRowData]
    let disputes: [OrderLinkRowData]

    func allows(_ action: String) -> Bool { allowedActions.contains(action) }
}

struct OrderData: Sendable {
    let id: UUID
    let number: String
    let status: String
    let placedAt: Date?
    let merchandiseTotalPiastres: Int
    let shippingTotalPiastres: Int
    let discountTotalPiastres: Int
    /// What the buyer paid the platform on top of the goods and the delivery.
    let buyerFeeTotalPiastres: Int
    let grandTotalPiastres: Int
    /// Why the order was cancelled, when it was.
    let cancelReasonAr: String?
    let canCancelUnpaid: Bool
    /// The manual payment behind the order: what is still due and whether a receipt may be uploaded now.
    let payment: PaymentSummaryData?
    /// When the platform confirmed the receipt: the second step of the buyer's timeline.
    let paymentConfirmedAt: Date?
    /// The order split by store, with each store's own allowed actions.
    let sellerOrders: [BuyerSellerOrderRowData]
}

struct WalletActivityData: Identifiable, Sendable {
    let id: String
    /// `PAYMENT`, `REFUND` or `PAYOUT`: which words the entry's status is read in (`wallet_screens.dart:476-491`).
    let kind: String
    let ref: String
    let status: String
    /// The ledger's `createdAt` is `format: date-time`, so the generated client hands back a `Date`.
    let createdAt: Date?
    let amountPiastres: Int
    let inbound: Bool
    /// The server's own method code; the app words it, and an unknown code is shown as sent.
    let method: String?
    /// The transfer reference the buyer typed, when there was one.
    let reference: String?
    /// The payout's destination, or the note the ledger kept.
    let note: String?
    /// Nil when the server did not say, which is a different state from a test entry: the screen says so.
    let isTest: Bool?
    /// What the entry points at, when it points anywhere: `PAYMENT`, `DEAL` or `ORDER` and its id.
    let linkKind: String?
    let linkId: String?
}

struct WalletData: Sendable {
    let availablePiastres: Int
    let pendingPiastres: Int
    let activity: [WalletActivityData]
}

struct GovernorateData: Identifiable, Sendable {
    let id: Int
    let nameAr: String
    let nameEn: String

    /// The name in the language the app speaks now (`AppLanguage`).
    var displayName: String { AppLanguage.pick(nameAr, nameEn) }
}

/// A generated enum case as the word the server uses. The type is never named here, so a spec that adds a case cannot
/// break this file; the comparison is on the uppercased case name, which is the enum value for every enum in this API.
private func enumWord(_ value: Any) -> String {
    String(describing: value).uppercased()
}

// MARK: - The calls

extension GeneratedGateway {
    // MARK: cart

    func cart(governorateId: Int? = nil) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.getCart(query: .init(governorateId: governorateId))
            if case .ok(let ok) = response { return try Self.cart(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// Adds a variant and answers with the server's cart, never a locally patched one: prices, stock and shipping are the
    /// server's to decide.
    @discardableResult
    func addToCart(variantId: UUID, quantity: Int, idempotencyKey: String) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.addCartItem(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(variantId: variantId.apiString, quantity: quantity))
            ))
            if case .ok = response { return try await self.cart() }
            throw Problem.failure(response)
        }
    }

    /// Zero removes the line: the API has no delete, and the Flutter client sends zero for the same reason.
    @discardableResult
    func setCartQuantity(variantId: UUID, quantity: Int) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.setCartItemQuantity(.init(
                path: .init(variantId: variantId.apiString),
                body: .json(.init(quantity: quantity))
            ))
            if case .ok = response { return try await self.cart() }
            throw Problem.failure(response)
        }
    }

    func setCoupon(code: String) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.setCartCoupon(.init(body: .json(.init(code: code))))
            if case .ok(let ok) = response { return try Self.cart(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    func clearCoupon(idempotencyKey: String) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.clearCartCoupon(.init(headers: .init(Idempotency_hyphen_Key: idempotencyKey)))
            if case .ok(let ok) = response { return try Self.cart(try ok.body.json) }
            throw Problem.failure(response)
        }
    }

    /// The whole cart in one request: every line and the coupon. The server answers `Ok`, so the cart is read again
    /// rather than guessed empty.
    @discardableResult
    func clearCart(idempotencyKey: String) async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.clearCart(.init(headers: .init(Idempotency_hyphen_Key: idempotencyKey)))
            if case .ok = response { return try await self.cart() }
            throw Problem.failure(response)
        }
    }

    /// After a price change the server refuses to price the cart until the buyer says they saw it.
    @discardableResult
    func acknowledgeCartPrices() async throws -> CartData {
        try await Problem.guarded {
            let response = try await client.acknowledgeCartPrices(.init())
            if case .ok = response { return try await self.cart() }
            throw Problem.failure(response)
        }
    }

    // MARK: checkout

    /// The quote is keyed by where the order goes: a saved address, or a governorate alone, so the shipping is priced
    /// before the buyer types a name or a phone number (`checkout_screen.dart:22-24`).
    func checkout(addressId: UUID? = nil, governorateId: Int? = nil) async throws -> CheckoutData {
        try await Problem.guarded {
            let response = try await client.getCheckout(query: .init(addressId: addressId?.apiString, governorateId: governorateId))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return CheckoutData(
                    selectedAddressId: try body.selectedAddressId.map(parsedId),
                    addresses: try body.addresses.map {
                        AddressData(id: try parsedId($0.id), label: $0.label, recipientName: $0.recipientName, phone: $0.phone, city: $0.city, street: $0.street, governorateId: $0.governorateId)
                    },
                    cart: try Self.cart(body.cart),
                    methods: body.paymentMethods.map {
                        PaymentMethodData(code: enumWord($0.code), nameAr: $0.nameAr, nameEn: $0.nameEn, instructionsAr: $0.instructionsAr)
                    },
                    codFeePiastres: body.codFeePiastres,
                    paymentWindowHours: body.paymentWindowHours,
                    realMoneyEnabled: body.realMoneyEnabled,
                    mandatoryRightsNoticeAr: body.mandatoryRightsNoticeAr
                )
            }
            throw Problem.failure(response)
        }
    }

    /// Places the order at the total the buyer saw. A price move between the screen and the tap makes the server refuse,
    /// which is the point of `expectedTotalPiastres`.
    func placeOrder(
        addressId: UUID,
        paymentMethod: String,
        checkoutKey: String,
        expectedTotalPiastres: Int,
        pricingVersionId: UUID?,
        couponCode: String?
    ) async throws -> UUID {
        try await Problem.guarded {
            // The enum is built through the parameter's own type, so the generated name of the payload type is never
            // written here: a spec change renames the type, not this call.
            let response = try await client.placeOrder(.init(body: .json(.init(
                addressId: addressId.apiString,
                paymentMethod: .init(rawValue: paymentMethod) ?? .init(rawValue: "COD")!,
                checkoutKey: checkoutKey,
                expectedTotalPiastres: expectedTotalPiastres,
                expectedPricingVersionId: pricingVersionId?.apiString,
                couponCode: couponCode
            ))))
            if case .created(let created) = response { return try parsedId(created.body.json.orderId) }
            throw Problem.failure(response)
        }
    }

    // MARK: orders

    /// The receipt the buyer asked for (`orders_screens.dart:142-153`): the orders route answers with the id of the
    /// file it keeps, and the bytes come from the files route - the same two calls Flutter makes
    /// (`mobile_client.dart:195-198`). Nothing is written to disk here; the screen shares the bytes.
    func orderReceipt(id: UUID) async throws -> Data {
        try await Problem.guarded {
            let receipt = try await client.getOrderReceipt(path: .init(orderId: id.apiString))
            guard case .ok(let ok) = receipt else { throw Problem.failure(receipt) }
            let file = try await client.getFile(path: .init(fileId: ok.body.json.fileId))
            guard case .ok(let okFile) = file else { throw Problem.failure(file) }
            var data = Data()
            for try await chunk in try okFile.body.binary {
                data.append(contentsOf: chunk)
            }
            return data
        }
    }

    func orders(page: Int) async throws -> [OrderSummaryData] {
        try await Problem.guarded {
            let response = try await client.listOrders(query: .init(page: page))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    OrderSummaryData(
                        id: try parsedId($0.id),
                        number: $0.number,
                        status: $0.status,
                        grandTotalPiastres: $0.grandTotalPiastres,
                        placedAt: $0.placedAt,
                        itemCount: $0.itemCount,
                        thumbnails: $0.thumbnails
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func order(id: UUID) async throws -> OrderData {
        try await Problem.guarded {
            let response = try await client.getOrder(path: .init(orderId: id.apiString))
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return OrderData(
                    id: try parsedId(body.id),
                    number: body.number,
                    status: body.status,
                    placedAt: body.placedAt,
                    merchandiseTotalPiastres: body.merchandiseTotalPiastres,
                    shippingTotalPiastres: body.shippingTotalPiastres,
                    discountTotalPiastres: body.discountTotalPiastres,
                    buyerFeeTotalPiastres: body.buyerFeeTotalPiastres,
                    grandTotalPiastres: body.grandTotalPiastres,
                    cancelReasonAr: body.cancelReasonAr,
                    canCancelUnpaid: body.allowedActions.contains { enumWord($0).contains("CANCEL_UNPAID") },
                    payment: try body.payment.map { payment in
                        PaymentSummaryData(
                            id: try parsedId(payment.id),
                            status: payment.status,
                            amountDuePiastres: payment.amountDuePiastres,
                            dueAt: payment.dueAt,
                            isTest: payment.isTest,
                            canSubmitProof: payment.allowedActions.contains {
                                enumWord($0).contains("SUBMIT_PROOF")
                            }
                        )
                    },
                    paymentConfirmedAt: body.payment?.confirmedAt,
                    sellerOrders: try body.sellerOrders.map { row in
                        BuyerSellerOrderRowData(
                            id: try parsedId(row.id),
                            number: row.number,
                            status: row.status,
                            storeName: row.store.name,
                            storeSlug: row.store.slug,
                            allowedActions: row.allowedActions.map { enumWord($0) },
                            shippedAt: row.shippedAt,
                            deliveredAt: row.deliveredAt,
                            cancelledAt: row.cancelledAt,
                            cancelReasonAr: row.cancelReasonAr,
                            shipmentStatus: row.shipment?.status,
                            trackingNumber: row.shipment?.trackingNumber,
                            cancellationPending: row.cancellationPending,
                            openDispute: row.openDispute,
                            refunds: try row.refunds.map { refund in
                                RefundRowData(
                                    id: try parsedId(refund.id),
                                    amountPiastres: refund.amountPiastres,
                                    status: refund.status
                                )
                            },
                            items: try row.items.map { item in
                                OrderItemRowData(
                                    id: try parsedId(item.id),
                                    variantId: try parsedId(item.variantId),
                                    title: item.title,
                                    quantity: item.quantity,
                                    lineTotalPiastres: item.lineTotalPiastres,
                                    imageUrl: item.imageUrl,
                                    productSlug: item.productSlug
                                )
                            },
                            returns: try row.returns.map { entry in
                                OrderLinkRowData(id: try parsedId(entry.id), number: String(entry.number))
                            },
                            disputes: try row.disputes.map { entry in
                                OrderLinkRowData(id: try parsedId(entry.id), number: String(entry.number))
                            }
                        )
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    func cancelUnpaidOrder(id: UUID, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.cancelUnpaidOrder(.init(
                path: .init(orderId: id.apiString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    // MARK: wallet

    func wallet() async throws -> WalletData {
        try await Problem.guarded {
            let response = try await client.getWallet(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                // The dated ledger is its own operation: `getWallet.items` carries the balances' sources (source, kind,
                // entityId, bucket), not the rows the screen draws (id, status, direction, createdAt), so it cannot feed
                // them. The balances stay from getWallet; the activity is the same paged list the activity screen reads.
                let activity = try await self.walletActivity()
                return WalletData(
                    availablePiastres: body.balances.availablePiastres,
                    pendingPiastres: body.balances.pendingPiastres,
                    activity: activity
                )
            }
            throw Problem.failure(response)
        }
    }

    // MARK: addresses and governorates

    /// The 27 governorates. Public, because shipping is priced by id and the address form has to show the names.
    func governorates(installationId: String) async throws -> [GovernorateData] {
        try await Problem.guarded {
            let response = try await client.listGovernorates(.init(headers: .init(X_hyphen_EDMN_hyphen_Installation: installationId)))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map { GovernorateData(id: $0.id, nameAr: $0.nameAr, nameEn: $0.nameEn) }
            }
            throw Problem.failure(response)
        }
    }

    /// Creates a delivery address and answers with its id, so checkout can select the address the buyer just typed.
    func createAddress(
        recipientName: String,
        phone: String,
        governorateId: Int,
        city: String,
        street: String,
        label: String?,
        district: String?,
        building: String,
        floor: String?,
        apartment: String?,
        landmark: String?,
        isDefault: Bool, idempotencyKey: String
    ) async throws -> UUID {
        try await Problem.guarded {
            let response = try await client.createAddress(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(
                    label: label,
                    recipientName: recipientName,
                    phone: phone,
                    governorateId: governorateId,
                    city: city,
                    district: district,
                    street: street,
                    building: building,
                    floor: floor,
                    apartment: apartment,
                    landmark: landmark,
                    location: nil,
                    isDefault: isDefault
                ))
            ))
            if case .created(let created) = response { return try parsedId(created.body.json.id) }
            throw Problem.failure(response)
        }
    }

    // MARK: mapping

    private static func cart(_ body: Components.Schemas.Cart) throws -> CartData {
        CartData(
            groups: try body.groups.map { group in
                CartGroupData(
                    storeSlug: group.store.slug,
                    storeName: group.store.name,
                    lines: try group.lines.map { line in
                        CartLineData(
                            variantId: try parsedId(line.variantId),
                            productId: try parsedId(line.productId),
                            title: line.title,
                            variantLabel: line.variantLabel,
                            imageUrl: line.imageUrl,
                            quantity: line.quantity,
                            lineTotalPiastres: line.lineTotalPiastres,
                            issue: line.issues.first.map { enumWord($0) }
                        )
                    },
                    shippingFeePiastres: group.shippingFeePiastres,
                    freeShippingApplied: group.freeShippingApplied,
                    etaMinDays: group.etaMinDays,
                    etaMaxDays: group.etaMaxDays,
                    totalPiastres: group.totalPiastres
                )
            },
            merchandiseTotalPiastres: body.merchandiseTotalPiastres,
            shippingTotalPiastres: body.shippingTotalPiastres,
            discountTotalPiastres: body.discountTotalPiastres,
            buyerFeeTotalPiastres: body.buyerFeeTotalPiastres,
            grandTotalPiastres: body.grandTotalPiastres,
            itemCount: body.itemCount,
            hasIssues: body.hasIssues,
            shippingResolved: body.shippingResolved,
            canCheckout: body.canCheckout,
            couponCode: body.coupon?.code,
            pricingVersionId: body.pricingVersionId.flatMap(UUID.init(uuidString:))
        )
    }
}
