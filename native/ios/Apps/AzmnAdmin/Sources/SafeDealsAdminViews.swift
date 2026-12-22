import AzmnAdminKit
import AzmnCore
import Foundation
import SwiftUI

/// SAFE-DEALS in the admin app: the release queue and the deal reports.
///
/// Both screens read and nothing else: the queue shows what the server computed and why a release is locked, and a
/// report is closed with a written reason. Neither moves money — releasing a payout stays the finance screen's job, which
/// the queue's own footer says.

// MARK: - The release queue

struct DealReleaseQueueView: View {
    let model: AdminModel
    @State private var queue: DealReleaseQueue?
    @State private var failure: AdminFailure?
    @State private var loading = true

    var body: some View {
        Group {
            if loading {
                AzmnSpinner().frame(maxHeight: .infinity)
            } else if let failure {
                AdminText(key: adminErrorKey(failure.code))
                    .padding(.horizontal, AzmnSpacing.sm)
                    .foregroundStyle(AzmnColors.error)
            } else if let queue {
                if queue.items.isEmpty {
                    AdminText(key: "adminDealQueueEmpty")
                        .padding(.horizontal, AzmnSpacing.sm)
                        .foregroundStyle(AzmnColors.textSecondary)
                } else {
                    List {
                        Section {
                            HStack {
                                AdminText(key: "adminDealKycThreshold").font(AzmnType.body.font)
                                Spacer()
                                Text(AdminFormat.egp(queue.kycThreshold))
                                    .font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                        ForEach(queue.items) { item in
                            row(item)
                        }
                    }
                    .listStyle(.plain)
                    .contentMargins(.horizontal, AzmnSpacing.sm, for: .scrollContent)
                }
            }
        }
        .navigationTitle(Text(LocalizedStringKey("adminDealReleaseQueueTitle")))
        .task { await load() }
    }

    @ViewBuilder
    private func row(_ item: DealReleaseItem) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            HStack {
                Text("#\(item.number) · \(item.title)").font(AzmnType.cardTitle.font)
                Spacer()
                Text(item.dealType).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary)
            }
            line("adminDealBuyerPays", AdminFormat.egp(item.buyerPays))
            // The four frozen columns, exactly as the payout was computed from them.
            line("adminDealFrozenFee", "\(AdminFormat.egp(item.feeAmount)) · \(feePercent(item.feeBps)) · \(item.feePayer)")
            line("adminDealBuyerFee", AdminFormat.egp(item.buyerFeeAmount))
            line("adminDealSellerFee", AdminFormat.egp(item.sellerFeeAmount))
            HStack {
                AdminText(key: "adminDealNetPayout").font(AzmnType.body.font)
                Spacer()
                Text(AdminFormat.egp(item.payout)).font(AzmnType.bodyStrong.font)
            }
            if let basis = item.receiptBasis { line("adminDealReceiptBasis", basis) }
            if let entitled = item.entitledAt { line("adminDealEntitledAt", AdminFormat.date(entitled)) }
            line("adminDealPayee", item.payeeName ?? "—")
            line("adminDealPayeeIdentity", item.payeeIdentity)
            if item.releaseLocked {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    AdminText(key: "adminDealReleaseLocked").font(AzmnType.secondary.font).foregroundStyle(AzmnColors.warning)
                    if let reason = item.lockReason {
                        Text(reason).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary)
                    }
                }
            }
        }
    }

    /// A label and its value on one row, the shape every fact in the queue uses.
    private func line(_ key: String, _ value: String) -> some View {
        HStack {
            AdminText(key: key).font(AzmnType.secondary.font).foregroundStyle(AzmnColors.textSecondary)
            Spacer()
            Text(value).font(AzmnType.secondary.font)
        }
    }

    /// Basis points as the percentage the console shows: 250 bps is 2.50%.
    private func feePercent(_ bps: Int) -> String {
        String(format: "%.2f%%", Double(bps) / 100)
    }

    private func load() async {
        loading = true
        failure = nil
        do { queue = try await model.gateway.dealReleaseQueue() }
        catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) }
        catch { failure = AdminFailure(nil) }
        loading = false
    }
}

// MARK: - The deal reports

struct DealReportsView: View {
    let model: AdminModel
    @State private var status: String? = DealReportStatus.open
    @State private var type: String?
    @State private var rows: [DealReportRow] = []
    @State private var failure: AdminFailure?
    @State private var loading = true
    @State private var done: String?
    @State private var reviewing: DealReportRow?
    @State private var action = DealReportAction.reviewed
    @State private var note = ""
    @State private var sending = false
    /// A sheet's own confirmation: the screen under an open sheet cannot present, so the two never share a binding.
    @State private var sheetConfirm: AdminConfirmRequest?

    private static let statusTabs: [String?] = [DealReportStatus.open, DealReportStatus.reviewed, DealReportStatus.closed]
    private static let typeTabs: [String?] = [nil, "PRODUCT", "SERVICE", "ADVANCE"]

