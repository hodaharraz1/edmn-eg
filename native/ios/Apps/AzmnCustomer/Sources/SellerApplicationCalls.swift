import AzmnAPIMobile
import AzmnSessionKit
import Foundation
import OpenAPIRuntime

// MARK: - The shapes the application screens draw

struct SellerChecklistItemData: Identifiable, Sendable {
    let key: String
    let label: String
    let ok: Bool
    var id: String { key }
}

struct IdentityData: Sendable {
    let status: String
    let legalName: String?
    let last4: String?
    let hasFront: Bool
    let hasBack: Bool
    let reason: String?
}

/// The application as the server holds it. `editable` is the server's word on whether a form may still be filled, and
/// the checklist is its own list of what is still missing.
struct SellerApplicationData: Sendable {
    let status: String
    let type: String
    let statusReason: String?
    let editable: Bool
    let legalName: String?
    let mobile: String?
    let email: String?
    let addressLine: String?
    let city: String?
    let governorateId: Int?
    let businessLegalName: String?
    let businessAddress: String?
    let authorizedRepresentative: String?
    let storeName: String?
    let storeReturnAddress: String?
    let storeDescription: String?
    let storeSupportPhone: String?
    let checklist: [SellerChecklistItemData]
    let identity: IdentityData?
}

struct SellerIdentityDraft: Sendable {
    let type: String
    let legalName: String
    let nationalId: String
    let mobile: String
    let email: String
    let addressLine: String
    let city: String
    let governorateId: Int
}

struct SellerBusinessDraft: Sendable {
    let businessLegalName: String
    let businessAddress: String
    let authorizedRepresentative: String
    let commercialRegistrationNo: String
    let taxRegistrationNo: String
}

// MARK: - The calls

extension GeneratedGateway {
    func sellerApplication() async throws -> SellerApplicationData? {
        try await Problem.guarded {
            let response = try await client.getSellerApplication(.init())
            if case .ok(let ok) = response {
                return Self.application(try ok.body.json)
            }
            throw Problem.failure(response)
        }
    }

    /// The first call of the flow: individual or business. The server answers with the application it just opened.
    func startSellerApplication(type: String) async throws -> SellerApplicationData {
        try await Problem.guarded {
            let response = try await client.startSellerApplication(.init(body: .json(.init(
                _type: .init(rawValue: type) ?? .init(rawValue: "INDIVIDUAL")!
            ))))
            if case .ok(let ok) = response {
                guard let data = Self.application(try ok.body.json) else {
                    throw AuthFailure.refused(code: "not_found")
                }
                return data
            }
            throw Problem.failure(response)
        }
    }

    func saveSellerApplicationIdentity(_ draft: SellerIdentityDraft) async throws -> SellerApplicationData {
        try await Problem.guarded {
            let response = try await client.saveSellerApplicationIdentity(.init(body: .json(.init(
                _type: .init(rawValue: draft.type) ?? .init(rawValue: "INDIVIDUAL")!,
                legalName: draft.legalName,
                nationalId: draft.nationalId,
                mobile: draft.mobile,
                email: draft.email,
                addressLine: draft.addressLine,
                city: draft.city,
                governorateId: draft.governorateId
            ))))
            if case .ok(let ok) = response {
                guard let data = Self.application(try ok.body.json) else {
                    throw AuthFailure.refused(code: "not_found")
                }
                return data
            }
            throw Problem.failure(response)
        }
    }

    func saveSellerApplicationBusiness(_ draft: SellerBusinessDraft) async throws -> SellerApplicationData {
        try await Problem.guarded {
            let response = try await client.saveSellerApplicationBusiness(.init(body: .json(.init(
                businessLegalName: draft.businessLegalName,
                commercialRegistrationNo: draft.commercialRegistrationNo,
                taxRegistrationNo: draft.taxRegistrationNo,
                businessAddress: draft.businessAddress,
                authorizedRepresentative: draft.authorizedRepresentative
            ))))
            if case .ok(let ok) = response {
                guard let data = Self.application(try ok.body.json) else {
                    throw AuthFailure.refused(code: "not_found")
                }
                return data
            }
            throw Problem.failure(response)
        }
    }

