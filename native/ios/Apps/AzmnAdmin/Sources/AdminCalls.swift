import AzmnAdminKit
import AzmnAPIAdmin
import Foundation
import OpenAPIRuntime

/**
 The screen half of the admin gateway: every operation the app uses, wrapped once over the generated client.

 Shape of every method, the customer app's rule:
 - the call goes through `client.<operationId>(...)` with the operation's own `Input` initialisers;
 - no generated payload type is named: `ok.body.json` is inferred and immediately re-encoded into the app's own plain
   structs, so a generator rename cannot reach a view and this file keeps compiling;
 - the non-success case is `default:` and goes through AdminProblem, which reads the case name from
   String(describing: response) - a status added to the spec cannot break compilation here.

 The wire structs below mirror the JSON the spec declares. They are the only place a server field name appears.
 */
struct AdminCalls: Sendable {
    let client: Client

    private static let decoder = AdminJSON.decoder
    private static let encoder = AdminJSON.encoder

    private func decode<T: Decodable>(_ type: T.Type, from payload: some Encodable) throws -> T {
        let data = try Self.encoder.encode(payload)
        return try Self.decoder.decode(type, from: data)
    }

    /// The generated query parameters are enums, so a screen's tab or range string is translated here, once per call.
    private static func queryValue<T: RawRepresentable>(_ raw: String, as type: T.Type) throws -> T where T.RawValue == String {
        guard let value = T(rawValue: raw) else { throw AdminFailure("bad_query") }
        return value
    }

    /// An optional filter the app does not recognise means "no filter", which is the whole queue: better a full list than
    /// an error screen on a tab the spec has since renamed.
    private static func optionalQueryValue<T: RawRepresentable>(_ raw: String?, as type: T.Type) -> T? where T.RawValue == String {
        guard let raw else { return nil }
        return T(rawValue: raw)
    }

    // MARK: - Dashboard

    func dashboard(range: String) async throws -> Dashboard {
        try await AdminProblem.guardCall {
            let response = try await client.adminGetDashboard(query: .init(range: try Self.queryValue(range, as: Operations.adminGetDashboard.Input.Query.rangePayload.self)))
            switch response {
            case .ok(let ok):
                let wire = try decode(DashboardWire.self, from: try ok.body.json)
                return Dashboard(
                    range: wire.range,
                    realMoney: wire.realMoney,
                    kpis: Kpis(gmv: wire.kpis.gmv, revenue: wire.kpis.revenue, ordersPaid: wire.kpis.ordersPaid,
                               ordersTotal: wire.kpis.ordersTotal, deals: wire.kpis.deals,
                               activeBuyers: wire.kpis.activeBuyers, activeSellers: wire.kpis.activeSellers,
                               returnRate: wire.kpis.returnRate, disputeRate: wire.kpis.disputeRate),
                    queues: Queues(pendingSellers: wire.queues.pendingSellers ?? 0,
                                  pendingProducts: wire.queues.pendingProducts ?? 0,
                                  pendingPayments: wire.queues.pendingPayments ?? 0,
                                  pendingWithdrawals: wire.queues.pendingWithdrawals ?? 0,
                                  pendingWithdrawalsAmount: wire.queues.pendingWithdrawalsAmount,
                                  pendingRefunds: wire.queues.pendingRefunds ?? 0,
                                  openDisputes: wire.queues.openDisputes ?? 0,
                                  openTickets: wire.queues.openTickets ?? 0,
                                  unconfirmedDeliveries: wire.queues.unconfirmedDeliveries ?? 0),
                    topCategories: wire.topCategories.map { RankRow(name: $0.name, gmv: $0.gmv) },
                    topSellers: wire.topSellers.map { RankRow(name: $0.name, gmv: $0.gmv) }
                )
            default: throw AdminProblem.failure(response)
            }
        }
    }

    // MARK: - The 14 queues