    var body: some View {
        VStack(spacing: AzmnSpacing.xs) {
            Picker("", selection: $status) {
                ForEach(0..<Self.statusTabs.count, id: \.self) { index in
                    AdminText(key: statusKey(Self.statusTabs[index])).tag(Self.statusTabs[index])
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, AzmnSpacing.sm)
            .padding(.top, AzmnSpacing.xs)
            Picker("", selection: $type) {
                ForEach(0..<Self.typeTabs.count, id: \.self) { index in
                    AdminText(key: typeKey(Self.typeTabs[index])).tag(Self.typeTabs[index])
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, AzmnSpacing.sm)
            if let done {
                AdminText(key: done).padding(.horizontal, AzmnSpacing.sm).foregroundStyle(AzmnColors.success)
            }
            if loading {
                AzmnSpinner().frame(maxHeight: .infinity)
            } else if let failure {
                AdminText(key: adminErrorKey(failure.code))
                    .padding(.horizontal, AzmnSpacing.sm)
                    .foregroundStyle(AzmnColors.error)
            } else if rows.isEmpty {
                AdminText(key: "adminDealReportsEmpty")
                    .padding(.horizontal, AzmnSpacing.sm)
                    .foregroundStyle(AzmnColors.textSecondary)
            } else {
                List {
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text("#\(row.number) · \(row.dealType)").font(AzmnType.cardTitle.font)
                                Spacer()
                                Text(row.status).font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            AdminText(key: dealReportReasonKey(row.reason)).font(AzmnType.secondary.font)
                            if let note = row.note { Text(note).font(AzmnType.body.font) }
                            if let reporter = row.reporterName {
                                Text(reporter).font(AzmnType.secondary.font)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            Text(AdminFormat.date(row.createdAt)).font(AzmnType.secondary.font)
                                .foregroundStyle(AzmnColors.textSecondary)
                            if row.status != DealReportStatus.closed {
                                Button { open(row, DealReportAction.reviewed) } label: {
                                    AdminText(key: "adminDealReportReview")
                                }
                                .buttonStyle(.borderless)
                                .disabled(sending)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .contentMargins(.horizontal, AzmnSpacing.sm, for: .scrollContent)
            }
        }
        .navigationTitle(Text(LocalizedStringKey("adminDealReportsTitle")))
        .task(id: filterKey) { await load() }
        .sheet(item: $reviewing) { row in
            NavigationStack {
                Form {
                    TextField("", text: $note, prompt: AdminText(key: "adminDealReportReviewNote").text, axis: .vertical)
                        .onChange(of: note) { _, value in
                            if value.count > AdminLimits.safetyNoteMax { note = String(value.prefix(AdminLimits.safetyNoteMax)) }
                        }
                    Section {
                        Button {
                            let reason = note
                            let chosen = action
                            sheetConfirm = AdminConfirmRequest(
                                confirmation: chosen == DealReportAction.closed
                                    ? AdminConfirmations.dealReportClose
                                    : AdminConfirmations.dealReportReview
                            ) {
                                reviewing = nil
                                Task { await review(row, chosen, reason) }
                            }
                        } label: {
                            AdminText(key: action == DealReportAction.closed ? "adminDealReportClose" : "adminDealReportReview")
                        }
                        .disabled(!AdminLimits.longEnough(note, AdminLimits.safetyNoteMin) || sending)
                        Button { reviewing = nil } label: { AdminText(key: "cancel") }
                    }
                }
                .navigationTitle(Text(LocalizedStringKey("adminDealReportReviewNote")))
                .adminConfirm($sheetConfirm)
            }
        }
    }

    /// The two filters as one identity, so the screen reloads when either changes.
    private var filterKey: String { "\(status ?? "-")|\(type ?? "-")" }

    private func open(_ row: DealReportRow, _ choice: String) {
        action = choice
        note = ""
        reviewing = row
    }

    private func review(_ row: DealReportRow, _ choice: String, _ reason: String) async {
        sending = true
        defer { sending = false }
        do {
            try await model.write("deal.report:\(row.id):\(choice):\(reason)") { key in
                try await model.gateway.reviewDealReport(reportId: row.id, action: choice, note: reason,
                                                         idempotencyKey: key)
            }
            done = choice == DealReportAction.closed ? "adminDealReportClosed" : "adminDealReportReviewed"
            await load()
        } catch let refusal as AdminFailure {
            failure = refusal
            model.onRefusal(refusal)
        } catch {
            failure = AdminFailure(nil)
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do { rows = try await model.gateway.dealReports(status: status, type: type) }
        catch let refusal as AdminFailure { failure = refusal; model.onRefusal(refusal) }
        catch { failure = AdminFailure(nil) }
        loading = false
    }

    /// The tab words. The values themselves stay the server's codes.
    private func statusKey(_ value: String?) -> String {
        guard let value else { return "adminActorAll" }
        if value == DealReportStatus.open { return "adminDealReportOpen" }
        if value == DealReportStatus.reviewed { return "adminDealReportReviewedStatus" }
        return "adminDealReportClosedStatus"
    }

    private func typeKey(_ value: String?) -> String {
        guard let value else { return "adminActorAll" }
        switch value {
        case "PRODUCT": return "dealsFilterProduct"
        case "SERVICE": return "dealsFilterService"
        case "ADVANCE": return "dealsFilterAdvance"
        default: return "adminActorAll"
        }
    }
}

/// The five report reasons, worded the same as the customer app words them.
func dealReportReasonKey(_ code: String) -> String {
    switch code.uppercased() {
    case "NOT_AS_DESCRIBED": return "dealReportReasonNOT_AS_DESCRIBED"
    case "NO_DELIVERY": return "dealReportReasonNO_DELIVERY"
    case "ABUSE": return "dealReportReasonABUSE"
    case "FRAUD": return "dealReportReasonFRAUD"
    default: return "dealReportReasonOTHER"
    }
}
