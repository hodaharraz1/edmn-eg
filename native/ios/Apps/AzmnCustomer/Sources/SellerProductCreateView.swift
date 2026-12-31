import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The first write of a listing. The server opens the product as a draft with the name, the category and the condition;
/// everything else (details, variants, images, logistics) is edited on the product screen this view hands over to, so a
/// store can start a listing from the phone and finish it there.
struct SellerProductCreateView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var title = ""
    @State private var categoryId: UUID?
    @State private var used = false
    @State private var busy = false
    @State private var failure: String?
    @State private var intent = IdempotencyIntent()

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespaces) }

    private var canCreate: Bool {
        !busy && categoryId != nil && trimmedTitle.count >= 5 && trimmedTitle.count <= 200
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        AzmnSectionHeader(key: "productTitle")
                        AzmnField(key: "productNameHint", text: $title)
                        if !trimmedTitle.isEmpty && trimmedTitle.count < 5 {
                            AzmnNotice(key: "describeMore", tone: .info)
                        }
                    }
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        AzmnSectionHeader(key: "category")
                        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.categories() }) { categories in
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                ForEach(Self.flatten(categories), id: \.category.id) { row in
                                    Button { categoryId = row.category.id } label: {
                                        Text(verbatim: row.category.displayName)
                                            .font(AzmnCairo.subheadline(row.depth == 0 ? .semibold : .regular))
                                            .foregroundStyle(
                                                categoryId == row.category.id ? AzmnColors.primary : AzmnColors.textPrimary
                                            )
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.leading, CGFloat(row.depth) * AzmnSpacing.md)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(height: 220)
                    }
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                        AzmnSectionHeader(key: "conditionLabel")
                        HStack(spacing: AzmnSpacing.md) {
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
                    }
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "addProduct", loading: busy, enabled: canCreate) {
                    Task { await create() }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.sm)
        }
        .background(AzmnColors.background)
        .azmnScreen("addProduct")
    }

    private struct CategoryRow {
        let category: CategoryData
        let depth: Int
    }

    /// The catalogue is two levels deep in practice; the walk keeps a deeper tree readable instead of dropping it.
    private static func flatten(_ categories: [CategoryData], depth: Int = 0) -> [CategoryRow] {
        categories.flatMap { category in
            [CategoryRow(category: category, depth: depth)] + flatten(category.children, depth: depth + 1)
        }
    }

    private func create() async {
        guard let categoryId else { return }
        busy = true
        failure = nil
        do {
            let created = try await model.gateway.createSellerProduct(
                categoryId: categoryId,
                titleAr: trimmedTitle,
                condition: used ? "USED" : "NEW",
                idempotencyKey: intent.key
            )
            intent.onSuccess()
            router.push(.feature(feature: "seller", screen: "product", args: ["productId": created.id]))
        } catch let code as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        } catch {
            intent.onFailure(code: nil)
            failure = "network"
        }
        busy = false
    }
}
