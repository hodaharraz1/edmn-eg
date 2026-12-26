import AzmnAPIMobile
import AzmnSessionKit
import Foundation

// MARK: - The shapes the account screens draw

struct WishItemData: Identifiable, Sendable {
    let id: String
    let slug: String
    let titleAr: String
    let minPricePiastres: Int?
    /// CART-WISHLIST-02: the row's «أضف للسلة» decides from these, the same three fields the product card uses: a
    /// product with one variant that is in stock goes straight to the cart, anything else opens the product page.
    let defaultVariantId: UUID?
    let variantCount: Int
    let inStock: Bool
    let imageUrl: String?
}

struct AccountAddressData: Identifiable, Sendable {
    let id: String
    let label: String
    let recipientName: String
    let phone: String
    let line: String
    let isDefault: Bool
    /// The fields the edit form puts back in the boxes. `label` above falls back to the recipient's name for display,
    /// so the raw one is kept apart: an address saved without a label must not gain one on the way back.
    let rawLabel: String
    let governorateId: Int
    let city: String
    /// The street line on its own. `line` above joins it with the rest for display, and the edit form needs the part
    /// back in its own box.
    let street: String
    let district: String
    let building: String
    let floor: String
    let apartment: String
    let landmark: String
}

struct BlockedTargetData: Identifiable, Sendable {
    let id: String
    let kind: String
    let targetId: String
    let name: String
}

struct DeviceSessionData: Identifiable, Sendable {
    let id: String
    let name: String
    let lastSeenAt: Date
    let current: Bool
}

struct DeletionBlockerData: Identifiable, Sendable {
    let id: String
    let label: String
    let count: Int
}

/// The deletion request the server holds, or nil when there is none. Nothing is deleted from the app: the request is
/// recorded and a person finishes it.
struct DeletionRequestData: Sendable {
    let status: String
    let createdAt: Date?
    let blockers: [DeletionBlockerData]
}

// MARK: - The calls