    /// One loader per queue, keyed by the spec id the menu uses: the same table the Android gateway implements, so the two
    /// platforms read the same server fields into the same rows.
    func monitor(specId: String, tab: String, query: String, page pageNumber: Int) async throws -> MonitorPage {
        let result = try await monitorPage(specId: specId, tab: tab, query: query, page: pageNumber)
        // The row mappers only know the server said "more"; the next page is this one plus one. Every mapper used to
        // answer a literal 2, so "load more" fetched page 2 again and again. Queues whose endpoint takes no page number
        // (flash deals, seller applications) have nothing further to ask for. The audit log keeps its own cursor.
        guard result.nextPage == Self.moreMark else { return result }
        return MonitorPage(result.rows, nextPage: Self.pagedSpecs.contains(specId) ? pageNumber + 1 : nil)
    }

    /// Marks "the server has more" until `monitor` turns it into the real next page number.
    private static let moreMark = -1
    /// The queues whose list endpoint takes a `page` query parameter (see `openapi/admin.v1.json`).
    private static let pagedSpecs: Set<String> = ["coupons", "orders", "returns", "cod", "customers", "support", "alerts"]

    private func monitorPage(specId: String, tab: String, query: String, page pageNumber: Int) async throws -> MonitorPage {
        try await AdminProblem.guardCall {
            switch specId {
            case "coupons":
                let response = try await client.adminListCoupons(query: .init(
                    status: Self.optionalQueryValue(tab == "all" ? nil : tab,
                                                     as: Operations.adminListCoupons.Input.Query.statusPayload.self),
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(CouponPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "flash-deals":
                let response = try await client.adminListFlashDeals(query: .init(
                    status: Self.optionalQueryValue(tab,
                                                     as: Operations.adminListFlashDeals.Input.Query.statusPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(FlashPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "sellers":
                let response = try await client.adminListSellerApplications(query: .init(
                    tab: Self.optionalQueryValue(tab,
                                                 as: Operations.adminListSellerApplications.Input.Query.tabPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(SellerPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "identity":
                let response = try await client.adminListIdentityReviews(query: .init(
                    tab: Self.optionalQueryValue(tab,
                                                 as: Operations.adminListIdentityReviews.Input.Query.tabPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(IdentityPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "orders":
                let response = try await client.adminListOrders(query: .init(
                    tab: Self.optionalQueryValue(tab, as: Operations.adminListOrders.Input.Query.tabPayload.self),
                    status: nil,
                    q: query.isEmpty ? nil : query,
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(OrderPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "deals":
                let response = try await client.adminListDeals(query: .init(
                    tab: Self.optionalQueryValue(tab,
                                                 as: Operations.adminListDeals.Input.Query.tabPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(DealPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "disputes":
                let response = try await client.adminListDisputes(query: .init(
                    tab: Self.optionalQueryValue(tab,
                                                 as: Operations.adminListDisputes.Input.Query.tabPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(DisputePageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "closures":
                let response = try await client.adminListClosureRequests(query: .init(
                    tab: Self.optionalQueryValue(tab,
                                                 as: Operations.adminListClosureRequests.Input.Query.tabPayload.self)))
                switch response {
                case .ok(let ok): return try page(try decode(ClosurePageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "audit":
                let response = try await client.adminListAuditLog(query: .init(
                    action: query.isEmpty ? nil : query,
                    entityType: nil,
                    actorType: Self.optionalQueryValue(tab == "all" ? nil : tab,
                                                       as: Operations.adminListAuditLog.Input.Query.actorTypePayload.self),
                    before: pageNumber == 1 ? nil : pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(AuditPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "returns":
                let response = try await client.adminListReturns(query: .init(
                    tab: Self.optionalQueryValue(tab, as: Operations.adminListReturns.Input.Query.tabPayload.self),
                    q: query.isEmpty ? nil : query,
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(ReturnPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "cod":
                let response = try await client.adminCodMonitor(query: .init(
                    tab: Self.optionalQueryValue(tab, as: Operations.adminCodMonitor.Input.Query.tabPayload.self),
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(CodPageWire.self, from: try ok.body.json), amountKey: tab == "shortfalls" ? .shortfall : .expected)
                default: throw AdminProblem.failure(response)
                }
            case "customers":
                let response = try await client.adminListCustomers(query: .init(q: query.isEmpty ? nil : query, page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(CustomerPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "support":
                let response = try await client.adminListSupportTickets(query: .init(
                    tab: Self.optionalQueryValue(tab, as: Operations.adminListSupportTickets.Input.Query.tabPayload.self),
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(SupportPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            case "alerts":
                let response = try await client.adminListAlerts(query: .init(
                    stage: Self.optionalQueryValue(tab == "all" ? nil : tab,
                                                   as: Operations.adminListAlerts.Input.Query.stagePayload.self),
                    rule: nil,
                    page: pageNumber))
                switch response {
                case .ok(let ok): return try page(try decode(AlertPageWire.self, from: try ok.body.json))
                default: throw AdminProblem.failure(response)
                }
            default:
                throw AdminFailure("unknown_screen")
            }
        }
    }

    // MARK: - Details

    func detail(kind: String, id: String) async throws -> AdminDetail {
        try await AdminProblem.guardCall {
            switch kind {
            case "sellers":
                let response = try await client.adminGetSeller(path: .init(sellerId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "identity":
                let response = try await client.adminGetIdentityReview(path: .init(verificationId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "orders":
                let response = try await client.adminGetOrder(path: .init(orderId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "deals":
                let response = try await client.adminGetDeal(path: .init(dealId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "disputes":
                let response = try await client.adminGetDispute(path: .init(disputeId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "returns":
                let response = try await client.adminReturnDetail(path: .init(returnId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "customers":
                let response = try await client.adminCustomerDetail(path: .init(userId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "support":
                let response = try await client.adminSupportTicketDetail(path: .init(ticketId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            case "coupons":
                let response = try await client.adminGetCouponUsage(path: .init(couponId: id))
                switch response {
                case .ok(let ok): return try decode(DetailWire.self, from: try ok.body.json).toDetail()
                default: throw AdminProblem.failure(response)
                }
            default:
                throw AdminFailure("unknown_screen")
            }
        }
    }

    // MARK: - Dispute and support writes

    func assignees() async throws -> [Assignee] {
        try await AdminProblem.guardCall {
            let response = try await client.adminListDisputeAssignees()
            switch response {
            case .ok(let ok):
                let wire = try decode(AssigneePageWire.self, from: try ok.body.json)
                return wire.items.map { Assignee(id: $0.id, name: $0.name, isMe: $0.isMe) }
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminAssignDispute(
                path: .init(disputeId: disputeId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(assigneeId: assigneeId))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func addDisputeNote(disputeId: String, body: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminAddDisputeNote(
                path: .init(disputeId: disputeId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(body: body))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func replySupportTicket(ticketId: String, body: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminReplySupportTicket(
                path: .init(ticketId: ticketId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(body: body))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    // MARK: - Safety

    func safetyReports(status: String?) async throws -> SafetyPage {
        try await AdminProblem.guardCall {
            let response = try await client.adminListSafetyReports(query: .init(
                    status: Self.optionalQueryValue(status,
                                                    as: Operations.adminListSafetyReports.Input.Query.statusPayload.self)))
            switch response {
            case .ok(let ok):
                let wire = try decode(SafetyPageWire.self, from: try ok.body.json)
                return SafetyPage(
                    rows: wire.items.map {
                        SafetyReportRow(id: $0.id, targetLabel: $0.targetLabel, reason: $0.reason, status: $0.status,
                                        note: $0.note, resolutionNote: $0.resolutionNote)
                    },
                    counts: ["NEW": wire.counts.NEW ?? 0, "UNDER_REVIEW": wire.counts.UNDER_REVIEW ?? 0,
                             "REMOVED": wire.counts.REMOVED ?? 0, "REJECTED": wire.counts.REJECTED ?? 0]
                )
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func startSafetyReview(reportId: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminStartSafetyReview(
                path: .init(reportId: reportId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminDecideSafetyReport(
                path: .init(reportId: reportId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(decision: .init(rawValue: decision) ?? .REMOVED, note: note))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    // MARK: - Sessions

    func revokeUserSessions(userId: String, reason: String, idempotencyKey: String) async throws -> Int {
        try await AdminProblem.guardCall {
            let response = try await client.adminRevokeUserSessions(
                path: .init(userId: userId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(reason: reason))
            )
            switch response {
            case .ok(let ok): return try decode(RevokedWire.self, from: try ok.body.json).revoked
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func revokeMyOtherSessions(idempotencyKey: String) async throws -> Int {
        try await AdminProblem.guardCall {
            let response = try await client.adminRevokeMyOtherSessions(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            )
            switch response {
            case .ok(let ok): return try decode(RevokedWire.self, from: try ok.body.json).revoked
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func mySessions() async throws -> [AdminDeviceSession] {
        try await AdminProblem.guardCall {
            let response = try await client.adminListMySessions()
            switch response {
            case .ok(let ok):
                let wire = try decode(SessionPageWire.self, from: try ok.body.json)
                return wire.items.map {
                    AdminDeviceSession(id: $0.id, scope: $0.scope, current: $0.current, createdAt: $0.createdAt,
                                       lastSeenAt: $0.lastSeenAt, expiresAt: $0.expiresAt, device: $0.device)
                }
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func revokeMySession(sessionId: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminRevokeMySession(
                path: .init(sessionId: sessionId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    // MARK: - Classifieds

    // MARK: - SAFE-DEALS

    /// The deals waiting for their payout. The commission is read from the four frozen columns the server returns
    /// (`feeBps`, `feePayer`, `buyerFeeAmount`, `sellerFeeAmount`), never from a pricing snapshot.
    func dealReleaseQueue() async throws -> DealReleaseQueue {
        try await AdminProblem.guardCall {
            let response = try await client.adminDealReleaseQueue()
            switch response {
            case .ok(let ok):
                let wire = try decode(DealQueuePageWire.self, from: try ok.body.json)
                return DealReleaseQueue(
                    kycThreshold: wire.kycThreshold,
                    items: wire.items.map {
                        DealReleaseItem(
                            dealId: $0.dealId, number: $0.number, dealType: $0.dealType, title: $0.title,
                            buyerPays: $0.buyerPays, feeAmount: $0.feeAmount, feeBps: $0.feeBps, feePayer: $0.feePayer,
                            buyerFeeAmount: $0.buyerFeeAmount, sellerFeeAmount: $0.sellerFeeAmount, payout: $0.payout,
                            receiptBasis: $0.receiptBasis, entitledAt: $0.entitledAt, payeeName: $0.payeeName,
                            payeeIdentity: $0.payeeIdentity, releaseLocked: $0.releaseLocked, lockReason: $0.lockReason
                        )
                    }
                )
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func dealReports(status: String?, type: String?) async throws -> [DealReportRow] {
        try await AdminProblem.guardCall {
            let response = try await client.adminDealReports(query: .init(
                status: Self.optionalQueryValue(status,
                                                as: Operations.adminDealReports.Input.Query.statusPayload.self),
                _type: Self.optionalQueryValue(type,
                                               as: Operations.adminDealReports.Input.Query._typePayload.self)
            ))
            switch response {
            case .ok(let ok):
                let wire = try decode(DealReportsPageWire.self, from: try ok.body.json)
                return wire.items.map {
                    DealReportRow(id: $0.id, dealId: $0.dealId, number: $0.number, dealType: $0.dealType,
                                  reporterName: $0.reporterName, reason: $0.reason, note: $0.note, status: $0.status,
                                  createdAt: $0.createdAt)
                }
            default: throw AdminProblem.failure(response)
            }
        }
    }

    /// REVIEWED or CLOSED, with the written reason the server insists on. It never moves money.
    func reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminReviewDealReport(
                path: .init(reportId: reportId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(action: .init(rawValue: action) ?? .REVIEWED, note: note))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func safeDealsSettings() async throws -> [SafeDealsSetting] {
        try await AdminProblem.guardCall {
            let response = try await client.adminSafeDealsSettings()
            switch response {
            case .ok(let ok):
                let wire = try decode(SafeDealsSettingsPageWire.self, from: try ok.body.json)
                return wire.items.map(Self.setting)
            default: throw AdminProblem.failure(response)
            }
        }
    }

    /// One change, with the reason the server demands. The value goes in the field its kind uses; the other stays nil.
    func updateSafeDealsSetting(key: String, intValue: Int?, enumValue: String?, reason: String,
                                idempotencyKey: String) async throws -> SafeDealsSetting {
        try await AdminProblem.guardCall {
            let response = try await client.adminUpdateSafeDealsSetting(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                // The key travels as the plain string it is: the six values carry dots, and the server refuses any key
                // outside its list, so no client has to guess a generated enum case name.
                body: .json(.init(key: key, intValue: intValue, enumValue: enumValue, reason: reason))
            )
            switch response {
            case .ok(let ok):
                return Self.setting(try decode(SafeDealsSettingWire.self, from: try ok.body.json))
            default: throw AdminProblem.failure(response)
            }
        }
    }

    private static func setting(_ wire: SafeDealsSettingWire) -> SafeDealsSetting {
        SafeDealsSetting(key: wire.key, kind: wire.kind, intValue: wire.intValue, enumValue: wire.enumValue,
                         min: wire.min, max: wire.max, options: wire.options)
    }

    func classifiedQueue(status: String?) async throws -> ClassifiedPage {
        try await AdminProblem.guardCall {
            let response = try await client.adminClassifiedQueue(query: .init(
                    status: Self.optionalQueryValue(status,
                                                    as: Operations.adminClassifiedQueue.Input.Query.statusPayload.self)))
            switch response {
            case .ok(let ok):
                let wire = try decode(ClassifiedPageWire.self, from: try ok.body.json)
                return ClassifiedPage(
                    rows: wire.items.map {
                        ClassifiedRow(id: $0.id, section: $0.section, categoryLabel: $0.categoryLabel, title: $0.title,
                                      description: $0.description, pricePiastres: $0.pricePiastres, area: $0.area,
                                      governorateName: $0.governorateName, advertiserName: $0.advertiserName,
                                      status: $0.status, rejectionReason: $0.rejectionReason, createdAt: $0.createdAt)
                    },
                    pending: wire.pending
                )
            default: throw AdminProblem.failure(response)
            }
        }
    }

    func decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminDecideClassified(
                path: .init(listingId: listingId),
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(decision: .init(rawValue: decision) ?? .PUBLISH, reason: reason))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    // MARK: - Rows

    private enum AmountKey { case expected, shortfall }

    private func page(_ wire: CouponPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.code ?? "", subtitle: couponTypeLabel($0), status: $0.status,
                   amount: $0.discountCost, at: $0.createdAt) }, wire.hasMore == true ? Self.moreMark : nil) }

    /// FIX-ADMINCOUPONTYPE-01: the admin list sends a discount-type token, so the row prints the localized label instead
    /// of the raw `FIXED` / `FREE_SHIPPING` / `PERCENT` the Flutter report showed. Same labels as the Android row
    /// (`couponTypeLabel` in `MonitorScreen.kt`), so the two consoles read the same.
    private func couponTypeLabel(_ wire: CouponWire) -> String? {
        switch wire.type?.uppercased() {
        case "PERCENT":
            guard let bps = wire.percentBps else { return String(localized: "typePercent") }
            return String(format: String(localized: "discountPercentLabel"), bps / 100)
        case "FIXED": return String(localized: "typeFixed")
        case "FREE_SHIPPING": return String(localized: "typeFreeShipping")
        case .some(let other): return other
        case .none: return nil
        }
    }
    private func page(_ wire: FlashPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.title, subtitle: $0.storeName, status: $0.status,
                   amount: $0.dealPrice, at: $0.startsAt) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: SellerPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.storeName ?? "-", subtitle: $0.applicant, status: $0.status,
                   badge: nil, at: $0.submittedAt) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: IdentityPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.name ?? "-", status: $0.status,
                   badge: $0.documentsComplete ? "docs-ok" : "docs-missing", at: $0.submittedAt) }, nil) }
    private func page(_ wire: OrderPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, detailId: $0.orderId, title: "#\($0.number)",
                   subtitle: [$0.customer, $0.store].compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status, amount: $0.total, at: $0.at) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: DealPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: "#\($0.number) \(Self.sep) \($0.title)",
                   subtitle: [$0.buyer, $0.seller].compactMap { $0 }.joined(separator: " \(Self.swap) "),
                   status: $0.status, amount: $0.buyerPays,
                   badge: $0.sellerConfirmed ? nil : "seller-unconfirmed", at: $0.updatedAt) }, nil) }
    private func page(_ wire: DisputePageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: "#\($0.number)",
                   subtitle: [$0.kind.map { adminSentence(disputeKindLabel($0), $0) }, $0.claimant,
                              $0.reasonCode.map { adminSentence(disputeReasonLabel($0), $0) }]
                       .compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status, amount: $0.claimedAmount, badge: $0.assignedToMe ? "mine" : nil,
                   at: $0.createdAt) }, nil) }
    private func page(_ wire: ClosurePageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.customer ?? "-", status: $0.status, at: $0.createdAt) }, nil) }
    private func page(_ wire: AuditPageWire) throws -> MonitorPage { page(wire.items.map {
        // MONITOR-CODES-01: the row printed the raw action ("deal.created") and the raw actor ("ADMIN"); both are codes
        // the app ships a sentence for, and a code it does not know is the neutral label rather than the token.
        MonitorRow(id: $0.id, title: adminSentence(adminActionLabel($0.action), $0.action),
                   subtitle: [$0.actor ?? auditActorLabel($0.actorType).map { adminSentence($0) },
                              adminSentence(adminEntityLabel($0.entityType), $0.entityType),
                              $0.channel.map { adminSentence(auditChannelLabel($0), $0) }]
                       .compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.actorType, at: $0.at) }, wire.nextBefore) }
    private func page(_ wire: ReturnPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: "#\($0.number)",
                   subtitle: [$0.store, $0.customer, $0.reason].compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status, amount: $0.refundAmount, at: $0.createdAt) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: CodPageWire, amountKey: AmountKey) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.orderNumber.map { "#\($0)" } ?? "",
                   subtitle: [$0.customer, $0.statementRef].compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status, amount: amountKey == .shortfall ? $0.shortfallAmount : $0.expectedAmount,
                   at: $0.at) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: CustomerPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.fullName ?? $0.email ?? "-",
                   subtitle: [$0.email, $0.phone, $0.orderCount.map { String($0) }].compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status ?? "", at: $0.createdAt) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: SupportPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: "#\($0.number) \(Self.sep) \($0.subject)",
                   subtitle: [$0.requester, $0.type.map { adminSentence(ticketTypeLabel($0), $0) },
                              $0.priority.map { adminSentence(ticketPriorityLabel($0), $0) }]
                       .compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.status, at: $0.updatedAt) }, wire.hasMore == true ? Self.moreMark : nil) }
    private func page(_ wire: AlertPageWire) throws -> MonitorPage { page(wire.items.map {
        MonitorRow(id: $0.id, title: $0.title, subtitle: [$0.ref, $0.severity].compactMap { $0 }.joined(separator: " \(Self.sep) "),
                   status: $0.stage, at: $0.at) }, nil) }

    private func page(_ rows: [MonitorRow], _ next: Int?) -> MonitorPage { MonitorPage(rows, nextPage: next) }

    // MARK: - Push token

    /// `adminSaveMyPushToken`: the operation the parity audit found unregistered in the admin app.
    func saveMyPushToken(token: String, idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminSaveMyPushToken(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey),
                body: .json(.init(token: token))
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    /// `adminDeleteMyPushToken`: a sign-out stops push for this installation.
    func deleteMyPushToken(idempotencyKey: String) async throws {
        try await AdminProblem.guardCall {
            let response = try await client.adminDeleteMyPushToken(
                headers: .init(Idempotency_hyphen_Key: idempotencyKey)
            )
            switch response {
            case .ok: return
            default: throw AdminProblem.failure(response)
            }
        }
    }

    /// The sentence the ARB ships behind a code label: a row carries text, never a key. A key with no sentence stays as
    /// it is, which is what a name or a number does.
    /// ADMIN-CODES-01: a code this build has no sentence for is shown as itself, so a code the server added after
    /// this build can be reported instead of leaving the reviewer with "unknown code" and nothing to quote.
    private func adminSentence(_ label: AdminLabel, _ code: String? = nil) -> String {
        if label.key == adminUnknownCode.key, let code {
            return String(format: NSLocalizedString("adminCodeUnknownWith", comment: ""), code)
        }
        return NSLocalizedString(label.key, comment: "")
    }

    private static let sep = String(UnicodeScalar(0xB7)!)
    private static let swap = String(UnicodeScalar(0x21C4)!)
}