    /// The store step. The logo file stays nil - the picker is not in this package, and the logo is optional.
    func saveSellerApplicationStore(
        name: String,
        returnAddress: String,
        returnGovernorateId: Int,
        description: String?,
        supportPhone: String?, idempotencyKey: String
    ) async throws -> SellerApplicationData {
        try await Problem.guarded {
            var parts: [Operations.saveSellerApplicationStore.Input.Body.multipartFormPayload] = [
                .name(.init(payload: .init(body: HTTPBody(name)))),
                .returnAddress(.init(payload: .init(body: HTTPBody(returnAddress)))),
                .returnGovernorateId(.init(payload: .init(body: HTTPBody(String(returnGovernorateId))))),
            ]
            if let description {
                parts.append(.description(.init(payload: .init(body: HTTPBody(description)))))
            }
            if let supportPhone {
                parts.append(.supportPhone(.init(payload: .init(body: HTTPBody(supportPhone)))))
            }
            let response = try await client.saveSellerApplicationStore(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok(let ok) = response {
                guard let data = Self.application(try ok.body.json) else {
                    throw AuthFailure.refused(code: "not_found")
                }
                return data
            }
            throw Problem.failure(response)
        }
    }

    /// The agreement is the seller's own tick, so it is sent as the flag it is.
    func submitSellerApplication(idempotencyKey: String) async throws -> SellerApplicationData {
        try await Problem.guarded {
            let response = try await client.submitSellerApplication(.init(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(acceptAgreement: true))
            ))
            if case .ok(let ok) = response {
                guard let data = Self.application(try ok.body.json) else {
                    throw AuthFailure.refused(code: "not_found")
                }
                return data
            }
            throw Problem.failure(response)
        }
    }

    /// The identity document the store needs before money moves. Read only here: the photos are an upload.
    func myIdentity() async throws -> IdentityData {
        try await Problem.guarded {
            let response = try await client.getMyIdentity(.init())
            if case .ok(let ok) = response {
                let body = try ok.body.json
                return IdentityData(
                    status: body.status,
                    legalName: body.legalName,
                    last4: body.last4,
                    hasFront: body.hasFront,
                    hasBack: body.hasBack,
                    reason: body.reason
                )
            }
            throw Problem.failure(response)
        }
    }

    /// The National ID for staff review (Flutter's `submitIdentity`, `seller_setup_screens.dart:118-125`): the legal name,
    /// the 14-digit number and both photos. One idempotency key per form, so a retry after a lost answer does not file it
    /// twice. The server answers with the new status, read again by the screen.
    func submitIdentity(legalName: String, nationalId: String, front: PickedFile?, back: PickedFile?, key: String) async throws {
        try await Problem.guarded {
            var parts: [Operations.submitMyIdentity.Input.Body.multipartFormPayload] = [
                .legalName(.init(payload: .init(body: HTTPBody(legalName)))),
                .nationalId(.init(payload: .init(body: HTTPBody(nationalId)))),
            ]
            if let front {
                parts.append(.front(.init(payload: .init(body: HTTPBody(front.bytes)), filename: front.name)))
            }
            if let back {
                parts.append(.back(.init(payload: .init(body: HTTPBody(back.bytes)), filename: back.name)))
            }
            let response = try await client.submitMyIdentity(.init(
                headers: .init(Idempotency_hyphen_Key: key),
                body: .multipartForm(MultipartBody(parts))
            ))
            if case .ok = response { return }
            throw Problem.failure(response)
        }
    }

    private static func application(_ body: Components.Schemas.SellerApplication) -> SellerApplicationData? {
        guard let seller = body.seller else { return nil }
        return SellerApplicationData(
            status: seller.status,
            type: seller._type,
            statusReason: seller.statusReason,
            editable: seller.editable,
            legalName: seller.legalName,
            mobile: seller.mobile,
            email: seller.email,
            addressLine: seller.addressLine,
            city: seller.city,
            governorateId: seller.governorateId,
            businessLegalName: seller.businessLegalName,
            businessAddress: seller.businessAddress,
            authorizedRepresentative: seller.authorizedRepresentative,
            storeName: seller.store?.name,
            storeReturnAddress: seller.store?.returnAddress,
            storeDescription: seller.store?.description,
            storeSupportPhone: seller.store?.supportPhone,
            checklist: body.checklist.map {
                SellerChecklistItemData(key: $0.key, label: $0.label, ok: $0.ok)
            },
            identity: IdentityData(
                status: body.identity.status,
                legalName: body.identity.legalName,
                last4: body.identity.last4,
                hasFront: body.identity.hasFront,
                hasBack: body.identity.hasBack,
                reason: body.identity.reason
            )
        )
    }
}