extension GeneratedGateway {
    func wishlist() async throws -> [WishItemData] {
        try await Problem.guarded {
            let response = try await client.getWishlist(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    WishItemData(
                        id: $0.id,
                        slug: $0.slug,
                        titleAr: $0.titleAr,
                        minPricePiastres: $0.minPricePiastres,
                        defaultVariantId: $0.defaultVariantId.flatMap { UUID(uuidString: $0) },
                        variantCount: $0.variantCount,
                        inStock: $0.inStock,
                        imageUrl: $0.imageUrl
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// The heart's undo. The server answers with the list as it stands, so the row disappears on the server's word.
    func removeWishlistItem(_ productId: UUID, idempotencyKey: String) async throws -> [WishItemData] {
        try await Problem.guarded {
            let response = try await client.removeWishlistItem(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    WishItemData(
                        id: $0.id,
                        slug: $0.slug,
                        titleAr: $0.titleAr,
                        minPricePiastres: $0.minPricePiastres,
                        defaultVariantId: $0.defaultVariantId.flatMap { UUID(uuidString: $0) },
                        variantCount: $0.variantCount,
                        inStock: $0.inStock,
                        imageUrl: $0.imageUrl
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// The heart's save. The server answers with the list as it stands, so the row appears on the server's word and a
    /// refused save never shows as saved.
    func addWishlistItem(_ productId: UUID, idempotencyKey: String) async throws -> [WishItemData] {
        try await Problem.guarded {
            let response = try await client.addWishlistItem(.init(
                path: .init(productId: productId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    WishItemData(
                        id: $0.id,
                        slug: $0.slug,
                        titleAr: $0.titleAr,
                        minPricePiastres: $0.minPricePiastres,
                        defaultVariantId: $0.defaultVariantId.flatMap { UUID(uuidString: $0) },
                        variantCount: $0.variantCount,
                        inStock: $0.inStock,
                        imageUrl: $0.imageUrl
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func addresses() async throws -> [AccountAddressData] {
        try await Problem.guarded {
            let response = try await client.listAddresses(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map { address in
                    AccountAddressData(
                        id: address.id,
                        label: address.label ?? address.recipientName,
                        recipientName: address.recipientName,
                        phone: address.phone,
                        line: [address.street, address.building, address.district, address.city]
                            .compactMap { $0 }
                            .filter { !$0.isEmpty }
                            .joined(separator: ", "),
                        isDefault: address.isDefault,
                        rawLabel: address.label ?? "",
                        governorateId: address.governorateId,
                        city: address.city,
                        street: address.street,
                        district: address.district ?? "",
                        building: address.building ?? "",
                        floor: address.floor ?? "",
                        apartment: address.apartment ?? "",
                        landmark: address.landmark ?? ""
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// Edits a saved address. The server answers with the address id and nothing else, so the screen reloads the list
    /// rather than trusting a local copy. The route carries no `Idempotency-Key`: it is a PUT on one address id, so a
    /// repeated save sets the same address to the same values instead of creating a second one.
    func updateAddress(
        _ addressId: UUID,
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
        isDefault: Bool
    ) async throws {
        try await Problem.guarded {
            let response = try await client.updateAddress(.init(
                path: .init(addressId: addressId.uuidString),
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
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func deleteAddress(_ addressId: UUID, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.deleteAddress(.init(
                path: .init(addressId: addressId.uuidString),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func blocks() async throws -> [BlockedTargetData] {
        try await Problem.guarded {
            let response = try await client.getMyBlocks(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map { block in
                    BlockedTargetData(
                        id: block.id,
                        kind: String(describing: block._type).uppercased(),
                        targetId: block.targetId,
                        name: block.name
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    /// Unblocking needs the target's own kind as well as its id, because a store and a person can carry the same id.
    func removeBlock(kind: String, targetId: UUID, idempotencyKey: String) async throws -> [BlockedTargetData] {
        try await Problem.guarded {
            let response = try await client.removeBlock(.init(
                path: .init(
                    targetType: kind.uppercased() == "SELLER" ? .SELLER : .USER,
                    targetId: targetId.uuidString
                ),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok(let ok) = response {
                return try ok.body.json.items.map { block in
                    BlockedTargetData(
                        id: block.id,
                        kind: String(describing: block._type).uppercased(),
                        targetId: block.targetId,
                        name: block.name
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func sessions() async throws -> [DeviceSessionData] {
        try await Problem.guarded {
            let response = try await client.listMySessions(.init())
            if case .ok(let ok) = response {
                return try ok.body.json.items.map {
                    DeviceSessionData(
                        id: $0.id,
                        name: $0.device?.name ?? $0.device?.platform ?? $0.userAgent ?? $0.id,
                        lastSeenAt: $0.lastSeenAt,
                        current: $0.current
                    )
                }
            }
            throw Problem.failure(response)
        }
    }

    func revokeSession(_ sessionId: String, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.revokeMySession(.init(
                path: .init(sessionId: sessionId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func revokeOtherSessions(idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.revokeMyOtherSessions(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func deletionRequest() async throws -> DeletionRequestData? {
        try await Problem.guarded {
            let response = try await client.getAccountDeletionRequest(.init())
            if case .ok(let ok) = response {
                guard let request = try ok.body.json.request else { return nil }
                return DeletionRequestData(
                    status: String(describing: request.status).uppercased(),
                    createdAt: request.createdAt,
                    blockers: request.blockers.map {
                        DeletionBlockerData(id: $0.code, label: $0.label, count: $0.count)
                    }
                )
            }
            throw Problem.failure(response)
        }
    }

    func requestDeletion(reason: String?, idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.requestAccountDeletion(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(reason: reason))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    func cancelDeletion(idempotencyKey: String) async throws {
        try await Problem.guarded {
            let response = try await client.cancelAccountDeletionRequest(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }
}
