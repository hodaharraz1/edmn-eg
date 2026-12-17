import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The catalogue as the server holds it: every product with its status word, its cheapest variant price and how much is
/// left on hand. The filter chips are the server's own statuses, not a set this screen made up.
struct SellerProductsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var status: String?
    @State private var items: [SellerProductRowData] = []
    @State private var page = 1
    @State private var more = true
    @State private var loading = true
    @State private var failure: String?

    private static let filters: [String] = ["LIVE", "DRAFT", "UNDER_REVIEW"]

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AzmnSpacing.xs) {
                    Button { select(nil) } label: {
                        AzmnStatusChip(key: "productTitle", tone: status == nil ? .success : .info)
                    }
                    .buttonStyle(.plain)
                    ForEach(Self.filters, id: \.self) { option in
                        Button { select(option) } label: {
                            AzmnStatusChip(
                                key: productStatusText(option),
                                tone: status == option ? .success : .info
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            AzmnPrimaryButton(key: "addProduct") {
                router.push(.feature(feature: "seller", screen: "productNew", args: [:]))
            }
            if loading && items.isEmpty {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let failure, items.isEmpty {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load(1) } }
                )
            } else if items.isEmpty {
                AzmnMessageState(titleKey: "productTitle")
            } else {
                ScrollView {
                    VStack(spacing: AzmnSpacing.sm) {
                        ForEach(items) { product in
                            Button {
                                router.push(.feature(
                                    feature: "seller",
                                    screen: "product",
                                    args: ["productId": product.id]
                                ))
                            } label: {
                                SellerProductRow(product: product)
                            }
                            .buttonStyle(.plain)
                        }
                        if more {
                            AzmnSecondaryButton(key: "loadMore") { Task { await load(page + 1) } }
                        }
                    }
                    .padding(.bottom, AzmnSpacing.screen)
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .navigationTitle("manageProducts")
        .task(id: status ?? "") { await load(1) }
    }

    private func select(_ next: String?) {
        status = next
    }

    private func load(_ next: Int) async {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again, so the same rows
        // were appended twice.
        if loading && next > 1 { return }
        loading = true

        failure = nil
        do {
            let result = try await model.gateway.sellerProducts(status: status, page: next)
            items = next == 1 ? result.items : items + result.items
            page = next
            more = result.items.count >= result.pageSize
        } catch is CancellationError {
            return
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

private struct SellerProductRow: View {
    let product: SellerProductRowData

    private var onHand: Int { product.variants.reduce(0) { $0 + $1.stockOnHand } }
    private var cheapest: Int? { product.variants.map { $0.pricePiastres }.min() }

    var body: some View {
        AzmnCard {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(product.titleAr)
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Text(String(onHand))
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: AzmnSpacing.xxs) {
                    Text(AzmnMoney.egp(cheapest))
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    AzmnStatusChip(
                        key: productStatusText(product.status),
                        tone: productStatusTone(product.status)
                    )
                }
            }
        }
    }
}

/// One product as the store may change it: the words the buyer reads, the variants with their stock, and the four
/// lifecycle actions the server offers. The moderation note and the submission problems are the server's, and they are
/// shown before the actions so a store knows why a product cannot be submitted instead of pressing a button that fails.
struct SellerProductEditorView: View {
    @ObservedObject var model: AppModel
    let productId: String

    @State private var product: SellerProductEditorData?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var submitIntent = IdempotencyIntent()
    @State private var visibilityIntent = IdempotencyIntent()
    @State private var outOfStockIntent = IdempotencyIntent()
    @State private var archiveIntent = IdempotencyIntent()

    private var id: UUID? { UUID(uuidString: productId) }

    var body: some View {
        Group {
            if let failure, product == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let product {
                editor(product)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("productTitle")
        .task { await load() }
    }

    @ViewBuilder
    private func editor(_ product: SellerProductEditorData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                HStack {
                    Text(product.titleAr)
                        .font(AzmnCairo.title3(.bold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Spacer()
                    AzmnStatusChip(key: productStatusText(product.status), tone: productStatusTone(product.status))
                }
                if let note = product.moderationNote {
                    Text(note)
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(AzmnColors.warning)
                }
                if product.pendingRevision {
                    AzmnNotice(key: "productInReview", tone: .info)
                }
                ForEach(product.submissionProblems, id: \.self) { problem in
                    Text(problem)
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(AzmnColors.warning)
                }
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }

                SellerDetailsForm(product: product, busy: busy) { draft in
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task { await save { try await model.gateway.saveSellerProductDetails(pid, draft: draft) } }
                }
                SellerVariantsForm(product: product, busy: busy) { variants in
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task { await save { try await model.gateway.saveSellerProductVariants(pid, variants: variants) } }
                }

                AzmnSectionHeader(key: "productTitle")
                AzmnPrimaryButton(
                    key: "confirm",
                    loading: busy,
                    enabled: !busy && product.status == "DRAFT"
                ) {
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task {
                        await save(submitIntent) {
                            try await model.gateway.submitSellerProduct(pid, idempotencyKey: submitIntent.key)
                        }
                    }
                }
                AzmnSecondaryButton(key: product.isListed ? "productArchived" : "productLive") {
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task {
                        await save(visibilityIntent) {
                            try await model.gateway.setSellerProductVisibility(
                                pid,
                                listed: !product.isListed,
                                idempotencyKey: visibilityIntent.key
                            )
                        }
                    }
                }
                AzmnSecondaryButton(key: "markOutOfStock") {
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task {
                        await save(outOfStockIntent) {
                            try await model.gateway.markSellerProductOutOfStock(
                                pid,
                                idempotencyKey: outOfStockIntent.key
                            )
                        }
                    }
                }
                AzmnSecondaryButton(key: "productArchived") {
                    guard let pid = UUID(uuidString: product.id) else { return }
                    Task {
                        await save(archiveIntent) {
                            try await model.gateway.archiveSellerProduct(pid, idempotencyKey: archiveIntent.key)
                        }
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        guard let id else {
            failure = "not_found"
            return
        }
        failure = nil
        do {
            product = try await model.gateway.sellerProduct(id)
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    /// `intent` is the key for the calls that carry one; the details and variants forms send no key, so they pass none.
    private func save(_ intent: IdempotencyIntent? = nil, _ block: () async throws -> SellerProductEditorData) async {
        busy = true
        notice = nil
        do {
            product = try await block()
            intent?.onSuccess()
        } catch let refused as AuthFailure {
            intent?.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            intent?.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The words the buyer reads. The fields the form does not edit (the brand, the usage note) are sent back empty, which is
/// how the server reads "not set"; the attributes the catalogue filled are sent back untouched.
private struct SellerDetailsForm: View {
    let product: SellerProductEditorData
    let busy: Bool
    let onSave: (SellerProductDetailsDraft) -> Void

    @State private var titleAr = ""
    @State private var titleEn = ""
    @State private var description = ""
    @State private var features = ""
    @State private var conditionNotes = ""
    @State private var defects = ""
    @State private var accessories = ""
    @State private var warranty = ""
    @State private var used = false
    @State private var grade = "GOOD"

    private static let grades = ["LIKE_NEW", "VERY_GOOD", "GOOD", "ACCEPTABLE"]

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "productDescription")
                AzmnField(key: "productNameHint", text: $titleAr)
                AzmnField(key: "productNameHint", text: $titleEn)
                AzmnField(key: "productDescription", text: $description)
                AzmnField(key: "dashAttention", text: $features)
                AzmnField(key: "dashCondition", text: $conditionNotes)
                AzmnField(key: "problemNotReceived", text: $defects)
                AzmnField(key: "includedAccessories", text: $accessories)
                AzmnField(key: "warranty", text: $warranty)
                HStack(spacing: AzmnSpacing.sm) {
                    Button { used = false } label: {
                        Text("dashConditionNew")
                            .font(AzmnCairo.subheadline(.semibold))
                            .foregroundStyle(used ? AzmnColors.textSecondary : AzmnColors.primary)
                    }
                    .buttonStyle(.plain)
                    Button { used = true } label: {
                        Text("dashConditionUsed")
                            .font(AzmnCairo.subheadline(.semibold))
                            .foregroundStyle(used ? AzmnColors.primary : AzmnColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
                if used {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AzmnSpacing.sm) {
                            ForEach(Self.grades, id: \.self) { option in
                                Button { grade = option } label: {
                                    Text(option)
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(grade == option ? AzmnColors.primary : AzmnColors.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                AzmnPrimaryButton(
                    key: "save",
                    loading: busy,
                    enabled: !busy && titleAr.trimmingCharacters(in: .whitespaces).count >= 3 && product.categoryId != nil
                ) {
                    onSave(draft())
                }
            }
        }
        .onAppear {
            titleAr = product.titleAr
            titleEn = product.titleEn ?? ""
            description = product.description ?? ""
            features = product.keyFeatures.joined(separator: "\n")
            conditionNotes = product.conditionNotes ?? ""
            defects = product.defects ?? ""
            accessories = product.includedAccessories ?? ""
            warranty = product.warrantyInfo ?? ""
            used = product.condition == "USED"
            grade = Self.grades.contains(product.usedGrade ?? "") ? (product.usedGrade ?? "GOOD") : "GOOD"
        }
    }

    private func draft() -> SellerProductDetailsDraft {
        SellerProductDetailsDraft(
            titleAr: titleAr.trimmingCharacters(in: .whitespaces),
            titleEn: titleEn.trimmingCharacters(in: .whitespaces),
            categoryId: product.categoryId,
            description: description.trimmingCharacters(in: .whitespaces),
            keyFeatures: features
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty },
            condition: used ? "USED" : "NEW",
            usedGrade: used ? grade : nil,
            conditionNotes: conditionNotes.trimmingCharacters(in: .whitespaces),
            defects: defects.trimmingCharacters(in: .whitespaces),
            includedAccessories: accessories.trimmingCharacters(in: .whitespaces),
            warrantyInfo: warranty.trimmingCharacters(in: .whitespaces),
            attributes: product.attributes
        )
    }
}

/// The variants. The endpoint replaces the whole list, so every row is sent back with the values the server gave, and
/// only the stock the store typed is new. The price is shown in pounds and sent in piastres.
private struct SellerVariantsForm: View {
    let product: SellerProductEditorData
    let busy: Bool
    let onSave: ([SellerVariantDraft]) -> Void

    @State private var stock: [String: String] = [:]

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "dashLowStock")
                ForEach(product.variants) { variant in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(variant.sku)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text(AzmnMoney.egp(variant.pricePiastres))
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        Spacer()
                        AzmnField(
                            key: "dashLowStock",
                            text: Binding(
                                get: { stock[variant.id] ?? String(variant.stockOnHand) },
                                set: { stock[variant.id] = azmnLatinDigits($0).filter { $0.isNumber } }
                            ),
                            keyboard: .numberPad
                        )
                        .frame(maxWidth: 120)
                    }
                }
                AzmnPrimaryButton(key: "save", loading: busy, enabled: !busy && !product.variants.isEmpty) {
                    onSave(product.variants.map { variant in
                        SellerVariantDraft(
                            id: variant.id,
                            sku: variant.sku,
                            options: variant.options,
                            pricePiastres: variant.pricePiastres,
                            compareAtPricePiastres: variant.compareAtPricePiastres,
                            stockOnHand: Int(stock[variant.id] ?? "") ?? variant.stockOnHand,
                            lowStockThreshold: variant.lowStockThreshold,
                            isActive: variant.isActive
                        )
                    })
                }
            }
        }
        .onAppear {
            for variant in product.variants { stock[variant.id] = String(variant.stockOnHand) }
        }
    }
}
